import Foundation

/// A non-zero termination reported by an external command.
public struct CommandExecutionError: Error, LocalizedError, Sendable {
    /// The executable name supplied to the command runner.
    public let tool: String
    /// The arguments the command was launched with.
    public let arguments: [String]
    /// The subprocess termination status description.
    public let status: String
    /// Captured diagnostic output, when the execution mode collects it.
    public let diagnostic: String?

    /// Creates an external-command failure.
    public init(tool: String, arguments: [String], status: String, diagnostic: String?) {
        self.tool = tool
        self.arguments = arguments
        self.status = status
        self.diagnostic = diagnostic
    }

    /// The failed invocation rendered as a shell-quoted command line.
    ///
    /// - Complexity: O(n), where n is the combined length of the tool and arguments.
    public var commandLine: String {
        ([tool] + arguments).map(Self.shellQuoted).joined(separator: " ")
    }

    /// A concise description suitable for command-line display.
    ///
    /// - Complexity: O(n), where n is the combined length of the stored strings.
    public var errorDescription: String? {
        if let diagnostic, !diagnostic.isEmpty {
            "\(tool) \(status): \(diagnostic)"
        } else {
            "\(tool) \(status)."
        }
    }

    private static func shellQuoted(_ argument: String) -> String {
        guard argument.contains(where: { $0.isWhitespace || "'\"\\$".contains($0) }) else {
            return argument
        }

        return "'\(argument.replacingOccurrences(of: "'", with: "'\\''"))'"
    }
}
