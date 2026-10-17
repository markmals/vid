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

    mutating func run() async throws {
        let converter = MediaConverter()
        let outputPolicy = OutputPolicy(
            outputDirectory: nil,
            shouldOverwriteExistingOutput: true,
            shouldRemoveSource: false,
            shouldReplaceInput: true
        )
        let files = try converter.inputs(at: path, outputPolicy: outputPolicy)
        let progressReporter = TerminalConversionProgressReporter()
        await progressReporter.reportBatch(processed: 0, total: files.count)

        for (index, file) in files.enumerated() {
            _ = try await converter.convert(
                file,
                videoCodec: videoCodec.codec,
                outputPolicy: outputPolicy
            ) { fraction in
                await progressReporter.reportFile(file, fraction: fraction)
            }
            await progressReporter.reportBatch(processed: index + 1, total: files.count)
        }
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
