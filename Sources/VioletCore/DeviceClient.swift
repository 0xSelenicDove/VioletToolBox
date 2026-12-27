import Foundation

/// Finds phones, describes them and restarts them. Partition, app and file work is in the extensions.
public struct DeviceClient: Sendable {
    let runner: CommandRunning
    public init(runner: CommandRunning = ProcessRunner()) { self.runner = runner }

    public func devices() async throws -> [Device] {
        async let adb = runner.check(.adb, ["devices"])
        async let fastboot = runner.check(.fastboot, ["devices"])
        return try await Device.parseADB(adb) + Device.parseFastboot(fastboot)
    }

    // MARK: Wireless debugging

    public func pair(address: String, code: String) async throws -> String {
        try reportingFailure(await runner.check(.adb, ["pair", Self.address(address), code.trimmingCharacters(in: .whitespaces)]))
    }

    public func connect(address: String) async throws -> String {
        try reportingFailure(await runner.check(.adb, ["connect", Self.address(address)]))
    }

    /// adb reports some connection failures in its output while exiting with success.
    private func reportingFailure(_ output: String) throws -> String {
        let text = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !["failed", "cannot", "unable"].contains(where: text.lowercased().contains) else { throw ToolboxError(text) }
        return text
    }

    private static func address(_ text: String) throws -> String {
        let value = text.trimmingCharacters(in: .whitespaces)
        guard value.wholeMatch(of: /[A-Za-z0-9\[][A-Za-z0-9.\-\]:]*:\d{1,5}/) != nil else { throw ToolboxError("地址格式应为 IP:端口") }
        return value
    }

    // MARK: Information

    private static let lockProperty = "ro.boot.flash.locked"
    private static let properties: [(String, String)] = [
        ("品牌", "ro.product.brand"), ("型号", "ro.product.model"), ("代号", "ro.product.device"),
        ("Android 版本", "ro.build.version.release"), ("系统版本", "ro.build.display.id"),
        ("安全补丁", "ro.build.version.security_patch"), ("当前槽位", "ro.boot.slot_suffix"),
        ("Bootloader", lockProperty), ("处理器", "ro.soc.model")
    ]

    public func details(of device: Device) async throws -> [DeviceDetail] {
        switch device.mode {
        case .system, .recovery:
            let properties = Self.parseProperties(try await shell(device, "getprop"))
            let kernel = try await shell(device, "uname -r").trimmingCharacters(in: .whitespacesAndNewlines)
            // Prints the path of a root program, or nothing. It does not ask for root, and finding none is not an error.
            let isRooted = try await shell(device, "command -v su || command -v magisk || true").hasPrefix("/")
            return Self.properties.map { name, key in
                let value = properties[key] ?? ""
                return DeviceDetail(name: name, value: key == Self.lockProperty ? Self.lockState(value, isRooted: isRooted) : Self.describe(key, value))
            }
                + [DeviceDetail(name: "内核版本", value: kernel)]
        case .fastboot:
            let text = try await variables(device)
            return [("产品", "product"), ("当前槽位", "current-slot"), ("已解锁", "unlocked"), ("FastbootD", "is-userspace")]
                .map { DeviceDetail(name: $0, value: Self.variable($1, in: text) ?? "--") }
        case .sideload, .unauthorized, .offline:
            return []
        }
    }

    static func parseProperties(_ text: String) -> [String: String] {
        Dictionary(text.matches(of: /\[([^\]]+)\]: \[([^\]]*)\]/).map { (String($0.1), String($0.2)) }, uniquingKeysWith: { $1 })
    }

    static func variable(_ name: String, in text: String) -> String? {
        text.split(whereSeparator: \.isNewline).lazy.compactMap { line -> String? in
            let line = line.replacing("(bootloader) ", with: "")
            guard line.hasPrefix(name + ":") else { return nil }
            return line.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces)
        }.first
    }

    /// Root managers such as Magisk rewrite this property to "locked", but a locked bootloader
    /// would not have started a rooted system.
    static func lockState(_ value: String, isRooted: Bool) -> String {
        switch value {
        case "": "--"
        case "0": "已解锁"
        default: isRooted ? "已解锁（检测到 Root）" : "已锁定"
        }
    }

    private static func describe(_ key: String, _ value: String) -> String {
        switch (key, value) {
        case (_, ""): "--"
        case ("ro.boot.slot_suffix", _): value.replacing("_", with: "").uppercased()
        default: value
        }
    }

    // MARK: Restarting and slots

    public func reboot(_ device: Device, to target: RebootTarget) async throws {
        let arguments = switch target {
        case .system: ["reboot"]
        case .recovery: ["reboot", "recovery"]
        case .fastboot: ["reboot", "bootloader"]
        case .fastbootd: ["reboot", "fastboot"]
        case .edl: device.mode == .fastboot ? ["oem", "edl"] : ["reboot", "edl"]
        }
        if device.mode == .fastboot {
            try await fastboot(device, arguments)
        } else {
            try await adb(device, arguments)
        }
    }

    /// Switches to the slot that is not in use and returns its name.
    public func switchSlot(_ device: Device) async throws -> String {
        try requireFastboot(device)
        guard let current = Self.variable("current-slot", in: try await variables(device)), ["a", "b"].contains(current) else {
            throw ToolboxError("该设备没有 A/B 槽位")
        }
        let next = current == "a" ? "b" : "a"
        try await fastboot(device, ["set_active", next])
        return next
    }

    // MARK: Shared helpers

    static func quote(_ text: String) -> String { "'" + text.replacing("'", with: "'\\''") + "'" }

    func shell(_ device: Device, _ command: String) async throws -> String {
        try await runner.check(.adb, ["-s", device.id, "shell", command])
    }

    func adb(_ device: Device, _ arguments: [String], onLine: LineHandler? = nil) async throws {
        try await runner.check(.adb, ["-s", device.id] + arguments, onLine: onLine)
    }

    func fastboot(_ device: Device, _ arguments: [String], onLine: LineHandler? = nil) async throws {
        try await runner.check(.fastboot, ["-s", device.id] + arguments, onLine: onLine)
    }

    func variables(_ device: Device) async throws -> String {
        try await runner.check(.fastboot, ["-s", device.id, "getvar", "all"])
    }

    func requireFastboot(_ device: Device) throws {
        guard device.mode == .fastboot else { throw ToolboxError("请先将设备重启到 Fastboot") }
    }
}
