import Foundation

public struct Partition: Identifiable, Hashable, Sendable {
    public let name: String
    public let size: Int64?
    public var id: String { name }
    public init(name: String, size: Int64?) { self.name = name; self.size = size }

    /// Modem calibration and identity data. A phone cannot regenerate it, so the app never writes or erases it.
    private static let irreplaceable: Set<String> = [
        "persist", "modemst1", "modemst2", "fsg", "fsc", "oplusdycnvbk", "oplusstanvbk"
    ]

    public var isProtected: Bool {
        let lower = name.lowercased()
        let base = lower.hasSuffix("_a") || lower.hasSuffix("_b") ? String(lower.dropLast(2)) : lower
        return Self.irreplaceable.contains(base)
    }

    /// Names end up in commands run on the phone, so only the characters real partitions use are accepted.
    static func validated(_ name: String) throws -> String {
        guard name.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.\-]*/) != nil else { throw ToolboxError("无效的分区名：\(name)") }
        return name
    }

    static func writable(_ name: String) throws -> String {
        let name = try validated(name)
        guard !Partition(name: name, size: nil).isProtected else {
            throw ToolboxError("\(name) 保存基带与设备标识数据，丢失后无法恢复，禁止写入或擦除")
        }
        return name
    }

    static func parseGetvar(_ text: String) -> [Partition] {
        text.matches(of: /partition-size:([^:\s]+):\s*(?:0x)?([0-9A-Fa-f]+)/).map {
            Partition(name: String($0.1), size: Int64($0.2, radix: 16))
        }.sorted { $0.name < $1.name }
    }

    static func parseADB(_ text: String) -> [Partition] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count == 2, let size = Int64(parts[1]) else { return nil }
            return Partition(name: String(parts[0]), size: size)
        }.sorted { $0.name < $1.name }
    }
}
