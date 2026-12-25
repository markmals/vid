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
            Video is never re-encoded and keeps any Dolby Vision metadata; audio \
            is copied unless --audio-codec says otherwise.

            Add --apple-compatible when the file should play in QuickTime Player, \
            Photos, Apple TV, or iOS. It applies the codec tags Apple software \
            needs to recognize the streams:

              - HEVC video: tagged hvc1 instead of hev1, with access-unit delimiters
              - Dolby Vision profile 5 HEVC video: tagged dvh1 instead of hvc1
              - Copied AC-3 and E-AC-3 audio: tagged ac-3 and ec-3
              - Audio encoded with --audio-codec eac3: tagged ec-3

            H.264 video and AAC audio need no tags. Without --apple-compatible, \
            Apple software may not recognize HEVC video tagged hev1 or untagged \
            Dolby audio, even though other players accept them.

            Examples:
              vid remux Movie.mkv
              vid remux Movie.mkv --apple-compatible --subtitles extract
              vid remux Movie.mp4 --apple-compatible --replace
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

    /// Whether the codec tags required by Apple playback software are applied.
    @Flag(
        name: .customLong("apple-compatible"),
        help: """
            Apply the codec tags QuickTime, Photos, Apple TV, and iOS require: \
            hvc1 (dvh1 for Dolby Vision profile 5) for HEVC video and ac-3 or \
            ec-3 for Dolby audio.
            """)
    var isAppleCompatible = false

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
                isAppleCompatible: isAppleCompatible,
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
