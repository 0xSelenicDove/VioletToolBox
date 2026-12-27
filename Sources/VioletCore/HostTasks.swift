import Foundation

public struct MirrorOptions: Sendable {
    public var megabits = 8, framesPerSecond = 60, maximumSize = 1920
    public var staysAwake = true, screenOff = false, alwaysOnTop = false
    public init() {}

    var arguments: [String] {
        ["--video-bit-rate", "\(megabits)M", "--max-fps", "\(framesPerSecond)", "--max-size", "\(maximumSize)"]
            + (staysAwake ? ["--stay-awake"] : []) + (screenOff ? ["--turn-screen-off"] : [])
            + (alwaysOnTop ? ["--always-on-top"] : [])
    }
}

/// Jobs that run on the Mac rather than on the phone.
public struct HostTasks: Sendable {
    let runner: CommandRunning
    public init(runner: CommandRunning = ProcessRunner()) { self.runner = runner }

    /// Runs until the mirror window is closed.
    public func mirror(_ device: Device, options: MirrorOptions, onLine: LineHandler? = nil) async throws {
        try await runner.check(.scrcpy, ["--serial", device.id] + options.arguments, onLine: onLine)
    }

    /// Downloads a file, continuing where an earlier attempt stopped.
    public func download(_ address: String, to folder: URL, connections: Int, onLine: LineHandler? = nil) async throws {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(url.scheme?.lowercased()), url.host() != nil else {
            throw ToolboxError("请输入 http 或 https 链接")
        }
        let count = String(min(max(connections, 1), 16))
        try await runner.check(.aria2c, [
            "--continue=true", "--max-connection-per-server=\(count)", "--split=\(count)", "--min-split-size=1M",
            "--auto-file-renaming=false", "--summary-interval=1", "--console-log-level=warn", "--dir=\(folder.path)",
            "--", url.absoluteString
        ], onLine: onLine)
    }

    /// Patches a boot or init_boot image with a KernelSU module and returns the new file.
    public func patch(_ image: URL, module: URL, kmi: String, to folder: URL, onLine: LineHandler? = nil) async throws -> URL {
        let output = folder.appending(path: image.deletingPathExtension().lastPathComponent + "-patched.img")
        guard output.standardizedFileURL != image.standardizedFileURL else { throw ToolboxError("输出文件不能覆盖原始镜像") }
        if FileManager.default.fileExists(atPath: output.path) { try FileManager.default.removeItem(at: output) }
        try await runner.check(.ksud, [
            "boot-patch", "-b", image.path, "-m", module.path, "--kmi", kmi,
            "--out", folder.path, "--out-name", output.lastPathComponent
        ], onLine: onLine)
        guard FileManager.default.fileExists(atPath: output.path) else { throw ToolboxError("ksud 没有生成修补后的镜像") }
        return output
    }
}
