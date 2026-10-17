import ArgumentParser
import Foundation
import MediaProcessing
import MediaRemux

/// The `remux` command, which repackages media as MP4 without re-encoding video.
struct RemuxCommand: AsyncParsableCommand {
    /// The Argument Parser configuration describing the `remux` subcommand.
    static let configuration = CommandConfiguration(
        commandName: "remux",
        abstract: "Repackage media as MP4 without re-encoding video.",
        discussion: """
            Copies the primary video stream and every audio stream into an MP4 \
            container, keeping or extracting subtitles according to --subtitles. \
            Video is never re-encoded; audio is copied unless --audio-codec says \
            otherwise.

            For playback in QuickTime Player, Photos, or on Apple TV and iOS, use \
            `vid tag` instead: it performs the same repackaging and also applies \
            the codec tags Apple software requires.

            Examples:
              vid remux Movie.mkv
              vid remux Movie.mkv --subtitles none --audio-codec aac --audio-bitrate 192k
              vid remux ~/Media/Incoming --recursive --output-directory ~/Media/Remuxed
            """,
    )

    /// The input file and directory selection arguments.
    @OptionGroup var input: MediaInputOptions
    /// The output placement and source-cleanup arguments.
    @OptionGroup var output: MediaOutputOptions

    /// How subtitle tracks are handled during remuxing.
    @Option(name: .long, help: "Subtitle handling: text, extract, or none.")
    var subtitles: SubtitleHandlingArgument = .text

    /// The audio codec applied to the remuxed output.
    @Option(name: .long, help: "Audio codec: copy, eac3, or aac.")
    var audioCodec: AudioCodecArgument = .copy

    /// The audio bitrate used when audio is re-encoded.
    @Option(name: .long, help: "Audio bitrate used when audio is encoded.")
    var audioBitrate = "320k"

    /// Remuxes each discovered input into an MP4 container and reports the files changed.
    ///
    /// - Throws: Any error raised while discovering inputs or processing files.
    mutating func run() async throws {
        let plan = RemuxPlan(
            outputFilenameSuffix: "remuxed",
            settings: RemuxSettings(
                isAppleCompatible: false,
                audioEncoding: audioCodec.encoding(bitrate: audioBitrate),
                subtitleHandling: subtitles.handling,
            ),
        )
        let runner = MediaCommandRunner(output)
        try JSONOutput.write(await runner.run(input.files(), plan: plan))
    }
}

extension RemuxCommand: DescribedCommand {
    static var contract: CommandContract { .mediaCommand() }
}

/// The `tag` command, which creates an Apple-compatible MP4 without re-encoding video.
struct TagCommand: AsyncParsableCommand {
    /// The Argument Parser configuration describing the `tag` subcommand.
    static let configuration = CommandConfiguration(
        commandName: "tag",
        abstract: "Repackage media as MP4 with the codec tags Apple players require.",
        discussion: """
            Repackages each input as MP4 exactly like `vid remux`, then applies \
            the codec tags that QuickTime Player, Photos, Apple TV, and iOS need \
            to recognize the streams:

              - HEVC video: tagged hvc1 instead of hev1, with access-unit delimiters
              - Copied AC-3 and E-AC-3 audio: tagged ac-3 and ec-3
              - Audio encoded with --audio-codec eac3: tagged ec-3

            Video is never re-encoded. Bitmap subtitles are extracted beside the \
            output by default.

            Examples:
              vid tag Movie.mkv
              vid tag Movie.mp4 --replace
              vid tag ~/Media/Movies --recursive --remove-source
            """,
    )

    /// The input file and directory selection arguments.
    @OptionGroup var input: MediaInputOptions
    /// The output placement and source-cleanup arguments.
    @OptionGroup var output: MediaOutputOptions

    /// How subtitle tracks are handled during tagging.
    @Option(name: .long, help: "Subtitle handling: extract, text, or none.")
    var subtitles: SubtitleHandlingArgument = .extract

    /// The audio codec applied to the tagged output.
    @Option(name: .long, help: "Audio codec: copy, eac3, or aac.")
    var audioCodec: AudioCodecArgument = .copy

    /// The audio bitrate used when audio is re-encoded.
    @Option(name: .long, help: "Audio bitrate used when audio is encoded.")
    var audioBitrate = "320k"

    /// Tags each discovered input as an Apple-compatible MP4 and reports the files changed.
    ///
    /// - Throws: Any error raised while discovering inputs or processing files.
    mutating func run() async throws {
        let plan = RemuxPlan(
            outputFilenameSuffix: "tagged",
            settings: RemuxSettings(
                isAppleCompatible: true,
                audioEncoding: audioCodec.encoding(bitrate: audioBitrate),
                subtitleHandling: subtitles.handling,
            ),
        )
        let runner = MediaCommandRunner(output)
        try JSONOutput.write(await runner.run(input.files(), plan: plan))
    }
}

extension TagCommand: DescribedCommand {
    static var contract: CommandContract { .mediaCommand() }
}
