import Foundation
@testable import VioletCore

/// Answers commands from a script and records them, so no test touches a real phone.
final class FakeRunner: CommandRunning, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [[String]] = []
    private let answer: @Sendable ([String]) -> CommandResult
    private let file: Data

    init(file: Data = Data(), answer: @escaping @Sendable ([String]) -> CommandResult = { _ in CommandResult(exitCode: 0, output: "") }) {
        self.answer = answer
        self.file = file
    }

    var calls: [[String]] { lock.withLock { recorded } }

    func run(_ tool: Tool, _ arguments: [String], savingTo url: URL?, onLine: LineHandler?) async throws -> CommandResult {
        let call = [tool.rawValue] + arguments
        lock.withLock { recorded.append(call) }
        if let url { try file.write(to: url) }
        return answer(call)
    }
}

func text(_ output: String) -> CommandResult { CommandResult(exitCode: 0, output: output) }

func temporaryFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "violet-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

extension Data {
    mutating func append<T: FixedWidthInteger>(little value: T) { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
    mutating func append<T: FixedWidthInteger>(big value: T) { Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) } }
    mutating func put<T: FixedWidthInteger>(_ value: T, at offset: Int) {
        for i in 0..<MemoryLayout<T>.size { self[offset + i] = UInt8(truncatingIfNeeded: value >> (i * 8)) }
    }
}
