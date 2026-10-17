import ArgumentParser
import Foundation
import Testing

@testable import CommandExecution
@testable import MediaProcessing
@testable import vid

@Suite("Command failures")
struct CommandFailureTests {
    @Test("Failures map to stable codes, exit statuses, and recovery details")
    func classification() {
        let conflict = CommandFailure(
            describing: MediaProcessingError.outputExists(path: "/media/movie.mp4"),
            arguments: []
        )
        #expect(conflict.code == .conflict)
        #expect(conflict.code.exitStatus == 73)
        #expect(conflict.details == ["path": "/media/movie.mp4"])
        #expect(conflict.suggestion?.contains("--overwrite") == true)

        let unreadableInput = CommandFailure(
            describing: CommandExecutionError(
                tool: "ffprobe",
                arguments: ["/media/junk.mkv"],
                status: "exited(1)",
                diagnostic: "Invalid data found when processing input"
            ),
            arguments: []
        )
        #expect(unreadableInput.code == .unsupportedMedia)
        #expect(unreadableInput.details["diagnostic"] == "Invalid data found when processing input")

        let encodeFailure = CommandFailure(
            describing: CommandExecutionError(
                tool: "ffmpeg",
                arguments: ["-i", "/media/a movie.mkv"],
                status: "exited(1)",
                diagnostic: nil
            ),
            arguments: []
        )
        #expect(encodeFailure.code == .toolFailed)
        #expect(encodeFailure.details["command"] == "ffmpeg -i '/media/a movie.mkv'")
        #expect(encodeFailure.details["diagnostic"] == nil)

        let missingTool = CommandFailure(
            describing: ExecutableNotFoundError(tool: "ffmpeg"),
            arguments: []
        )
        #expect(missingTool.code == .toolNotFound)
        #expect(missingTool.details == ["tool": "ffmpeg"])
    }

    @Test("Parse failures name the command and its usage")
    func parseFailure() {
        let arguments = ["subtitles", "add", "movie.mkv"]
        do {
            _ = try Vid.parseAsRoot(arguments)
            Issue.record("A missing subtitle argument should fail parsing")
        } catch {
            let failure = CommandFailure(describing: error, arguments: arguments)
            #expect(failure.code == .invalidArgument)
            #expect(failure.details["command"] == "vid subtitles add")
            #expect(
                failure.details["usage"]?.hasPrefix("vid subtitles add <video> <subtitle>") == true)
        }
    }

    @Test("Every error code has its own nonzero exit status")
    func distinctExitStatuses() {
        let statuses = ErrorCode.allCases.map(\.exitStatus)
        #expect(Set(statuses).count == statuses.count)
        #expect(!statuses.contains(0))
    }

    @Test("An interrupted batch reports completed, failed, and remaining inputs")
    func batchInterruption() async throws {
        struct Completed: Encodable, Sendable {
            let input: String
        }
        let inputs = ["/media/a.mkv", "/media/b.mkv", "/media/c.mkv"].map {
            URL(fileURLWithPath: $0)
        }

        let interruption = await #expect(throws: BatchInterruption.self) {
            _ = try await InputBatch(reportsProgress: false).run(over: inputs) { input, _ in
                guard input.lastPathComponent != "b.mkv" else {
                    throw MediaProcessingError.outputExists(path: "/media/b.mp4")
                }
                return Completed(input: input.path)
            }
        }

        let document = ErrorDocument(describing: try #require(interruption), arguments: [])
        let json = try #require(
            JSONSerialization.jsonObject(with: JSONOutput.encoded(document, pretty: false))
                as? [String: Any]
        )
        let error = try #require(json["error"] as? [String: Any])
        let items = try #require(json["items"] as? [[String: Any]])
        #expect(error["code"] as? String == "CONFLICT")
        #expect(error["retryable"] as? Bool == false)
        #expect(items.map { $0["input"] as? String } == ["/media/a.mkv"])
        #expect(json["failedInput"] as? String == "/media/b.mkv")
        #expect(json["remainingInputs"] as? [String] == ["/media/c.mkv"])
    }
}
