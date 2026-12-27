import CBzip2
import Compression
import CryptoKit
import Foundation

/// Reads the partitions of a full Android OTA, from a payload.bin or from the ZIP it came in.
public final class PayloadFile: @unchecked Sendable {
    public struct Image: Identifiable, Hashable, Sendable {
        public let name: String
        public let size: Int64
        public var id: String { name }
    }

    private struct Operation { let type: UInt64, offset: Int64, length: Int64, extents: [(start: Int64, count: Int64)], hash: Data? }

    public let images: [Image]
    private let source: URL
    private let dataStart: Int64
    private let blockSize: Int64
    private let operations: [String: [Operation]]

    public init(_ url: URL) throws {
        source = url
        let file = try ImageFile(url)
        let base = try Self.payloadOffset(in: file)
        let header = try file.read(at: base, count: 24)
        guard header.starts(with: Data("CrAU".utf8)) else { throw ToolboxError("不是有效的 payload.bin 或全量包") }
        guard header.big(UInt64.self, at: 4) == 2 else { throw ToolboxError("不支持的 Payload 版本") }
        let manifestLength = Int64(clamping: header.big(UInt64.self, at: 12))
        guard manifestLength <= file.length else { throw ToolboxError("Payload 文件头已损坏") }
        dataStart = base + 24 + manifestLength + Int64(header.big(UInt32.self, at: 20))

        let manifest = try ProtoMessage(file.read(at: base + 24, count: manifestLength))
        let block = manifest.number(3).map { Int64(clamping: $0) } ?? 4096
        guard (512...1 << 20).contains(block) else { throw ToolboxError("Payload 块大小无效") }
        blockSize = block

        var images: [Image] = [], operations: [String: [Operation]] = [:]
        for data in manifest.messages(13) {
            let partition = try ProtoMessage(data)
            guard let name = partition.data(1).map({ String(decoding: $0, as: UTF8.self) }) else { throw ToolboxError("Payload 分区缺少名称") }
            let list = try partition.messages(8).map(Self.operation)
            var blocks: Int64 = 0
            for extent in list.flatMap(\.extents) { blocks = max(blocks, extent.start + extent.count) }
            let declared = try partition.data(7).flatMap { try ProtoMessage($0).number(1) }.map { Int64(clamping: $0) }
            images.append(Image(name: name, size: declared ?? blocks * block))
            operations[name] = list
        }
        self.images = images
        self.operations = operations
    }

    private static func operation(_ data: Data) throws -> Operation {
        let message = try ProtoMessage(data)
        let limit = UInt64(1) << 40
        let extents = try message.messages(6).map { data in
            let extent = try ProtoMessage(data)
            let start = extent.number(1) ?? 0, count = extent.number(2) ?? 0
            guard start < limit, count < limit else { throw ToolboxError("Payload 包含无效的写入范围") }
            return (start: Int64(start), count: Int64(count))
        }
        return Operation(type: message.number(1) ?? 0, offset: Int64(clamping: message.number(2) ?? 0),
                         length: Int64(clamping: message.number(3) ?? 0), extents: extents, hash: message.data(8))
    }

    public func extract(_ names: [String], to folder: URL, progress: ProgressHandler) throws {
        let file = try ImageFile(source)
        let output = try OutputFolder(folder)
        let total = max(names.reduce(0) { $0 + (operations[$1]?.count ?? 0) }, 1)
        var done = 0
        for image in images where names.contains(image.name) {
            let handle = try output.create(image.name + ".img")
            defer { try? handle.close() }
            try handle.truncate(atOffset: UInt64(image.size))
            for operation in operations[image.name] ?? [] {
                try Task.checkCancellation()
                try apply(operation, from: file, to: handle, imageSize: image.size)
                done += 1
                progress(ExtractProgress(fraction: Double(done) / Double(total), message: image.name))
            }
        }
    }

    private func apply(_ operation: Operation, from file: ImageFile, to handle: FileHandle, imageSize: Int64) throws {
        let size = operation.extents.reduce(0) { $0 + $1.count } * blockSize
        guard size <= imageSize + blockSize, operation.extents.allSatisfy({ ($0.start + $0.count) * blockSize <= imageSize + blockSize }) else {
            throw ToolboxError("Payload 写入范围超出分区大小")
        }
        // The new file is already filled with zeros.
        if [6, 7].contains(operation.type) { return }
        guard [0, 1, 8].contains(operation.type) else {
            throw ToolboxError(operation.type == 14 ? "该包使用 Zstandard 压缩，请使用完整版工具箱解包" : "这是增量包，缺少旧版本数据，请使用全量包")
        }
        guard operation.offset <= file.length else { throw ToolboxError("Payload 数据范围无效") }
        let raw = try file.read(at: dataStart + operation.offset, count: operation.length)
        if let hash = operation.hash, Data(SHA256.hash(data: raw)) != hash { throw ToolboxError("Payload 数据校验失败，文件可能不完整") }
        let data = switch operation.type {
        case 1: try Decompressor.bzip2(raw, size: Int(size))
        case 8: try Decompressor.xz(raw, size: Int(size))
        default: raw
        }
        guard Int64(data.count) <= size else { throw ToolboxError("Payload 数据长度不正确") }
        var position = data.startIndex
        for extent in operation.extents where position < data.endIndex {
            let end = min(position + Int(extent.count * blockSize), data.endIndex)
            try handle.seek(toOffset: UInt64(extent.start * blockSize))
            try handle.write(contentsOf: data[position..<end])
            position = end
        }
    }

    // MARK: ZIP

    /// Where payload.bin starts. OTA ZIPs store it uncompressed so phones can read it in place.
    private static func payloadOffset(in file: ImageFile) throws -> Int64 {
        guard try file.read(at: 0, count: min(4, file.length)) == Data([0x50, 0x4B, 3, 4]) else { return 0 }
        let tailLength = min(file.length, 66_000)
        let tailStart = file.length - tailLength
        let tail = try file.read(at: tailStart, count: tailLength)
        guard let end = tail.range(of: Data([0x50, 0x4B, 5, 6]), options: .backwards)?.lowerBound, tail.count - end >= 22 else {
            throw ToolboxError("ZIP 文件不完整")
        }
        var length = Int64(tail.little(UInt32.self, at: end + 12)), start = Int64(tail.little(UInt32.self, at: end + 16))
        if start == 0xFFFF_FFFF || length == 0xFFFF_FFFF {
            guard end >= 20 else { throw ToolboxError("ZIP 文件不完整") }
            let record = try file.read(at: Int64(clamping: tail.little(UInt64.self, at: end - 12)), count: 56)
            length = Int64(clamping: record.little(UInt64.self, at: 40))
            start = Int64(clamping: record.little(UInt64.self, at: 48))
        }
        let directory = try file.read(at: start, count: length)
        var at = 0
        while at + 46 <= directory.count, directory.little(UInt32.self, at: at) == 0x0201_4B50 {
            let nameLength = Int(directory.little(UInt16.self, at: at + 28)), extraLength = Int(directory.little(UInt16.self, at: at + 30))
            let next = at + 46 + nameLength + extraLength + Int(directory.little(UInt16.self, at: at + 32))
            guard next <= directory.count else { break }
            if directory.subdata(in: at + 46 ..< at + 46 + nameLength) == Data("payload.bin".utf8) {
                guard directory.little(UInt16.self, at: at + 10) == 0 else { throw ToolboxError("ZIP 中的 payload.bin 经过压缩，请先解压") }
                let extra = directory.subdata(in: at + 46 + nameLength ..< at + 46 + nameLength + extraLength)
                let local = try localHeader(directory, entry: at, extra: extra)
                let header = try file.read(at: local, count: 30)
                return local + 30 + Int64(header.little(UInt16.self, at: 26)) + Int64(header.little(UInt16.self, at: 28))
            }
            at = next
        }
        throw ToolboxError("ZIP 中没有 payload.bin")
    }

    private static func localHeader(_ directory: Data, entry: Int, extra: Data) throws -> Int64 {
        let offset = directory.little(UInt32.self, at: entry + 42)
        guard offset == UInt32.max else { return Int64(offset) }
        // ZIP64 lists only the fields that overflowed, in this order: size, compressed size, offset.
        let skipped = [20, 24].filter { directory.little(UInt32.self, at: entry + $0) == UInt32.max }.count * 8
        var at = 0
        while at + 4 <= extra.count {
            if extra.little(UInt16.self, at: at) == 1, at + 4 + skipped + 8 <= extra.count {
                return Int64(clamping: extra.little(UInt64.self, at: at + 4 + skipped))
            }
            at += 4 + Int(extra.little(UInt16.self, at: at + 2))
        }
        throw ToolboxError("ZIP64 信息已损坏")
    }
}

enum Decompressor {
    static func xz(_ data: Data, size: Int) throws -> Data {
        // One spare byte tells a full buffer apart from output that did not fit.
        var output = Data(count: size + 1)
        let count = output.withUnsafeMutableBytes { out in
            data.withUnsafeBytes { input in
                compression_decode_buffer(out.bindMemory(to: UInt8.self).baseAddress!, size + 1,
                                          input.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_LZMA)
            }
        }
        guard count > 0, count <= size else { throw ToolboxError("XZ 数据解压失败") }
        return output.prefix(count)
    }

    static func bzip2(_ data: Data, size: Int) throws -> Data {
        var input = data, output = Data(count: size), count = UInt32(size)
        let status = output.withUnsafeMutableBytes { out in
            input.withUnsafeMutableBytes { source in
                BZ2_bzBuffToBuffDecompress(out.bindMemory(to: CChar.self).baseAddress, &count,
                                           source.bindMemory(to: CChar.self).baseAddress, UInt32(source.count), 0, 0)
            }
        }
        guard status == BZ_OK else { throw ToolboxError("BZip2 数据解压失败") }
        return output.prefix(Int(count))
    }
}

/// Just enough of the protobuf wire format to read an update manifest.
struct ProtoMessage {
    private enum Value { case number(UInt64), data(Data) }
    private let fields: [(id: UInt64, value: Value)]

    init(_ data: Data) throws {
        var at = data.startIndex
        var fields: [(id: UInt64, value: Value)] = []
        func varint() throws -> UInt64 {
            var value: UInt64 = 0
            for shift in stride(from: UInt64(0), to: 64, by: 7) {
                guard at < data.endIndex else { break }
                let byte = data[at]
                at += 1
                value |= UInt64(byte & 0x7F) << shift
                if byte & 0x80 == 0 { return value }
            }
            throw ToolboxError("Payload 清单已损坏")
        }
        func take(_ count: UInt64) throws -> Data {
            guard count <= UInt64(data.endIndex - at) else { throw ToolboxError("Payload 清单已损坏") }
            defer { at += Int(count) }
            return data[at ..< at + Int(count)]
        }
        while at < data.endIndex {
            let tag = try varint()
            switch tag & 7 {
            case 0: fields.append((tag >> 3, .number(try varint())))
            case 1: _ = try take(8)
            case 2: fields.append((tag >> 3, .data(try take(varint()))))
            case 5: _ = try take(4)
            default: throw ToolboxError("Payload 清单已损坏")
            }
        }
        self.fields = fields
    }

    func number(_ id: UInt64) -> UInt64? {
        fields.lazy.compactMap { if $0.id == id, case .number(let value) = $0.value { value } else { nil } }.first
    }
    func messages(_ id: UInt64) -> [Data] {
        fields.compactMap { if $0.id == id, case .data(let value) = $0.value { value } else { nil } }
    }
    func data(_ id: UInt64) -> Data? { messages(id).first }
}
