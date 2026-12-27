import Foundation

public typealias LineHandler = @Sendable (String) -> Void

public struct CommandResult: Sendable, Equatable {
    public let exitCode: Int32
    public let output: String
    public init(exitCode: Int32, output: String) { self.exitCode = exitCode; self.output = output }
}

/// Runs programs directly, never through a shell, so file names cannot be read as commands.
public protocol CommandRunning: Sendable {
    /// Standard output goes to `file` when given; everything else is collected and reported line by line.
    func run(_ tool: Tool, _ arguments: [String], savingTo file: URL?, onLine: LineHandler?) async throws -> CommandResult
}

public extension CommandRunning {
    /// Runs a command and throws with its last output if it fails.
    @discardableResult
    func check(_ tool: Tool, _ arguments: [String], savingTo file: URL? = nil, onLine: LineHandler? = nil) async throws -> String {
        let result = try await run(tool, arguments, savingTo: file, onLine: onLine)
        guard result.exitCode == 0 else {
            let detail = result.output.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n").suffix(3)
            throw ToolboxError("\(tool.rawValue) 执行失败（\(result.exitCode)）\n" + detail.joined(separator: "\n"))
        }
        return result.output
    }
}

public struct ProcessRunner: CommandRunning {
    private let locator: ToolLocator
    public init(locator: ToolLocator = ToolLocator()) { self.locator = locator }

    public func run(_ tool: Tool, _ arguments: [String], savingTo file: URL?, onLine: LineHandler?) async throws -> CommandResult {
        let process = Process()
        process.executableURL = try locator.require(tool)
        process.arguments = arguments
        process.environment = locator.childEnvironment
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardError = pipe
        if let file {
            guard FileManager.default.createFile(atPath: file.path, contents: nil) else {
                throw ToolboxError("无法创建文件：\(file.path)")
            }
            process.standardOutput = try FileHandle(forWritingTo: file)
        } else {
            process.standardOutput = pipe
        }

        let (exits, exit) = AsyncStream<Int32>.makeStream()
        process.terminationHandler = {
            exit.yield($0.terminationStatus)
            exit.finish()
        }
        try Task.checkCancellation()
        try process.run()
        return try await withTaskCancellationHandler {
            let output = await Self.collect(pipe.fileHandleForReading, onLine: onLine)
            // A cancelled task leaves the loop early, which the check below turns into an error.
            var status: Int32 = -1
            for await code in exits { status = code }
            try Task.checkCancellation()
            return CommandResult(exitCode: status, output: output)
        } onCancel: {
            process.terminate()
        }
    }

    private static func collect(_ handle: FileHandle, onLine: LineHandler?) async -> String {
        await withCheckedContinuation { done in
            DispatchQueue.global().async {
                var all = Data(), pending = Data()
                func emit() {
                    if !pending.isEmpty { onLine?(String(decoding: pending, as: UTF8.self)) }
                    pending.removeAll(keepingCapacity: true)
                }
                while case let chunk = handle.availableData, !chunk.isEmpty {
                    all.append(chunk)
                    // Progress displays rewrite a line with a carriage return instead of a line feed.
                    for byte in chunk {
                        if byte == 10 || byte == 13 { emit() } else { pending.append(byte) }
                    }
                }
                emit()
                done.resume(returning: String(decoding: all, as: UTF8.self))
            }
        }
    }
}
