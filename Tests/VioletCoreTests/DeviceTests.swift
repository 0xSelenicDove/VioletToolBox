import XCTest
@testable import VioletCore

final class DeviceTests: XCTestCase {
    private let system = Device(id: "S1", mode: .system), fastboot = Device(id: "F1", mode: .fastboot)

    func testFindsDevicesInEveryMode() async throws {
        let runner = FakeRunner { call in
            text(call[0] == "adb" ? "List of devices attached\nS1\tdevice\nX\tunauthorized\n\n" : "F1\t fastboot\n")
        }
        let devices = try await DeviceClient(runner: runner).devices()
        XCTAssertEqual(devices, [system, Device(id: "X", mode: .unauthorized), fastboot])
    }

    func testReadsDeviceDetails() async throws {
        let runner = FakeRunner { call in
            text(call.last == "getprop" ? "[ro.product.model]: [Pixel]\n[ro.boot.slot_suffix]: [_b]\n[ro.boot.flash.locked]: [0]" : "6.1.75\n")
        }
        let details = try await DeviceClient(runner: runner).details(of: system)
        let values = Dictionary(uniqueKeysWithValues: details.map { ($0.name, $0.value) })
        XCTAssertEqual(values["型号"], "Pixel")
        XCTAssertEqual(values["当前槽位"], "B")
        XCTAssertEqual(values["Bootloader"], "已解锁")
        XCTAssertEqual(values["内核版本"], "6.1.75")
        XCTAssertEqual(values["品牌"], "--")
    }

    func testRootOverridesALockedProperty() async throws {
        for (locked, root, expected) in [("1", "/product/bin/su\n", "已解锁（检测到 Root）"), ("1", "", "已锁定"), ("0", "", "已解锁"), ("0", "/product/bin/su\n", "已解锁")] {
            let runner = FakeRunner { call in
                switch call.last {
                case "getprop": text("[ro.boot.flash.locked]: [\(locked)]")
                case let command? where command.contains("command -v su"): text(root)
                default: text("")
                }
            }
            let details = try await DeviceClient(runner: runner).details(of: system)
            XCTAssertEqual(details.first { $0.name == "Bootloader" }?.value, expected)
        }
    }

    func testFlashRefusesIrreplaceablePartitionsWithoutRunningAnything() async throws {
        let runner = FakeRunner(), client = DeviceClient(runner: runner)
        let image = try temporaryFolder().appending(path: "x.img")
        try Data([1]).write(to: image)
        for name in ["modemst1", "MODEMST2", "fsg_a", "persist", "oplusstanvbk_b", "boot a", "-w", "boot;reboot"] {
            await assertThrows { try await client.flash(image, to: name, of: self.fastboot) }
            await assertThrows { try await client.erase(name, of: self.fastboot) }
        }
        XCTAssertEqual(runner.calls, [])
    }

    func testFlashNeedsFastbootAndANonEmptyImage() async throws {
        let runner = FakeRunner(), client = DeviceClient(runner: runner)
        let image = try temporaryFolder().appending(path: "boot.img")
        try Data().write(to: image)
        await assertThrows { try await client.flash(image, to: "boot_a", of: self.fastboot) }
        try Data([1]).write(to: image)
        await assertThrows { try await client.flash(image, to: "boot_a", of: self.system) }
        XCTAssertEqual(runner.calls, [])
        try await client.flash(image, to: "boot_a", of: fastboot)
        XCTAssertEqual(runner.calls, [["fastboot", "-s", "F1", "flash", "boot_a", image.path]])
    }

    func testFailedCommandReportsItsOutput() async throws {
        let client = DeviceClient(runner: FakeRunner { _ in CommandResult(exitCode: 1, output: "FAILED (remote: 'locked')") })
        do {
            try await client.erase("boot_a", of: fastboot)
            XCTFail("expected an error")
        } catch { XCTAssertTrue(error.localizedDescription.contains("locked")) }
    }

    func testParsesPartitionTables() {
        let list = Partition.parseGetvar("(bootloader) partition-size:boot_a: 0xC000000\n(bootloader) partition-type:boot_a:raw\n(bootloader) partition-size:abl_a:0x100000")
        XCTAssertEqual(list, [Partition(name: "abl_a", size: 0x100000), Partition(name: "boot_a", size: 0xC000000)])
        XCTAssertEqual(Partition.parseADB("boot_a 4096\r\nblockdev: error here\r\n"), [Partition(name: "boot_a", size: 4096)])
    }

    func testReadKeepsOnlyCompleteImages() async throws {
        let file = try temporaryFolder().appending(path: "boot.img")
        let client = DeviceClient(runner: FakeRunner(file: Data(count: 100)))
        await assertThrows { try await client.read(Partition(name: "boot_a", size: 200), from: self.system, to: file) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path + ".part"))
        try await client.read(Partition(name: "boot_a", size: 100), from: system, to: file)
        XCTAssertEqual(try Data(contentsOf: file).count, 100)
    }

    func testSwitchesToTheOtherSlot() async throws {
        let runner = FakeRunner { call in text(call.contains("getvar") ? "(bootloader) current-slot:a\n" : "") }
        let slot = try await DeviceClient(runner: runner).switchSlot(fastboot)
        XCTAssertEqual(slot, "b")
        XCTAssertEqual(runner.calls.last, ["fastboot", "-s", "F1", "set_active", "b"])
    }

    func testAppFailureIsReportedEvenWhenPmExitsWithSuccess() async throws {
        let client = DeviceClient(runner: FakeRunner { _ in text("Failure [DELETE_FAILED_INTERNAL_ERROR]") })
        await assertThrows { try await client.uninstall("com.example", from: self.system) }
        await assertThrows { try await client.uninstall("com.example; reboot", from: self.system) }
    }

    func testRemotePathsAreQuoted() async throws {
        let runner = FakeRunner { _ in text("DCIM/\na.txt\nBooks/\n") }
        let files = try await DeviceClient(runner: runner).files(in: "/sdcard/it's", on: system)
        XCTAssertEqual(files.map(\.name), ["Books", "DCIM", "a.txt"])
        XCTAssertEqual(runner.calls.last?.last, "ls -1Ap '/sdcard/it'\\''s/'")
    }

    func testConnectDetectsFailureAndBadAddresses() async throws {
        let client = DeviceClient(runner: FakeRunner { _ in text("failed to connect to 10.0.0.2:5555") })
        await assertThrows { _ = try await client.connect(address: "10.0.0.2:5555") }
        await assertThrows { _ = try await client.connect(address: "-a:1") }
    }
}

final class HostTests: XCTestCase {
    func testDownloadAcceptsOnlyWebLinks() async throws {
        let runner = FakeRunner(), tasks = HostTasks(runner: runner), folder = try temporaryFolder()
        await assertThrows { try await tasks.download("file:///etc/passwd", to: folder, connections: 4) }
        await assertThrows { try await tasks.download("--help", to: folder, connections: 4) }
        XCTAssertEqual(runner.calls, [])
        try await tasks.download("https://example.com/a.zip", to: folder, connections: 99)
        XCTAssertTrue(runner.calls[0].contains("--split=16"))
        XCTAssertEqual(runner.calls[0].suffix(2), ["--", "https://example.com/a.zip"])
    }

    func testPatchFailsWhenNoImageAppears() async throws {
        let folder = try temporaryFolder()
        await assertThrows {
            _ = try await HostTasks(runner: FakeRunner()).patch(folder.appending(path: "boot.img"), module: folder, kmi: "android14-6.1", to: folder)
        }
    }

    func testRunnerStreamsLinesSavesFilesAndCancels() async throws {
        let folder = try temporaryFolder(), script = folder.appending(path: "adb")
        try "#!/bin/sh\ncase $1 in slow) exec /bin/sleep 30;; *) printf 'one\\rtwo\\n'; echo warn >&2; exit 4;; esac\n".write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        let runner = ProcessRunner(locator: ToolLocator(folders: [folder]))
        let saved = folder.appending(path: "out")
        let result = try await runner.run(.adb, ["go"], savingTo: saved, onLine: nil)
        XCTAssertEqual(result, CommandResult(exitCode: 4, output: "warn\n"))
        XCTAssertEqual(try String(contentsOf: saved, encoding: .utf8), "one\rtwo\n")

        let task = Task { try await runner.run(.adb, ["slow"], savingTo: nil, onLine: nil) }
        try await Task.sleep(for: .milliseconds(200))
        let started = ContinuousClock.now
        task.cancel()
        await assertThrows { _ = try await task.value }
        XCTAssertLessThan(ContinuousClock.now - started, .seconds(5))
        await assertThrows { _ = try await runner.run(.fastboot, [], savingTo: nil, onLine: nil) }
    }
}

func assertThrows(_ body: () async throws -> Void, file: StaticString = #filePath, line: UInt = #line) async {
    do { try await body(); XCTFail("expected an error", file: file, line: line) } catch {}
}
