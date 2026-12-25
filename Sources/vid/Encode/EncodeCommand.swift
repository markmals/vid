import ArgumentParser
import FFprobe
import Foundation
import MediaEncoding
import MediaProcessing

/// The `encode` command, which re-encodes video as HEVC in an Apple-compatible MP4.
struct EncodeCommand: AsyncParsableCommand {
    /// The Argument Parser configuration describing the `encode` subcommand.
    static let configuration = CommandConfiguration(
        commandName: "encode",
        abstract: "Encode video as HEVC in an Apple-compatible MP4.",
        discussion: """
            Encodes the primary video stream with libx265 and tags it hvc1. By \
            default, audio is encoded as E-AC-3, text subtitles become mov_text \
            tracks, and bitmap subtitles are extracted beside the output.

            Dolby Vision profile 5 video is refused: its picture cannot be shown \
            without the Dolby Vision metadata, which encoding drops. Remux it \
            instead.

            Examples:
              vid encode Movie.mkv
              vid encode Movie.mkv --preset slow --crf 20
              vid encode ~/Media/Incoming --recursive --skip-hevc --remove-source
            """,
    )

    /// The input file and directory selection arguments.
    @OptionGroup var input: MediaInputOptions
    /// The output placement and source-cleanup arguments.
    @OptionGroup var output: MediaOutputOptions

    /// How subtitle tracks are handled during encoding.
    @Option(name: .long, help: "Subtitle handling: extract, text, or none.")
    var subtitles: SubtitleHandlingArgument = .extract

    /// The audio codec applied to the encoded output.
    @Option(name: .long, help: "Audio codec: eac3, aac, or copy.")
    var audioCodec: AudioCodecArgument = .eac3

    /// The audio bitrate used when audio is re-encoded.
    @Option(name: .long, help: "Audio bitrate used when audio is encoded.")
    var audioBitrate = "320k"

    /// The HEVC constant rate factor, from 0 (best quality) through 51.
    @Option(name: .long, help: "HEVC constant rate factor from 0 through 51.")
    var crf = 23

    /// The libx265 encoding preset controlling the speed/quality tradeoff.
    @Option(name: .long, help: "libx265 encoding preset.")
    var preset = "medium"

    /// Language codes whose audio tracks are excluded from the output.
    @Option(
        name: .long,
        help: "Exclude audio tracks with this language code. Repeat for multiple codes.")
    var excludeAudioLanguage: [String] = []

    /// Whether track dispositions are reset so the first audio and English subtitle tracks become default.
    @Flag(
        name: .customLong("normalize-dispositions"),
        help: "Reset defaults, then make the first audio and English subtitle tracks default.")
    var shouldNormalizeDispositions = false

    /// Whether inputs whose primary video stream is already HEVC are skipped.
    @Flag(
        name: .customLong("skip-hevc"),
        help: "Skip inputs whose primary video stream is already HEVC.")
    var shouldSkipHEVCInputs = false

    /// Validates option values before the command runs.
    ///
    /// - Throws: `ValidationError` when `--crf` is outside the range 0 through 51.
    mutating func validate() throws {
        guard (0...51).contains(crf) else {
            throw ValidationError("--crf must be between 0 and 51.")
        }
    }

    /// Encodes each discovered input, skipping sources already in HEVC when
    /// requested, and reports the files changed.
    ///
    /// With `--skip-hevc`, every input is probed before any is encoded, so
    /// skipped inputs never take part in destination collision checks.
    ///
    /// - Throws: Any error raised while discovering inputs, probing, or processing files.
    mutating func run() async throws {
        let settings = EncodeSettings(
            audioEncoding: audioCodec.encoding(bitrate: audioBitrate),
            crf: crf,
            excludedAudioLanguages: Set(excludeAudioLanguage.map { $0.lowercased() }),
            shouldNormalizeDispositions: shouldNormalizeDispositions,
            preset: preset,
            subtitleHandling: subtitles.handling,
        )
        let plan = EncodePlan(settings: settings)
        let runner = MediaCommandRunner(output)
        let files = try input.files()
        let probes = shouldSkipHEVCInputs ? try await Self.probes(of: files) : [:]
        try runner.outputPolicy.validateDistinctDestinations(
            for: files.filter { !Self.isHEVC(probes[$0.path]) },
            outputFilenameSuffix: plan.outputFilenameSuffix
        )

        let report = try await runner.run(files) { file, progress in
            let probe = probes[file.path]
            if Self.isHEVC(probe) {
                return MediaItemReport(
                    skipping: file,
                    reason: "The primary video stream is already HEVC."
                )
            }
            let changes = try await runner.apply(plan, to: file, probe: probe, progress: progress)
            return runner.report(file, changes: changes)
        }
        try JSONOutput.write(report)
    }

    private static func probes(of files: [URL]) async throws -> [String: MediaProbe] {
        let prober = MediaProber()
        var probes: [String: MediaProbe] = [:]
        for file in files {
            probes[file.path] = try await prober.probe(file)
        }
        return probes
    }

    private static func isHEVC(_ probe: MediaProbe?) -> Bool {
        probe?.firstVideoStream?.codecName == "hevc"
    }
}

extension EncodeCommand: DescribedCommand {
    static var contract: CommandContract { .mediaCommand() }
}
