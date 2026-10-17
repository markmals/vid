import ArgumentParser
import FFprobe

/// Reports the streams of media files so their state can be checked before
/// and after other commands.
struct InspectCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "inspect",
        abstract: "Describe the streams in media files without changing them.",
        discussion: """
            Probes each input with ffprobe and reports its duration and every \
            stream's index, type, codec, codec tag, channels, language, title, \
            dispositions, and whether a subtitle is text or bitmap. Use it to \
            choose options before a run and to verify outputs after one.

            Examples:
              vid inspect Movie.mkv
              vid inspect ~/Media/Incoming --recursive
              vid inspect "$(vid remux Movie.mkv --apple-compatible | jq -r '.items[0].output')"
            """,
    )

    /// The input file and directory selection arguments.
    @OptionGroup var input: MediaInputOptions

    /// Probes every discovered input and reports its streams.
    ///
    /// - Throws: Any error raised while discovering or probing inputs.
    mutating func run() async throws {
        let prober = MediaProber()
        let items = try await InputBatch(reportsProgress: false).run(over: input.files()) {
            file, _ in
            InspectedMedia(input: file, probe: try await prober.probe(file))
        }
        try JSONOutput.write(InspectReport(items: items))
    }
}

extension InspectCommand: DescribedCommand {
    static var contract: CommandContract { .readOnly(output: .inspectReport) }
}
