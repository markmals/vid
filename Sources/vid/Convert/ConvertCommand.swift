import ArgumentParser
import Foundation
import MediaConversion
import MediaProcessing

/// Converts an existing file or media library to Apple-compatible MP4 files.
struct ConvertCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "convert",
        abstract: "Convert existing media to Apple-compatible MP4 files.",
        discussion: """
            Copies video that is already compatible and otherwise encodes it with \
            --video-codec. Copied video keeps any Dolby Vision metadata; Dolby \
            Vision profile 5 video that would need encoding is refused. Normalizes \
            audio per stream, embeds one preferred text subtitle, and writes the \
            remaining subtitles as sidecars beside the output.

            Sources are kept unless --replace or --remove-source is passed.

            Examples:
              vid convert Movie.mkv
              vid convert ~/Media/Library --replace
              vid convert Movie.mkv --video-codec h264 --output-directory ~/Converted
            """,
    )

    /// A media file, or a directory searched recursively for convertible files.
    @Argument(
        help: "A media file, or a directory searched recursively for avi, mkv, mov, and mp4 files.")
    var path: String

    /// The output placement and source-cleanup arguments.
    @OptionGroup var output: MediaOutputOptions

    /// The video codec produced when re-encoding is required.
    @Option(name: .long, help: "Codec used when video must be re-encoded: h264 or h265.")
    var videoCodec: ConversionVideoCodecArgument = .h265

    /// Converts, or in a dry run previews, each discovered input and reports
    /// the files changed.
    ///
    /// - Throws: Any error raised while discovering inputs or converting a file.
    mutating func run() async throws {
        let converter = MediaConverter()
        let runner = MediaCommandRunner(output)
        let codec = videoCodec.codec
        let files = try converter.inputs(at: path, outputPolicy: runner.outputPolicy)
        let report = try await runner.run(files) { file, progress in
            let changes =
                runner.isDryRun
                ? try await converter.preview(
                    file,
                    videoCodec: codec,
                    outputPolicy: runner.outputPolicy
                )
                : try await converter.convert(
                    file,
                    videoCodec: codec,
                    outputPolicy: runner.outputPolicy,
                    progress: progress
                )
            return runner.report(file, changes: changes)
        }
        try JSONOutput.write(report)
    }
}

extension ConvertCommand: DescribedCommand {
    static var contract: CommandContract { .mediaCommand() }
}

enum ConversionVideoCodecArgument: String, CaseIterable, ExpressibleByArgument {
    case h264
    case h265

    var codec: ConversionVideoCodec {
        switch self {
        case .h264: .h264
        case .h265: .h265
        }
    }
}
