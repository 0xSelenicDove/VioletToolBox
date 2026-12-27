import Foundation

/// The file lists inside OFP and OPS firmware, flattened. Attribute names vary in case between versions.
struct FirmwareXML {
    struct Element {
        let name: String
        let parent: String
        /// The child of the root this element is in, or is.
        let section: String
        private let attributes: [String: String]

        init(_ node: XMLElement, section: String) {
            name = node.name ?? ""
            parent = (node.parent as? XMLElement)?.name ?? ""
            self.section = section
            attributes = Dictionary((node.attributes ?? []).map { ($0.name?.lowercased() ?? "", $0.stringValue ?? "") }, uniquingKeysWith: { first, _ in first })
        }

        subscript(_ key: String) -> String? { attributes[key.lowercased()] }
        func number(_ key: String) -> Int64? { self[key].flatMap { Int64($0) } }
    }

    let elements: [Element]

    init(_ data: Data) throws {
        guard let root = try XMLDocument(data: data, options: .nodeLoadExternalEntitiesNever).rootElement() else {
            throw ToolboxError("固件文件表为空")
        }
        func flatten(_ node: XMLElement, _ section: String) -> [Element] {
            [Element(node, section: section)] + (node.children ?? []).compactMap { $0 as? XMLElement }.flatMap { flatten($0, section) }
        }
        elements = (root.children ?? []).compactMap { $0 as? XMLElement }.flatMap { flatten($0, $0.name ?? "") }
    }
}
