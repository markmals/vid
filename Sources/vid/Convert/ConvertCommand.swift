import ArgumentParser
import Foundation
import MediaConversion
import MediaProcessing

/// Converts an existing file or media library to Apple-compatible MP4 files.
struct ConvertCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "convert",
        abstract: "Convert existing media to Apple-compatible MP4 files.",
    )

    /// A media file or directory to process recursively.
    @Argument(help: "A media file or directory to convert.")
    var path: String

    /// The video codec produced when re-encoding is required.
    @Option(name: .long, help: "Target video codec: h264 or h265.")
    var videoCodec: ConversionVideoCodecArgument = .h265

    /// Converts each discovered input and reports the files changed.
    ///
    /// - Throws: Any error raised while discovering inputs or converting a file.
    mutating func run() async throws {
        let converter = MediaConverter()
        let runner = MediaCommandRunner(
            outputPolicy: OutputPolicy(
                outputDirectory: nil,
                shouldOverwriteExistingOutput: true,
                shouldRemoveSource: false,
                shouldReplaceInput: true
            )
        )
        let codec = videoCodec.codec
        let files = try converter.inputs(at: path, outputPolicy: runner.outputPolicy)
        let report = try await runner.run(files) { file, progress in
            let changes = try await converter.convert(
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
