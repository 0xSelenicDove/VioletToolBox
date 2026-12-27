import Foundation

/// Unpacks OnePlus OPS firmware. The cipher and tables follow bkerler/oppo_decrypt (MIT).
public enum OPSExtractor {
    private static let sector: Int64 = 0x200

    public static func extract(_ source: URL, to folder: URL, progress: ProgressHandler) throws {
        let file = try ImageFile(source)
        let output = try OutputFolder(folder)
        let (cipher, xml) = try settings(of: file)
        let copy = try output.create("settings.xml")
        try copy.write(contentsOf: xml)
        try copy.close()

        let entries = try parse(xml)
        guard !entries.isEmpty else { throw ToolboxError("settings.xml 中没有可提取的文件") }
        for (index, entry) in entries.enumerated() {
            try Task.checkCancellation()
            progress(ExtractProgress(fraction: Double(index) / Double(entries.count), message: entry.name))
            let handle = try output.create(entry.name)
            defer { try? handle.close() }
            if entry.isEncrypted {
                try handle.write(contentsOf: cipher.decrypt(file.read(at: entry.start, count: entry.length)))
            } else {
                try file.copy(at: entry.start, count: entry.length, to: handle)
            }
        }
        progress(ExtractProgress(fraction: 1, message: "解包完成"))
    }

    private static func settings(of file: ImageFile) throws -> (OPSCipher, Data) {
        let footer = try file.read(at: file.length - sector, count: sector)
        let length = Int64(footer.little(UInt32.self, at: 0x18))
        let padded = length + sector - length % sector
        if length > 0, let encrypted = try? file.read(at: file.length - sector - padded, count: padded) {
            for cipher in OPSCipher.all {
                let xml = cipher.decrypt(encrypted).prefix(Int(length))
                if xml.range(of: Data("xml ".utf8)) != nil, (try? FirmwareXML(Data(xml))) != nil { return (cipher, Data(xml)) }
            }
        }
        throw ToolboxError("无法识别 OPS 密钥，仅支持 MBox 4、5、6 格式")
    }

    struct Entry: Hashable { let name: String, start: Int64, length: Int64, isEncrypted: Bool }

    static func parse(_ xml: Data) throws -> [Entry] {
        var seen = Set<Entry>()
        return try FirmwareXML(xml).elements.compactMap { element -> Entry? in
            let section = element.section.uppercased()
            let isListed = section.contains("PROGRAM") || (["SAHARA", "UFS_PROVISION"].contains(section) && element.name.uppercased() == "FILE")
            guard isListed, let name = element["Path"] ?? element["filename"], !name.isEmpty,
                  let offset = element.number("FileOffsetInSrc"), let length = element.number("SizeInByteInSrc"), length > 0 else { return nil }
            return Entry(name: name, start: try OFPExtractor.multiply(offset, sector), length: length, isEncrypted: section == "SAHARA")
        }.filter { seen.insert($0).inserted }
    }
}

/// OnePlus's own variation on AES, used as a keystream that depends on the previous encrypted block.
struct OPSCipher {
    private static let sbox: [UInt8] = [
        0x63, 0x7C, 0x77, 0x7B, 0xF2, 0x6B, 0x6F, 0xC5, 0x30, 0x01, 0x67, 0x2B, 0xFE, 0xD7, 0xAB, 0x76,
        0xCA, 0x82, 0xC9, 0x7D, 0xFA, 0x59, 0x47, 0xF0, 0xAD, 0xD4, 0xA2, 0xAF, 0x9C, 0xA4, 0x72, 0xC0,
        0xB7, 0xFD, 0x93, 0x26, 0x36, 0x3F, 0xF7, 0xCC, 0x34, 0xA5, 0xE5, 0xF1, 0x71, 0xD8, 0x31, 0x15,
        0x04, 0xC7, 0x23, 0xC3, 0x18, 0x96, 0x05, 0x9A, 0x07, 0x12, 0x80, 0xE2, 0xEB, 0x27, 0xB2, 0x75,
        0x09, 0x83, 0x2C, 0x1A, 0x1B, 0x6E, 0x5A, 0xA0, 0x52, 0x3B, 0xD6, 0xB3, 0x29, 0xE3, 0x2F, 0x84,
        0x53, 0xD1, 0x00, 0xED, 0x20, 0xFC, 0xB1, 0x5B, 0x6A, 0xCB, 0xBE, 0x39, 0x4A, 0x4C, 0x58, 0xCF,
        0xD0, 0xEF, 0xAA, 0xFB, 0x43, 0x4D, 0x33, 0x85, 0x45, 0xF9, 0x02, 0x7F, 0x50, 0x3C, 0x9F, 0xA8,
        0x51, 0xA3, 0x40, 0x8F, 0x92, 0x9D, 0x38, 0xF5, 0xBC, 0xB6, 0xDA, 0x21, 0x10, 0xFF, 0xF3, 0xD2,
        0xCD, 0x0C, 0x13, 0xEC, 0x5F, 0x97, 0x44, 0x17, 0xC4, 0xA7, 0x7E, 0x3D, 0x64, 0x5D, 0x19, 0x73,
        0x60, 0x81, 0x4F, 0xDC, 0x22, 0x2A, 0x90, 0x88, 0x46, 0xEE, 0xB8, 0x14, 0xDE, 0x5E, 0x0B, 0xDB,
        0xE0, 0x32, 0x3A, 0x0A, 0x49, 0x06, 0x24, 0x5C, 0xC2, 0xD3, 0xAC, 0x62, 0x91, 0x95, 0xE4, 0x79,
        0xE7, 0xC8, 0x37, 0x6D, 0x8D, 0xD5, 0x4E, 0xA9, 0x6C, 0x56, 0xF4, 0xEA, 0x65, 0x7A, 0xAE, 0x08,
        0xBA, 0x78, 0x25, 0x2E, 0x1C, 0xA6, 0xB4, 0xC6, 0xE8, 0xDD, 0x74, 0x1F, 0x4B, 0xBD, 0x8B, 0x8A,
        0x70, 0x3E, 0xB5, 0x66, 0x48, 0x03, 0xF6, 0x0E, 0x61, 0x35, 0x57, 0xB9, 0x86, 0xC1, 0x1D, 0x9E,
        0xE1, 0xF8, 0x98, 0x11, 0x69, 0xD9, 0x8E, 0x94, 0x9B, 0x1E, 0x87, 0xE9, 0xCE, 0x55, 0x28, 0xDF,
        0x8C, 0xA1, 0x89, 0x0D, 0xBF, 0xE6, 0x42, 0x68, 0x41, 0x99, 0x2D, 0x0F, 0xB0, 0x54, 0xBB, 0x16
    ]
    private static let mbox5: [UInt8] = [
        0x60, 0x8A, 0x3F, 0x2D, 0x68, 0x6B, 0xD4, 0x23, 0x51, 0x0C, 0xD0, 0x95, 0xBB, 0x40, 0xE9, 0x76
    ]
    private static let mbox6: [UInt8] = [
        0xAA, 0x69, 0x82, 0x9E, 0x5D, 0xDE, 0xB1, 0x3D, 0x30, 0xBB, 0x81, 0xA3, 0x46, 0x65, 0xA3, 0xE1
    ]
    private static let mbox4: [UInt8] = [
        0xC4, 0x5D, 0x05, 0x71, 0x99, 0xDD, 0xBB, 0xEE, 0x29, 0xA1, 0x6D, 0xC7, 0xAD, 0xBF, 0xA4, 0x3F
    ]
    static let all = [mbox5, mbox6, mbox4].map(OPSCipher.init)

    /// Eight bytes per S-box value: 2x, x, x, 3x, twice over.
    private static let table: [UInt8] = sbox.flatMap { value -> [UInt8] in
        let doubled = value << 1 ^ (value & 0x80 != 0 ? 0x1B : 0)
        let row = [doubled, value, value, doubled ^ value]
        return row + row
    }
    /// The same table read as 32-bit words starting at byte 0, 1, 2 or 3 of each row.
    private static let words: [[UInt32]] = (0..<4).map { shift in
        let data = Data(table)
        return (0..<256).map { data.little(UInt32.self, at: $0 * 8 + shift) }
    }

    private let constants: [UInt32]
    private let rounds: Int

    init(mbox: [UInt8]) {
        constants = mbox.map(UInt32.init) + Array(repeating: 0, count: 60)
        rounds = 8
    }

    /// Inputs shorter than one block use the S-box table itself as round constants.
    private init(shortInput: Void) {
        constants = Self.table.map(UInt32.init)
        rounds = Int(Self.table[0x3C]) - 2
    }

    func decrypt(_ data: Data) -> Data { transform(data, encrypting: false) }
    func encrypt(_ data: Data) -> Data { transform(data, encrypting: true) }

    private func transform(_ data: Data, encrypting: Bool) -> Data {
        let cipher = data.count > 15 ? self : OPSCipher(shortInput: ())
        var state: SIMD4<UInt32> = [0x9EE3B5D1, 0x9D04EA5E, 0xABD51D67, 0xAFCBAFD2]
        let input = [UInt8](data)
        var output = [UInt8](repeating: 0, count: input.count)
        for start in stride(from: 0, to: input.count, by: 16) {
            let key = cipher.next(state)
            for word in 0..<4 {
                var block: UInt32 = 0
                for byte in 0..<4 where start + word * 4 + byte < input.count {
                    block |= UInt32(input[start + word * 4 + byte]) << (byte * 8)
                }
                let result = key[word] ^ block
                state[word] = encrypting ? result : block
                for byte in 0..<4 where start + word * 4 + byte < input.count {
                    output[start + word * 4 + byte] = UInt8(truncatingIfNeeded: result >> (byte * 8))
                }
            }
        }
        return Data(output)
    }

    private func next(_ iv: SIMD4<UInt32>) -> SIMD4<UInt32> {
        let words = Self.words
        func pick(_ table: Int, _ value: UInt32, _ shift: UInt32) -> UInt32 { words[table][Int(value >> shift & 0xFF)] }
        func mix(_ s: SIMD4<UInt32>, _ at: Int) -> SIMD4<UInt32> {
            var r = SIMD4<UInt32>()
            for i in 0..<4 {
                r[i] = pick(0, s[i], 0) ^ pick(3, s[(i + 1) & 3], 8) ^ pick(2, s[(i + 2) & 3], 16) ^ pick(1, s[(i + 3) & 3], 24) ^ constants[at + i]
            }
            return r
        }
        var state = iv
        for i in 0..<4 { state[i] ^= constants[i] }
        state = mix(state, 4)
        var at = 8
        for _ in 0..<max(rounds, 0) { state = mix(state, at); at += 4 }
        var result = SIMD4<UInt32>()
        for i in 0..<4 {
            result[i] = pick(2, state[i], 0) & 0xFF ^ pick(1, state[(i + 1) & 3], 8) & 0xFF00
                ^ pick(0, state[(i + 2) & 3], 16) & 0xFF0000 ^ pick(3, state[(i + 3) & 3], 24) & 0xFF000000
        }
        return result ^ SIMD4(constants[at], constants[at + 3], constants[at + 2], constants[at + 1])
    }
}
