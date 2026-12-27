import Foundation

/// Bounds-checked reading of a firmware file. Offsets come from the file itself and are not trusted.
final class ImageFile {
    private let handle: FileHandle
    let length: Int64
    static let chunk: Int64 = 4 << 20

    init(_ url: URL) throws {
        handle = try FileHandle(forReadingFrom: url)
        length = Int64(try handle.seekToEnd())
    }

    deinit { try? handle.close() }

    func read(at offset: Int64, count: Int64) throws -> Data {
        guard offset >= 0, count >= 0, offset <= length, count <= length - offset, count <= Int64(Int32.max) else {
            throw ToolboxError("文件已损坏：数据范围超出文件大小")
        }
        guard count > 0 else { return Data() }
        try handle.seek(toOffset: UInt64(offset))
        guard let data = try handle.read(upToCount: Int(count)), data.count == Int(count) else {
            throw ToolboxError("文件读取不完整")
        }
        return data
    }

    func copy(at offset: Int64, count: Int64, to output: FileHandle) throws {
        var done: Int64 = 0
        while done < count {
            try Task.checkCancellation()
            let size = min(Self.chunk, count - done)
            try output.write(contentsOf: read(at: offset + done, count: size))
            done += size
        }
    }
}

struct OutputFolder {
    let url: URL

    init(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        self.url = url.standardizedFileURL
    }

    /// Creates a file for a name taken from firmware, refusing names that would leave the folder.
    func create(_ name: String) throws -> FileHandle {
        let parts = name.replacing("\\", with: "/").split(separator: "/").map(String.init)
        guard !parts.isEmpty, !parts.contains(".."), !name.contains("\0") else { throw ToolboxError("固件包含不安全的文件名：\(name)") }
        let file = parts.filter { $0 != "." }.reduce(url) { $0.appending(path: $1) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard FileManager.default.createFile(atPath: file.path, contents: nil) else { throw ToolboxError("无法创建文件：\(file.path)") }
        return try FileHandle(forWritingTo: file)
    }
}

extension Data {
    func little<T: FixedWidthInteger>(_ type: T.Type, at offset: Int) -> T {
        (0..<MemoryLayout<T>.size).reversed().reduce(0) { $0 << 8 | T(self[startIndex + offset + $1]) }
    }

    func big<T: FixedWidthInteger>(_ type: T.Type, at offset: Int) -> T {
        (0..<MemoryLayout<T>.size).reduce(0) { $0 << 8 | T(self[startIndex + offset + $1]) }
    }
}

public struct ExtractProgress: Sendable {
    public let fraction: Double
    public let message: String
}
public typealias ProgressHandler = @Sendable (ExtractProgress) -> Void
