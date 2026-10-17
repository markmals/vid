import Foundation

/// A command that could not be launched because its executable is missing.
public struct ExecutableNotFoundError: Error, LocalizedError, Sendable {
    /// The executable name supplied to the command runner.
    public let tool: String

    /// Creates a missing-executable failure.
    public init(tool: String) {
        self.tool = tool
    }

    /// A concise description suitable for command-line display.
    public var errorDescription: String? {
        "'\(tool)' is not installed, is not on PATH, or cannot be executed."
    }
}
