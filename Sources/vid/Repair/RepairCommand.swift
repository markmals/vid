import ArgumentParser
import MediaProcessing
import MediaRepair

/// Deinterlaces and re-encodes problematic videos as H.264/AAC MP4 files.
struct RepairCommand: AsyncParsableCommand {
    /// Declares the `repair` command and its user-facing description.
    static let configuration = CommandConfiguration(
        commandName: "repair",
        abstract: "Deinterlace and re-encode problematic video as H.264/AAC MP4.",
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
        let runner = MediaCommandRunner(outputPolicy: output.makeOutputPolicy())
        try JSONOutput.write(await runner.run(input.files(), plan: RepairPlan()))
    }
}
