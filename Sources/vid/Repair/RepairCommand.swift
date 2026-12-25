import ArgumentParser
import MediaProcessing
import MediaRepair

/// Deinterlaces and re-encodes problematic videos as H.264/AAC MP4 files.
struct RepairCommand: AsyncParsableCommand {
    /// Declares the `repair` command and its user-facing description.
    static let configuration = CommandConfiguration(
        commandName: "repair",
        abstract: "Deinterlace and re-encode problematic video as H.264/AAC MP4.",
        discussion: """
            Uses a fixed compatibility profile: the primary video stream and the \
            first audio stream only, libx264 at CRF 18 with yadif deinterlacing \
            and yuv420p, AAC audio at 192 kb/s, and no subtitles.

            Dolby Vision profile 5 video is refused: its picture cannot be shown \
            without the Dolby Vision metadata, which encoding drops.

            Examples:
              vid repair Broken.mkv
              vid repair Broken.mp4 --replace
              vid repair ~/Media/Problematic --recursive --output-directory ~/Media/Repaired
            """,
    )

    /// Input file discovery options shared across media commands.
    @OptionGroup var input: MediaInputOptions

    /// Output destination and disposition options shared across media commands.
    @OptionGroup var output: MediaOutputOptions

    /// Repairs each discovered input by re-encoding it to H.264/AAC MP4 and
    /// reports the files changed.
    ///
    /// - Throws: Any error thrown while discovering inputs or processing a file.
    mutating func run() async throws {
        let runner = MediaCommandRunner(output)
        try JSONOutput.write(await runner.run(input.files(), plan: RepairPlan()))
    }
}

extension RepairCommand: DescribedCommand {
    static var contract: CommandContract { .mediaCommand() }
}
