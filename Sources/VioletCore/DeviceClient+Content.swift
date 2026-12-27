import Foundation

// MARK: Apps
public extension DeviceClient {
    func apps(on device: Device, system: Bool) async throws -> [AndroidApp] {
        let scope = system ? "-s" : "-3"
        let disabled = Set(Self.packages(try await shell(device, "pm list packages -d \(scope)")))
        return Self.packages(try await shell(device, "pm list packages \(scope)")).sorted()
            .map { AndroidApp(id: $0, isEnabled: !disabled.contains($0)) }
    }

    func setEnabled(_ enabled: Bool, app: String, on device: Device) async throws {
        let app = try Self.package(app)
        try expect("new state", in: await shell(device, enabled ? "pm enable \(app)" : "pm disable-user --user 0 \(app)"))
    }

    func clearData(of app: String, on device: Device) async throws {
        try expect("Success", in: await shell(device, "pm clear \(Self.package(app))"))
    }

    func uninstall(_ app: String, from device: Device) async throws {
        try expect("Success", in: await shell(device, "pm uninstall --user 0 \(Self.package(app))"))
    }

    func install(_ apk: URL, on device: Device) async throws {
        try await adb(device, ["install", "-r", apk.path])
    }

    /// Saves an app's installer files. Apps delivered in pieces produce several files.
    func extract(_ app: String, from device: Device, to folder: URL) async throws {
        let app = try Self.package(app)
        let paths = Self.packages(try await shell(device, "pm path \(app)"))
        guard !paths.isEmpty else { throw ToolboxError("没有找到 \(app) 的安装包") }
        let destination = folder.appending(path: app)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        for path in paths { try await adb(device, ["pull", path, destination.path]) }
    }

    private static func packages(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).filter { $0.hasPrefix("package:") }.map { String($0.dropFirst(8)) }
    }

    /// `pm` prints failures while still exiting with success on many Android versions.
    private func expect(_ marker: String, in output: String) throws {
        guard output.contains(marker) else { throw ToolboxError(output.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    private static func package(_ name: String) throws -> String {
        guard name.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.]*/) != nil else { throw ToolboxError("无效的包名：\(name)") }
        return name
    }
}

// MARK: Files
public extension DeviceClient {
    func files(in folder: String, on device: Device) async throws -> [RemoteFile] {
        try await shell(device, "ls -1Ap \(Self.quote(folder + "/"))").split(whereSeparator: \.isNewline).map { line in
            let isFolder = line.hasSuffix("/")
            return RemoteFile(name: String(isFolder ? line.dropLast() : line), isFolder: isFolder)
        }.sorted { $0.isFolder != $1.isFolder ? $0.isFolder : $0.name < $1.name }
    }

    func pull(_ path: String, from device: Device, to folder: URL, onLine: LineHandler? = nil) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try await adb(device, ["pull", "-a", path, folder.path], onLine: onLine)
    }

    func push(_ file: URL, to folder: String, on device: Device, onLine: LineHandler? = nil) async throws {
        try await adb(device, ["push", file.path, folder + "/"], onLine: onLine)
    }
}
