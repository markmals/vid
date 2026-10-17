import Foundation
import Subprocess

#if canImport(System)
    import System
#else
    import SystemPackage
#endif

/// Captures the standard output of external commands.
public protocol CommandOutputCapturing: Sendable {
    /// Runs a command to completion and returns its standard output.
    func captureOutput(of tool: String, arguments: [String]) async throws -> String
}

/// Streams external command output as diagnostics.
public protocol CommandOutputStreaming: Sendable {
    /// Runs a command with its standard output and standard error forwarded to
    /// this process's standard error.
    func streamOutput(of tool: String, arguments: [String]) async throws
}

/// Streams an external command's standard output one line at a time.
public protocol CommandLineStreaming: Sendable {
    /// Runs a command and forwards each standard-output line to `onStandardOutputLine`.
    func streamLines(
        of tool: String,
        arguments: [String],
        onStandardOutputLine: @escaping @Sendable (_ line: String) async -> Void
    ) async throws
}

/// The command capabilities required by clients that capture and stream output.
public protocol CommandRunning:
    CommandLineStreaming,
    CommandOutputCapturing,
    CommandOutputStreaming
{}

/// Runs external command-line tools as subprocesses, either capturing their
/// output or streaming it as diagnostics.
///
/// The runner never writes to this process's standard output, which remains
/// available for a caller's own results.
public struct ToolRunner: CommandRunning {
    /// Full executable paths used in place of `PATH` lookup, keyed by tool name.
    private let executablePaths: [String: String]

    /// Creates a runner, optionally overriding where named tools are found.
    ///
    /// - Parameter executablePaths: Full executable paths keyed by the names
    ///   passed to this runner's execution methods.
    public init(executablePaths: [String: String] = [:]) {
        self.executablePaths = executablePaths
    }

    /// Runs a tool to completion and returns its standard output.
    ///
    /// Spawns `tool` as a subprocess with the given arguments, buffering both
    /// standard output (up to 4 MiB) and standard error (up to 1 MiB) in memory.
    /// - Parameters:
    ///   - tool: The name of the executable to locate on `PATH` and run.
    ///   - arguments: The command-line arguments passed to the tool.
    /// - Returns: The captured standard output, or the empty string if the tool
    ///   produced none.
    /// - Throws: ``ExecutableNotFoundError`` if the tool cannot be launched, or
    ///   ``CommandExecutionError`` if the tool exits unsuccessfully.
    public func captureOutput(of tool: String, arguments: [String]) async throws -> String {
        let execution = try await launching(tool) {
            try await Subprocess.run(
                executable(for: tool),
                arguments: Arguments(arguments),
                output: .string(limit: 4 * 1_024 * 1_024),
                error: .string(limit: 1_024 * 1_024),
            )
        }

        guard execution.terminationStatus.isSuccess else {
            throw CommandExecutionError(
                tool: tool,
                arguments: arguments,
                status: execution.terminationStatus.description,
                diagnostic: execution.standardError?.trimmingCharacters(in: .whitespacesAndNewlines),
            )
        }

        // String capture always supplies a value, including an empty string.
        return execution.standardOutput!
    }

    /// Runs a tool to completion, forwarding all of its output to standard error.
    ///
    /// The subprocess's standard output and standard error are both written
    /// to this process's standard error, so the tool's messages stay visible
    /// without mixing into standard output.
    /// - Parameters:
    ///   - tool: The name of the executable to locate on `PATH` and run.
    ///   - arguments: The command-line arguments passed to the tool.
    /// - Throws: ``ExecutableNotFoundError`` if the tool cannot be launched, or
    ///   ``CommandExecutionError`` if the tool exits unsuccessfully.
    public func streamOutput(of tool: String, arguments: [String]) async throws {
        let execution = try await launching(tool) {
            try await Subprocess.run(
                executable(for: tool),
                arguments: Arguments(arguments),
                output: .currentStandardError,
                error: .currentStandardError,
            )
        }

        guard execution.terminationStatus.isSuccess else {
            throw CommandExecutionError(
                tool: tool,
                arguments: arguments,
                status: execution.terminationStatus.description,
                diagnostic: nil,
            )
        }
    }

    /// Runs a tool and forwards its standard output one line at a time.
    ///
    /// The subprocess's standard error is written to this process's standard error.
    /// - Parameters:
    ///   - tool: The name of the executable to locate on `PATH` and run.
    ///   - arguments: The command-line arguments passed to the tool.
    ///   - onStandardOutputLine: An asynchronous observer for each output line.
    /// - Throws: ``ExecutableNotFoundError`` if the tool cannot be launched, or
    ///   ``CommandExecutionError`` if the tool exits unsuccessfully.
    public func streamLines(
        of tool: String,
        arguments: [String],
        onStandardOutputLine: @escaping @Sendable (_ line: String) async -> Void
    ) async throws {
        let execution = try await launching(tool) {
            try await Subprocess.run(
                executable(for: tool),
                arguments: Arguments(arguments),
                input: .none,
                output: .sequence,
                error: .currentStandardError
            ) { execution in
                for try await line in execution.standardOutput.strings() {
                    await onStandardOutputLine(line)
                }
            }
        }

        guard execution.terminationStatus.isSuccess else {
            throw CommandExecutionError(
                tool: tool,
                arguments: arguments,
                status: execution.terminationStatus.description,
                diagnostic: nil
            )
        }
    }

    private func launching<Execution>(
        _ tool: String,
        _ launch: () async throws -> Execution
    ) async throws -> Execution {
        do {
            return try await launch()
        } catch let error as SubprocessError where error.code == .executableNotFound {
            throw ExecutableNotFoundError(tool: tool)
        }
    }

    private func executable(for tool: String) -> Executable {
        guard let path = executablePaths[tool] else {
            return .name(tool)
        }
        return .path(FilePath(path))
    }
}
