import ArgumentParser
import Foundation
import Testing

@testable import MediaDiscovery
@testable import MediaRepair
@testable import vid

@Suite("Commands", .serialized)
struct CommandTests {
    @Test("Every media command parses options and completes its workflow")
    func successfulCommands() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tools = try installFakeMediaTools(in: directory)
        let outputDirectory = directory.appendingPathComponent("outputs")
        try FileManager.default.createDirectory(
            at: outputDirectory, withIntermediateDirectories: true)

        try await withPrependedPath(tools) {
            let keptSource = try writeTestFile(directory.appendingPathComponent("kept.mkv"))
            var convert = try ConvertCommand.parse([keptSource.path])
            try await convert.run()
            #expect(FileManager.default.fileExists(atPath: keptSource.path))
            #expect(
                FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent("kept.mp4").path
                ))

            let replacedSource = try writeTestFile(directory.appendingPathComponent("replaced.mkv"))
            var replacingConvert = try ConvertCommand.parse([replacedSource.path, "--replace"])
            try await replacingConvert.run()
            #expect(!FileManager.default.fileExists(atPath: replacedSource.path))
            #expect(
                FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent("replaced.mp4").path
                ))

            let remuxInput = try writeTestFile(directory.appendingPathComponent("remux.mkv"))
            var remux = try RemuxCommand.parse([
                remuxInput.path,
                "--subtitles", "none",
                "--audio-codec", "aac",
                "--audio-bitrate", "192k",
                "--remove-source",
            ])
            try await remux.run()
            #expect(!FileManager.default.fileExists(atPath: remuxInput.path))
            #expect(
                FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent("remux.mp4").path
                ))

            let appleInput = try writeTestFile(directory.appendingPathComponent("apple.mkv"))
            var appleRemux = try RemuxCommand.parse([
                appleInput.path,
                "--apple-compatible",
                "--subtitles", "extract",
                "--audio-codec", "copy",
                "--output-directory", outputDirectory.path,
            ])
            try await appleRemux.run()
            #expect(
                FileManager.default.fileExists(
                    atPath: outputDirectory.appendingPathComponent("apple.mp4").path
                ))
            #expect(
                FileManager.default.fileExists(
                    atPath: outputDirectory.appendingPathComponent("apple_sub3.sup").path
                ))

            let encodeInput = try writeTestFile(directory.appendingPathComponent("encode.mkv"))
            var encode = try EncodeCommand.parse([
                encodeInput.path,
                "--subtitles", "text",
                "--audio-codec", "eac3",
                "--audio-bitrate", "640k",
                "--crf", "30",
                "--preset", "slow",
                "--exclude-audio-language", "FRA",
                "--normalize-dispositions",
            ])
            try await encode.run()
            #expect(
                FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent("encode.mp4").path
                ))

            let skippedInput = try writeTestFile(directory.appendingPathComponent("skipped.mkv"))
            var skipped = try EncodeCommand.parse([skippedInput.path, "--skip-hevc"])
            try await skipped.run()
            #expect(
                !FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent("skipped.mp4").path
                ))

            let repairInput = try writeTestFile(directory.appendingPathComponent("repair.mkv"))
            var repair = try RepairCommand.parse([repairInput.path])
            try await repair.run()
            #expect(
                FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent("repair.mp4").path
                ))

            let subtitleVideo = try writeTestFile(directory.appendingPathComponent("single.mkv"))
            let subtitle = try writeTestFile(directory.appendingPathComponent("single.srt"))
            var add = try AddSubtitleCommand.parse([
                subtitleVideo.path,
                subtitle.path,
                "--language", "fra",
                "--title", "French",
                "--remove-subtitle",
            ])
            try await add.run()
            #expect(!FileManager.default.fileExists(atPath: subtitle.path))
            #expect(
                FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent("single.mp4").path
                ))

            let matchingVideo = try writeTestFile(directory.appendingPathComponent("matching.mkv"))
            let matchingSubtitle = try writeTestFile(
                directory.appendingPathComponent("matching.vtt"))
            var matching = try AddMatchingSubtitlesCommand.parse([
                matchingVideo.path,
                "--subtitle-extension", ".vtt",
                "--language", "spa",
                "--title", "Spanish",
                "--remove-subtitle",
            ])
            try await matching.run()
            #expect(!FileManager.default.fileExists(atPath: matchingSubtitle.path))
            #expect(
                FileManager.default.fileExists(
                    atPath: directory.appendingPathComponent("matching.mp4").path
                ))
        }
    }

    @Test("A dry run of every mutating command changes no file")
    func dryRunsChangeNothing() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tools = try installFakeMediaTools(in: directory)
        let movie = try writeTestFile(directory.appendingPathComponent("movie.mkv"))
        let subtitle = try writeTestFile(directory.appendingPathComponent("movie.srt"))
        try writeTestFile(directory.appendingPathComponent("movie.mp4"), contents: "existing")
        let before = try fileContents(in: directory)

        let invocations = [
            ["convert", movie.path, "--replace", "--overwrite"],
            ["remux", movie.path, "--remove-source", "--overwrite"],
            ["remux", movie.path, "--apple-compatible", "--replace", "--overwrite"],
            ["encode", movie.path, "--remove-source", "--overwrite"],
            ["repair", movie.path, "--replace", "--overwrite"],
            ["subtitles", "add", movie.path, subtitle.path, "--remove-subtitle", "--overwrite"],
            ["subtitles", "add-matching", movie.path, "--remove-subtitle", "--overwrite"],
        ]
        try await withPrependedPath(tools) {
            for arguments in invocations {
                guard
                    var command = try Vid.parseAsRoot(arguments + ["--dry-run"])
                        as? AsyncParsableCommand
                else {
                    Issue.record("\(arguments) did not parse as an async command")
                    continue
                }
                try await command.run()
                #expect(try fileContents(in: directory) == before, "\(arguments)")
            }
        }
    }

    @Test("A dry run reports the same planned deletions a real run performs")
    func dryRunReport() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tools = try installFakeMediaTools(in: directory)
        let movie = try writeTestFile(directory.appendingPathComponent("movie.mkv"))
        let plan = RepairPlan()

        try await withPrependedPath(tools) {
            let planned = try await MediaCommandRunner(
                MediaOutputOptions.parse(["--remove-source", "--dry-run"])
            ).run([movie], plan: plan)
            let completed = try await MediaCommandRunner(
                MediaOutputOptions.parse(["--remove-source"])
            ).run([movie], plan: plan)

            #expect(planned.dryRun)
            #expect(planned.items.map(\.status) == [.planned])
            #expect(completed.items.map(\.status) == [.completed])
            #expect(planned.items.map(\.removedFiles) == [[movie.standardizedFileURL.path]])
            #expect(planned.items.map(\.removedFiles) == completed.items.map(\.removedFiles))
            #expect(planned.items.map(\.createdFiles) == completed.items.map(\.createdFiles))
            #expect(!FileManager.default.fileExists(atPath: movie.path))
        }
    }

    private func fileContents(in directory: URL) throws -> [String: String] {
        var contents: [String: String] = [:]
        for name in try FileManager.default.contentsOfDirectory(atPath: directory.path)
        where name != "tools" {
            contents[name] = try String(
                contentsOf: directory.appendingPathComponent(name),
                encoding: .utf8
            )
        }
        return contents
    }

    @Test("Encode validation accepts boundaries and rejects out-of-range CRF")
    func encodeValidation() throws {
        var minimum = try EncodeCommand.parse(["movie.mkv", "--crf", "0"])
        try minimum.validate()
        var maximum = try EncodeCommand.parse(["movie.mkv", "--crf", "51"])
        try maximum.validate()

        var belowMinimum = minimum
        belowMinimum.crf = -1
        #expect(throws: ValidationError.self) {
            try belowMinimum.validate()
        }
        var aboveMaximum = maximum
        aboveMaximum.crf = 52
        #expect(throws: ValidationError.self) {
            try aboveMaximum.validate()
        }
    }

    @Test("Subtitle commands validate files and extension")
    func subtitleValidation() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let video = try writeTestFile(directory.appendingPathComponent("movie.mkv"))
        let subtitle = try writeTestFile(directory.appendingPathComponent("movie.srt"))

        var missingVideo = try AddSubtitleCommand.parse([
            directory.appendingPathComponent("missing.mkv").path,
            subtitle.path,
        ])
        await #expect(throws: MediaDiscoveryError.self) {
            try await missingVideo.run()
        }

        var missingSubtitle = try AddSubtitleCommand.parse([
            video.path,
            directory.appendingPathComponent("missing.srt").path,
        ])
        let interruption = await #expect(throws: BatchInterruption.self) {
            try await missingSubtitle.run()
        }
        #expect(interruption?.underlying is MediaDiscoveryError)

        expectValidationFailure {
            _ = try AddSubtitleCommand.parse([video.path, video.path])
        }
        expectValidationFailure {
            _ = try AddMatchingSubtitlesCommand.parse([
                video.path,
                "--subtitle-extension", "...",
            ])
        }
    }
}

func expectValidationFailure(
    sourceLocation: SourceLocation = #_sourceLocation,
    _ parse: () throws -> Void
) {
    do {
        try parse()
        Issue.record("Parsing should fail validation", sourceLocation: sourceLocation)
    } catch {
        #expect(Vid.exitCode(for: error) == .validationFailure, sourceLocation: sourceLocation)
    }
}
