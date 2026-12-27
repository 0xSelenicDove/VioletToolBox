import AppKit
import SwiftUI
import VioletCore
import XCTest
@testable import VioletApp

/// A phone that exists only in this file.
private struct SimulatedPhone: CommandRunning {
    var mode = "device"

    func run(_ tool: Tool, _ arguments: [String], savingTo file: URL?, onLine: LineHandler?) async throws -> CommandResult {
        let command = arguments.joined(separator: " ")
        let output = switch true {
        case tool == .fastboot && command == "devices": mode == "fastboot" ? "TEST1234\t fastboot\n" : ""
        case command == "devices": mode == "device" ? "List of devices attached\nTEST1234\tdevice\n" : "List of devices attached\n"
        case command.contains("getvar all"):
            "(bootloader) partition-size:boot_a:0xC000000\n(bootloader) partition-size:modemst1:0x200000\n(bootloader) current-slot:a\n"
        case command.hasSuffix("getprop"): "[ro.product.brand]: [Test]\n[ro.product.model]: [Phone 1]\n[ro.boot.slot_suffix]: [_a]\n"
        case command.hasSuffix("uname -r"): "6.1.75-android14\n"
        case command.contains("ls -1Ap"): "DCIM/\nDownload/\nnotes.txt\n"
        default: ""
        }
        return CommandResult(exitCode: 0, output: output)
    }
}

@MainActor
final class AppTests: XCTestCase {
    func testRefreshSelectsThePhoneAndLoadsItsDetails() async {
        let model = AppModel(runner: SimulatedPhone())
        await model.refresh()
        XCTAssertEqual(model.device, Device(id: "TEST1234", mode: .system))
        XCTAssertEqual(model.details.first { $0.name == "型号" }?.value, "Phone 1")
    }

    func testOnlyOneJobRunsAndFailuresAreShown() async throws {
        let model = AppModel(runner: SimulatedPhone())
        model.start("甲") { throw ToolboxError("坏了") }
        model.start("乙") { XCTFail("a second job must not start") }
        try await waitUntil { !model.isBusy }
        XCTAssertEqual(model.failure, "坏了")
        XCTAssertEqual(model.log.map(\.isError), [false, true])
    }

    func testStopEndsAJobWithoutReportingAFailure() async throws {
        let model = AppModel(runner: SimulatedPhone())
        model.start("等待") { try await Task.sleep(for: .seconds(30)) }
        model.stop()
        try await waitUntil { !model.isBusy }
        XCTAssertNil(model.failure)
    }

    func testDeviceJobsNeedADevice() {
        let model = AppModel(runner: SimulatedPhone(mode: "none"))
        model.startOnDevice("重启") { _ in XCTFail("must not run") }
        XCTAssertNotNil(model.failure)
    }

    /// Lays out every page in a real window. Set SHOTS to a folder to keep pictures.
    func testEveryPageDraws() async throws {
        for page in Page.allCases {
            let model = AppModel(runner: SimulatedPhone(mode: page == .partitions ? "fastboot" : "device"))
            await model.refresh()
            let view = NSHostingView(rootView: RootView(page: page).environment(model).frame(width: 1040, height: 700))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = view
            try await Task.sleep(for: .milliseconds(300))
            view.layoutSubtreeIfNeeded()
            let picture = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: picture)
            if let folder = ProcessInfo.processInfo.environment["SHOTS"] {
                try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
                try picture.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: "\(page).png"))
            }
            window.close()
        }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition())
    }
}
