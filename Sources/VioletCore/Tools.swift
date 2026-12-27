import Foundation

/// Command line programs the app drives.
public enum Tool: String, CaseIterable, Sendable {
    case adb, fastboot, scrcpy, aria2c, ksud
    case sevenZip = "7zz"

    var fileNames: [String] {
        switch self {
        case .sevenZip: ["7zz", "7z", "7za"]
        case .ksud: ["ksud-aarch64-apple-darwin", "ksud"]
        default: [rawValue]
        }
    }

    public var purpose: String {
        switch self {
        case .adb: "连接系统中的设备"
        case .fastboot: "刷写与擦除分区"
        case .scrcpy: "投屏"
        case .aria2c: "断点续传"
        case .sevenZip: "解包 ZIP 格式的 OFP"
        case .ksud: "KernelSU 修补"
        }
    }

    public var installHint: String {
        switch self {
        case .adb, .fastboot: "brew install android-platform-tools"
        case .scrcpy: "brew install scrcpy"
        case .aria2c: "brew install aria2"
        case .sevenZip: "brew install sevenzip"
        case .ksud: "将 macOS 版 ksud 放到 \(ToolLocator.userFolder.path)"
        }
    }
}

public struct ToolLocator: Sendable {
    public static let userFolder = URL.applicationSupportDirectory.appending(path: "VioletToolBox/tools")

    let folders: [URL]

    public init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let sdks = ["ANDROID_HOME", "ANDROID_SDK_ROOT"].compactMap { environment[$0] }.map { $0 + "/platform-tools" }
        let fixed = [
            NSHomeDirectory() + "/Library/Android/sdk/platform-tools",
            "/opt/homebrew/bin", "/usr/local/bin",
            "/opt/homebrew/share/android-commandlinetools/platform-tools"
        ]
        let path = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        folders = [Self.userFolder] + (sdks + fixed + path).map { URL(filePath: $0) }
    }

    init(folders: [URL]) { self.folders = folders }

    public func locate(_ tool: Tool) -> URL? {
        folders.lazy.flatMap { folder in tool.fileNames.map { folder.appending(path: $0) } }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    public func require(_ tool: Tool) throws -> URL {
        guard let url = locate(tool) else { throw ToolboxError("未找到 \(tool.rawValue)。安装方法：\(tool.installHint)") }
        return url
    }

    /// scrcpy starts adb itself, so it has to be told which one to use.
    var childEnvironment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = folders.map(\.path).joined(separator: ":")
        if let adb = locate(.adb) { environment["ADB"] = adb.path }
        return environment
    }
}
