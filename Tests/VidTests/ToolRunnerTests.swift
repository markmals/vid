import Foundation
import Testing

@testable import CommandExecution

@Suite("Tool execution")
struct ToolRunnerTests {
    @Test("Captured and streamed tools report success and failure")
    func runnerOutcomes() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let capture = try makeExecutable(
            in: directory,
            name: "capture",
            script: "printf 'captured output'",
        )
        let emptyCapture = try makeExecutable(
            in: directory,
            name: "empty-capture",
            script: ":",
        )
        let captureFailure = try makeExecutable(
            in: directory,
            name: "capture-failure",
            script: "printf ' diagnostic message \\n' >&2; exit 7",
        )
        let captureFailureWithoutDiagnostic = try makeExecutable(
            in: directory,
            name: "capture-failure-empty",
            script: "exit 2",
        )
        let stream = try makeExecutable(
            in: directory,
            name: "stream",
            script: ":",
        )
        let streamFailure = try makeExecutable(
            in: directory,
            name: "stream-failure",
            script: "exit 3",
        )
        let runner = ToolRunner(executablePaths: [
            "capture": capture.path,
            "empty-capture": emptyCapture.path,
            "capture-failure": captureFailure.path,
            "capture-failure-empty": captureFailureWithoutDiagnostic.path,
            "stream": stream.path,
            "stream-failure": streamFailure.path,
        ])

        #expect(try await runner.captureOutput(of: "capture", arguments: []) == "captured output")
        #expect(try await runner.captureOutput(of: "empty-capture", arguments: []).isEmpty)

        do {
            _ = try await runner.captureOutput(of: "capture-failure", arguments: [])
            Issue.record("A failed captured process should throw")
        } catch let error as CommandExecutionError {
            #expect(error.errorDescription?.contains("diagnostic message") == true)
        }

        do {
            _ = try await runner.captureOutput(of: "capture-failure-empty", arguments: [])
            Issue.record("A failed process without stderr should throw")
        } catch let error as CommandExecutionError {
            #expect(error.errorDescription?.hasSuffix(".") == true)
        }

        try await runner.streamOutput(of: "stream", arguments: [])
        do {
            try await runner.streamOutput(
                of: "stream-failure",
                arguments: [
                    "plain", "two words", "single'quote", "double\"quote", "back\\slash",
                    "$value",
                ],
            )
            Issue.record("A failed streamed process should throw")
        } catch let error as CommandExecutionError {
            #expect(error.errorDescription?.contains("stream-failure") == true)
            #expect(
                error.commandLine
                    == #"stream-failure plain 'two words' 'single'\''quote' 'double"quote' 'back\slash' '$value'"#
            )
        }
    }

    @Test("A missing executable is reported by tool name")
    func missingExecutable() async throws {
        let runner = ToolRunner(executablePaths: ["ffprobe": "/nonexistent/ffprobe"])

        await #expect(throws: ExecutableNotFoundError.self) {
            _ = try await runner.captureOutput(of: "ffprobe", arguments: [])
        }
        await #expect(throws: ExecutableNotFoundError.self) {
            try await runner.streamOutput(of: "ffprobe", arguments: [])
        }
    }

    @Test("Default runner resolves tools through PATH")
    func pathResolution() async throws {
        let output = try await ToolRunner().captureOutput(
            of: "printf",
            arguments: ["path output"],
        )
        #expect(output == "path output")
    }
}
