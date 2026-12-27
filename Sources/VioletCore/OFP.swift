import CommonCrypto
import CryptoKit
import Foundation

/// Unpacks OPPO and realme OFP firmware. The keys and layout follow bkerler/oppo_decrypt (MIT).
public struct OFPExtractor: Sendable {
    /// Each row holds a mask, an encoded key and an encoded IV; two-part rows are used as they are.
    private static let qualcommKeys: [[String]] = [
        ["27827963787265EF89D126B69A495A21", "82C50203285A2CE7D8C3E198383CE94C", "422DD5399181E223813CD8ECDF2E4D72"],
        ["E11AA7BB558A436A8375FD15DDD4651F", "77DDF6A0696841F6B74782C097835169", "A739742384A44E8BA45207AD5C3700EA"],
        ["67657963787565E837D226B69A495D21", "F6C50203515A2CE7D8C3E1F938B7E94C", "42F2D5399137E2B2813CD8ECDF2F4D72"],
        ["3C2D518D9BF2E4279DC758CD535147C3", "87C74A29709AC1BF2382276C4E8DF232", "598D92E967265E9BCABE2469FE4A915E"],
        ["8FB8FB261930260BE945B841AEFA9FD4", "E529E82B28F5A2F8831D860AE39E425D", "8A09DA60ED36F125D64709973372C1CF"],
        ["E8AE288C0192C54BF10C5707E9C4705B", "D64FC385DCD52A3C9B5FBA8650F92EDA", "79051FD8D8B6297E2E4559E997F63B7F"]
    ]
    private static let mediaTekKeys: [[String]] = [
        ["67657963787565E837D226B69A495D21", "F6C50203515A2CE7D8C3E1F938B7E94C", "42F2D5399137E2B2813CD8ECDF2F4D72"],
        ["9E4F32639D21357D37D226B69A495D21", "A3D8D358E42F5A9E931DD3917D9A3218", "386935399137416B67416BECF22F519A"],
        ["892D57E92A4D8A975E3C216B7C9DE189", "D26DF2D9913785B145D18C7219B89F26", "516989E4A1BFC78B365C6BC57D944391"],
        ["27827963787265EF89D126B69A495A21", "82C50203285A2CE7D8C3E198383CE94C", "422DD5399181E223813CD8ECDF2E4D72"],
        ["3C4A618D9BF2E4279DC758CD535147C3", "87B13D29709AC1BF2382276C4E8DF232", "59B7A8E967265E9BCABE2469FE4A915E"],
        ["1C3288822BF824259DC852C1733127D3", "E7918D22799181CF2312176C9E2DF298", "3247F889A7B6DECBCA3E28693E4AAAFE"],
        ["1E4F32239D65A57D37D2266D9A775D43", "A332D3C3E42F5A3E931DD991729A321D", "3F2A35399A373377674155ECF28FD19A"],
        ["122D57E92A518AFF5E3C786B7C34E189", "DD6DF2D9543785674522717219989FB0", "12698965A132C76136CC88C5DD94EE91"],
        ["ab3f76d7989207f2", "2bf515b3a9737835"]
    ]
    static let zipPassword = "flash@realme$50E7F7D847732396F1582CD62DD385ED7ABB0897"
    private static let encryptedPrefix: Int64 = 0x40000

    let runner: CommandRunning
    public init(runner: CommandRunning = ProcessRunner()) { self.runner = runner }

    public func extract(_ source: URL, to folder: URL, progress: ProgressHandler) async throws {
        let file = try ImageFile(source)
        let output = try OutputFolder(folder)
        let head = try file.read(at: 0, count: 16)
        if head.starts(with: Data("PK".utf8)) {
            progress(ExtractProgress(fraction: 0, message: "识别为加密 ZIP"))
            try await runner.check(.sevenZip, ["x", "-y", "-p" + Self.zipPassword, "-o" + output.url.path, source.path])
        } else if let key = try Self.mediaTekKeys.lazy.map(Cipher.init).first(where: { try $0.decrypt(head).starts(with: Data("MMM".utf8)) }) {
            try Self.extractMediaTek(file, key: key, to: output, progress: progress)
        } else {
            try Self.extractQualcomm(file, to: output, progress: progress)
        }
        progress(ExtractProgress(fraction: 1, message: "解包完成"))
    }

    // MARK: MediaTek

    private static func extractMediaTek(_ file: ImageFile, key: Cipher, to output: OutputFolder, progress: ProgressHandler) throws {
        let headerLength: Int64 = 0x6C, entryLength = 0x60
        let header = unshuffle(try file.read(at: file.length - headerLength, count: headerLength))
        let count = Int(header.little(UInt16.self, at: 72))
        guard count > 0 else { throw ToolboxError("联发科 OFP 文件表无效") }
        let tableLength = Int64(count * entryLength)
        let table = unshuffle(try file.read(at: file.length - headerLength - tableLength, count: tableLength))
        for index in 0..<count {
            try Task.checkCancellation()
            let entry = table.subdata(in: index * entryLength ..< (index + 1) * entryLength)
            let name = String(decoding: entry[56..<88].prefix { $0 != 0 }, as: UTF8.self)
            let start = Int64(bitPattern: entry.little(UInt64.self, at: 32))
            let length = Int64(bitPattern: entry.little(UInt64.self, at: 40))
            let encrypted = Int64(bitPattern: entry.little(UInt64.self, at: 48))
            progress(ExtractProgress(fraction: Double(index) / Double(count), message: name))
            try write(name, from: file, at: start, length: length, encrypted: min(encrypted, length), key: key, to: output)
        }
    }

    private static func unshuffle(_ data: Data) -> Data {
        let key = Array("geyixue".utf8)
        return Data(data.enumerated().map { key[$0.offset % key.count] ^ ($0.element << 4 | $0.element >> 4) })
    }

    // MARK: Qualcomm

    struct Entry: Hashable {
        let name: String, start: Int64, length: Int64, encrypted: Int64
    }

    private static func extractQualcomm(_ file: ImageFile, to output: OutputFolder, progress: ProgressHandler) throws {
        guard let page = try [Int64(0x200), 0x1000].first(where: {
            guard file.length >= $0 else { return false }
            return try file.read(at: file.length - $0 + 0x10, count: 4).little(UInt32.self, at: 0) == 0x7CEF
        }) else { throw ToolboxError("无法识别 OFP 文件格式") }

        let metadata = try file.read(at: file.length - page + 0x14, count: 8)
        let offset = Int64(metadata.little(UInt32.self, at: 0)) * page
        var length = Int64(metadata.little(UInt32.self, at: 4))
        if length < 200 { length = file.length - page - offset - 0x57 }
        let encrypted = try file.read(at: offset, count: length)

        for row in qualcommKeys {
            let key = Cipher(row)
            let text = try key.decrypt(encrypted)
            guard let start = text.range(of: Data("<?xml".utf8))?.lowerBound, let end = text.lastIndex(of: UInt8(ascii: ">")), end > start else { continue }
            let xml = Data(text[start...end])
            let entries = try parse(xml, page: page)
            let profile = try output.create("ProFile.xml")
            try profile.write(contentsOf: xml)
            try profile.close()
            for (index, entry) in entries.enumerated() {
                try Task.checkCancellation()
                progress(ExtractProgress(fraction: Double(index) / Double(entries.count), message: entry.name))
                try write(entry.name, from: file, at: entry.start, length: entry.length, encrypted: entry.encrypted, key: key, to: output)
            }
            return
        }
        throw ToolboxError("没有匹配的高通 OFP 密钥，该固件格式可能过新")
    }

    static func parse(_ xml: Data, page: Int64) throws -> [Entry] {
        let document = try FirmwareXML(xml)
        var seen = Set<Entry>()
        return try document.elements.compactMap { element -> Entry? in
            guard let name = element["Path"] ?? element["filename"], !name.isEmpty,
                  let start = element.number("FileOffsetInSrc") ?? element.number("SizeInSectorInSrc") else { return nil }
            let bytes = element.number("SizeInByteInSrc") ?? 0
            let sectors = element.number("SizeInSectorInSrc") ?? 0
            let isRaw = ["Config", "Provision", "ChainedTableOfDigests", "DigestsToSign", "Firmware"].contains(element.parent)
            let isPlain = ["DigestsToSign", "ChainedTableOfDigests", "Firmware"].contains(element.parent)
            let length = sectors > 0 && !(isRaw && bytes > 0) ? try multiply(sectors, page) : bytes
            guard length > 0 else { return nil }
            let encrypted = isPlain ? 0 : element.parent == "Sahara" ? bytes : min(encryptedPrefix, bytes)
            return Entry(name: name, start: try multiply(start, page), length: length, encrypted: min(max(encrypted, 0), length))
        }.filter { seen.insert($0).inserted }
    }

    static func multiply(_ a: Int64, _ b: Int64) throws -> Int64 {
        let (value, overflow) = a.multipliedReportingOverflow(by: b)
        guard !overflow, value >= 0 else { throw ToolboxError("固件文件表包含无效的偏移") }
        return value
    }

    private static func write(_ name: String, from file: ImageFile, at start: Int64, length: Int64, encrypted: Int64,
                              key: Cipher, to output: OutputFolder) throws {
        let handle = try output.create(name)
        defer { try? handle.close() }
        if encrypted > 0 { try handle.write(contentsOf: key.decrypt(file.read(at: start, count: encrypted))) }
        try file.copy(at: start + max(encrypted, 0), count: length - max(encrypted, 0), to: handle)
    }

    // MARK: Encryption

    /// AES-128 in CFB mode with a key and IV derived from a table row.
    struct Cipher {
        let key: [UInt8], iv: [UInt8]

        init(_ row: [String]) {
            guard row.count == 3 else {
                (key, iv) = (Array(row[0].utf8), Array(row[1].utf8))
                return
            }
            let mask = Self.bytes(row[0])
            func derive(_ text: String) -> [UInt8] {
                let mixed = zip(Self.bytes(text), mask).map { ($0 ^ $1) << 4 | ($0 ^ $1) >> 4 }
                let digest = Insecure.MD5.hash(data: mixed).map { String(format: "%02x", $0) }.joined()
                return Array(digest.utf8.prefix(16))
            }
            (key, iv) = (derive(row[1]), derive(row[2]))
        }

        private static func bytes(_ hex: String) -> [UInt8] {
            stride(from: 0, to: hex.count, by: 2).compactMap { UInt8(hex.dropFirst($0).prefix(2), radix: 16) }
        }

        func decrypt(_ data: Data) throws -> Data { try apply(CCOperation(kCCDecrypt), data) }
        func encrypt(_ data: Data) throws -> Data { try apply(CCOperation(kCCEncrypt), data) }

        private func apply(_ operation: CCOperation, _ data: Data) throws -> Data {
            var cryptor: CCCryptorRef?
            guard CCCryptorCreateWithMode(operation, CCMode(kCCModeCFB), CCAlgorithm(kCCAlgorithmAES), CCPadding(ccNoPadding),
                                          iv, key, key.count, nil, 0, 0, 0, &cryptor) == kCCSuccess, let cryptor else {
                throw ToolboxError("无法初始化解密")
            }
            defer { CCCryptorRelease(cryptor) }
            var output = Data(count: data.count), moved = 0
            let status = output.withUnsafeMutableBytes { out in
                data.withUnsafeBytes { CCCryptorUpdate(cryptor, $0.baseAddress, data.count, out.baseAddress, data.count, &moved) }
            }
            guard status == kCCSuccess, moved == data.count else { throw ToolboxError("解密失败") }
            return output
        }
    }
}
