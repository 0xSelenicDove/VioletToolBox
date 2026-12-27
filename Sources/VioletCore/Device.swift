import Foundation

public struct Device: Identifiable, Hashable, Sendable {
    public enum Mode: String, Sendable {
        case system = "系统", recovery = "Recovery", sideload = "Sideload"
        case fastboot = "Fastboot", unauthorized = "未授权", offline = "离线"
    }
    public let id: String
    public let mode: Mode
    public init(id: String, mode: Mode) { self.id = id; self.mode = mode }

    static func parseADB(_ text: String) -> [Device] {
        text.split(separator: "\n").compactMap { line in
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count >= 2 else { return nil }
            let mode: Mode
            switch parts[1] {
            case "device": mode = .system
            case "recovery": mode = .recovery
            case "sideload": mode = .sideload
            case "unauthorized": mode = .unauthorized
            case "offline": mode = .offline
            default: return nil
            }
            return Device(id: String(parts[0]), mode: mode)
        }
    }

    static func parseFastboot(_ text: String) -> [Device] {
        text.split(separator: "\n").compactMap { line in
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count >= 2, parts[1].hasPrefix("fastboot") else { return nil }
            return Device(id: String(parts[0]), mode: .fastboot)
        }
    }
}

public struct DeviceDetail: Identifiable, Hashable, Sendable {
    public let name: String, value: String
    public var id: String { name }
}

public enum RebootTarget: String, CaseIterable, Identifiable, Sendable {
    case system = "系统", recovery = "Recovery", fastboot = "Fastboot", fastbootd = "FastbootD", edl = "9008（EDL）"
    public var id: String { rawValue }
}

public struct AndroidApp: Identifiable, Hashable, Sendable {
    public let id: String
    public let isEnabled: Bool
}

public struct RemoteFile: Identifiable, Hashable, Sendable {
    public let name: String
    public let isFolder: Bool
    public var id: String { name }
}
