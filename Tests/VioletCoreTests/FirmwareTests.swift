import CryptoKit
import XCTest
@testable import VioletCore

final class FirmwareTests: XCTestCase {
    private let ignore: ProgressHandler = { _ in }

    /// Set FIXTURES to a folder to keep the generated firmware, for comparing with the C# version.
    private func folder(_ name: String) throws -> URL {
        guard let root = ProcessInfo.processInfo.environment["FIXTURES"] else { return try temporaryFolder() }
        let url = URL(filePath: root).appending(path: name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func noise(_ count: Int, seed: UInt64) -> Data {
        var state = seed
        return Data((0..<count).map { _ in state = state &* 6364136223846793005 &+ 1442695040888963407; return UInt8(state >> 56) })
    }

    func testUnpacksQualcommOFP() async throws {
        let page = 0x200, image = Self.noise(0x50000, seed: 1), loader = Self.noise(1000, seed: 2)
        let key = OFPExtractor.Cipher(["3C2D518D9BF2E4279DC758CD535147C3", "87C74A29709AC1BF2382276C4E8DF232", "598D92E967265E9BCABE2469FE4A915E"])
        var file = Data(count: page)
        file += try key.encrypt(image.prefix(0x40000)) + image.dropFirst(0x40000)
        let loaderPage = file.count / page
        file += try key.encrypt(loader) + Data(count: 24)
        let xml = Data("""
            <?xml version="1.0"?><ProFile><Sahara><File Path="prog.elf" FileOffsetInSrc="\(loaderPage)" SizeInByteInSrc="1000"/></Sahara>
            <Program0><Image filename="super.img" FileOffsetInSrc="1" SizeInByteInSrc="\(image.count)" SizeInSectorInSrc="\(image.count / page)"/></Program0></ProFile>
            """.utf8)
        let xmlPage = file.count / page
        file += try key.encrypt(xml)
        file += Data(count: page - file.count % page)
        var footer = Data(count: page)
        footer.put(UInt32(0x7CEF), at: 0x10); footer.put(UInt32(xmlPage), at: 0x14); footer.put(UInt32(xml.count), at: 0x18)
        file += footer
        let folder = try folder("qc"), source = folder.appending(path: "a.ofp"), out = folder.appending(path: "swift")
        try file.write(to: source)

        try await OFPExtractor(runner: FakeRunner()).extract(source, to: out, progress: ignore)

        XCTAssertEqual(try Data(contentsOf: out.appending(path: "super.img")), image)
        XCTAssertEqual(try Data(contentsOf: out.appending(path: "prog.elf")), loader)
    }

    func testUnpacksMediaTekOFP() async throws {
        func shuffle(_ data: Data) -> Data {
            let key = Array("geyixue".utf8)
            return Data(data.enumerated().map { let v = $0.element ^ key[$0.offset % key.count]; return v << 4 | v >> 4 })
        }
        let key = OFPExtractor.Cipher(["ab3f76d7989207f2", "2bf515b3a9737835"])
        let image = Data("MMM".utf8) + Self.noise(5000, seed: 3)
        var file = try key.encrypt(image.prefix(1024)) + image.dropFirst(1024)
        var entry = Data(count: 0x60)
        entry.put(UInt64(0), at: 32); entry.put(UInt64(image.count), at: 40); entry.put(UInt64(1024), at: 48)
        entry.replaceSubrange(56..<67, with: Data("preload.bin".utf8))
        var header = Data(count: 0x6C)
        header.put(UInt16(1), at: 72)
        file += shuffle(entry) + shuffle(header)
        let folder = try folder("mtk"), source = folder.appending(path: "a.ofp"), out = folder.appending(path: "swift")
        try file.write(to: source)

        try await OFPExtractor(runner: FakeRunner()).extract(source, to: out, progress: ignore)

        XCTAssertEqual(try Data(contentsOf: out.appending(path: "preload.bin")), image)
    }

    func testUnpacksOPS() throws {
        for (index, cipher) in OPSCipher.all.enumerated() {
            let sector = 0x200, image = Self.noise(3000, seed: 4), loader = Self.noise(777, seed: 5), tiny = Data("short".utf8)
            var file = Data()
            func add(_ data: Data) -> Int {
                defer { file += data + Data(count: sector - data.count % sector) }
                return file.count / sector
            }
            let a = add(cipher.encrypt(loader)), b = add(image), c = add(cipher.encrypt(tiny))
            let xml = Data("""
                <?xml version="1.0"?><Setting><SAHARA><File Path="prog.elf" FileOffsetInSrc="\(a)" SizeInByteInSrc="777"/>
                <File Path="tiny.bin" FileOffsetInSrc="\(c)" SizeInByteInSrc="5"/></SAHARA>
                <Program0><Image filename="boot.img" FileOffsetInSrc="\(b)" SizeInByteInSrc="3000"/></Program0></Setting>
                """.utf8)
            file += cipher.encrypt(xml + Data(count: sector - xml.count % sector))
            var footer = Data(count: sector)
            footer.put(UInt32(xml.count), at: 0x18)
            file += footer
            let folder = try folder("ops\(index)"), source = folder.appending(path: "a.ops"), out = folder.appending(path: "swift")
            try file.write(to: source)

            try OPSExtractor.extract(source, to: out, progress: ignore)

            XCTAssertEqual(try Data(contentsOf: out.appending(path: "prog.elf")), loader)
            XCTAssertEqual(try Data(contentsOf: out.appending(path: "tiny.bin")), tiny)
            XCTAssertEqual(try Data(contentsOf: out.appending(path: "boot.img")), image)
        }
    }

    func testRejectsDamagedFirmware() async throws {
        let folder = try temporaryFolder(), source = folder.appending(path: "bad")
        for size in [0, 10, 600, 5000] {
            try Self.noise(size, seed: 6).write(to: source)
            await assertThrows { try await OFPExtractor(runner: FakeRunner()).extract(source, to: folder, progress: self.ignore) }
            XCTAssertThrowsError(try OPSExtractor.extract(source, to: folder, progress: ignore))
            XCTAssertThrowsError(try PayloadFile(source))
        }
        XCTAssertThrowsError(try OutputFolder(folder).create("../escape"))
        XCTAssertThrowsError(try OutputFolder(folder).create("a\\..\\..\\escape"))
    }

    // MARK: Payload

    private func field(_ id: UInt64, _ value: UInt64) -> Data { varint(id << 3) + varint(value) }
    private func field(_ id: UInt64, _ value: Data) -> Data { varint(id << 3 | 2) + varint(UInt64(value.count)) + value }
    private func varint(_ value: UInt64) -> Data {
        var value = value, data = Data()
        while value > 0x7F { data.append(UInt8(value & 0x7F) | 0x80); value >>= 7 }
        return data + [UInt8(value)]
    }

    private func compress(_ tool: String, _ arguments: [String], _ data: Data) throws -> Data {
        let file = try temporaryFolder().appending(path: "x"), process = Process(), pipe = Pipe()
        try data.write(to: file)
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments + [file.path]
        process.standardOutput = pipe
        try process.run()
        return try pipe.fileHandleForReading.readToEnd() ?? Data()
    }

    private func payload(type: UInt64? = nil, corrupt: Bool = false) throws -> (file: Data, image: Data) {
        let block = 4096, image = Data(repeating: 7, count: block) + Self.noise(block * 2, seed: 8) + Data(count: block) + Data(repeating: 9, count: block)
        let xz = try? compress("/opt/homebrew/bin/xz", ["-c"], image.subdata(in: block..<block * 3))
        let bz = try compress("/usr/bin/bzip2", ["-c"], image.prefix(block))
        let chunks: [(UInt64, Data, UInt64, UInt64)] = [
            (type ?? 1, bz, 0, 1), xz.map { (8, $0, 1, 2) } ?? (0, image.subdata(in: block..<block * 3), 1, 2),
            (6, Data(), 3, 1), (0, image.suffix(block), 4, 1)
        ]
        var blob = Data(), operations = Data()
        for (type, data, start, count) in chunks {
            var operation = field(1, type) + field(2, UInt64(blob.count)) + field(3, UInt64(data.count))
            operation += field(6, field(1, start) + field(2, count))
            if !data.isEmpty { operation += field(8, Data(SHA256.hash(data: data))) }
            operations += field(8, operation)
            blob += data
        }
        if corrupt { blob[blob.count - 1] ^= 1 }
        let manifest = field(3, UInt64(block)) + field(13, field(1, Data("boot".utf8)) + operations + field(7, field(1, UInt64(image.count))))
        var file = Data("CrAU".utf8)
        file.append(big: UInt64(2)); file.append(big: UInt64(manifest.count)); file.append(big: UInt32(3))
        return (file + manifest + Data([1, 2, 3]) + blob, image)
    }

    func testUnpacksPayloadAndOTAZip() throws {
        let (data, image) = try payload(), folder = try folder("payload")
        let bin = folder.appending(path: "payload.bin"), zip = folder.appending(path: "ota.zip")
        try data.write(to: bin)
        _ = try compress("/usr/bin/zip", ["-q", "-0", "-j", zip.path], Data())
        let pack = Process()
        pack.executableURL = URL(filePath: "/usr/bin/zip")
        pack.arguments = ["-q", "-0", "-j", zip.path, bin.path]
        try pack.run(); pack.waitUntilExit()

        for source in [bin, zip] {
            let file = try PayloadFile(source), out = folder.appending(path: "swift-" + source.lastPathComponent)
            XCTAssertEqual(file.images, [.init(name: "boot", size: Int64(image.count))])
            try file.extract(["boot"], to: out, progress: ignore)
            XCTAssertEqual(try Data(contentsOf: out.appending(path: "boot.img")), image)
        }
    }

    func testPayloadRejectsCorruptDataAndIncrementalUpdates() throws {
        let folder = try temporaryFolder(), source = folder.appending(path: "payload.bin")
        for data in [try payload(corrupt: true).file, try payload(type: 4).file] {
            try data.write(to: source)
            XCTAssertThrowsError(try PayloadFile(source).extract(["boot"], to: folder, progress: ignore))
        }
    }
}
