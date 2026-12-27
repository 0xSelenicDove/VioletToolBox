import Foundation

public extension DeviceClient {
    func partitions(of device: Device) async throws -> [Partition] {
        if device.mode == .fastboot {
            let list = Partition.parseGetvar(try await variables(device))
            guard !list.isEmpty else { throw ToolboxError("该设备的 Fastboot 没有提供分区表，可重启到 FastbootD 后重试") }
            return list
        }
        let script = "for p in /dev/block/by-name/*; do echo \"${p##*/} $(blockdev --getsize64 $p)\"; done"
        let list = Partition.parseADB(try await shell(device, Self.rootCommand(device, script)))
        guard !list.isEmpty else { throw ToolboxError("没有读到分区表，请确认已授予 Shell Root 权限") }
        return list
    }

    /// Copies a partition to the Mac through adb. The file only gets its final name once its size is right.
    func read(_ partition: Partition, from device: Device, to file: URL) async throws {
        let name = try Partition.validated(partition.name)
        guard device.mode != .fastboot else { throw ToolboxError("请在系统或 Recovery 中回读分区") }
        guard let size = partition.size else { throw ToolboxError("未知的分区大小：\(name)") }
        let part = file.appendingPathExtension("part")
        do {
            let command = Self.rootCommand(device, "dd if=/dev/block/by-name/\(name) bs=4194304 2>/dev/null")
            try await runner.check(.adb, ["-s", device.id, "exec-out", command], savingTo: part)
            let written = try Self.size(of: part)
            guard written == size else { throw ToolboxError("\(name) 回读不完整：应为 \(size) 字节，实际 \(written) 字节") }
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
            try FileManager.default.moveItem(at: part, to: file)
        } catch {
            try? FileManager.default.removeItem(at: part)
            throw error
        }
    }

    func flash(_ image: URL, to partition: String, of device: Device, onLine: LineHandler? = nil) async throws {
        try requireFastboot(device)
        let name = try Partition.writable(partition)
        guard try Self.size(of: image) > 0 else { throw ToolboxError("镜像是空文件：\(image.lastPathComponent)") }
        try await fastboot(device, ["flash", name, image.path], onLine: onLine)
    }

    func erase(_ partition: String, of device: Device, onLine: LineHandler? = nil) async throws {
        try requireFastboot(device)
        try await fastboot(device, ["erase", Partition.writable(partition)], onLine: onLine)
    }

    private static func size(of file: URL) throws -> Int64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        return (attributes[.size] as? NSNumber)?.int64Value ?? 0
    }

    private static func rootCommand(_ device: Device, _ script: String) -> String {
        device.mode == .recovery ? script : "su -c " + quote(script)
    }
}
