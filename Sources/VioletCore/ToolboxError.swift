import Foundation

/// An error whose message is shown to the user as is.
public struct ToolboxError: LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}
