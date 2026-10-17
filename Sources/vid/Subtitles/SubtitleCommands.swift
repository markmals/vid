import ArgumentParser
import Foundation
import MediaDiscovery
import MediaProcessing
import MediaSubtitles

/// Groups the subcommands that add external subtitle tracks to videos.
struct SubtitlesCommand: ParsableCommand {
    /// Declares the `subtitles` command group and its subtitle subcommands.
    static let configuration = CommandConfiguration(
        commandName: "subtitles",
        abstract: "Add external subtitle files to videos as tracks.",
        subcommands: [AddSubtitleCommand.self, AddMatchingSubtitlesCommand.self],
    )
}

/// Embeds a single external text subtitle file into one video as a new track.
struct AddSubtitleCommand: AsyncParsableCommand {
    /// Declares the `add` subcommand that embeds one subtitle track.
    static let configuration = CommandConfiguration(
        commandName: "add",
        abstract: "Add an external text subtitle track to one video.",
        discussion: """
            Adds the subtitle file as a new mov_text track. Existing text \
            subtitles are kept, and existing bitmap subtitles are extracted \
            beside the output.

            Examples:
              vid subtitles add Movie.mp4 Movie.srt
              vid subtitles add Movie.mp4 Movie.es.srt --language spa --title Spanish
              vid subtitles add Movie.mp4 Movie.srt --replace --remove-subtitle
            """,
    )

    /// Path to the video that will receive the subtitle track.
    @Argument(help: "Video that will receive the subtitle track.")
    var video: String

    /// Path to the external text subtitle file to embed.
    @Argument(help: "External text subtitle file.")
    var subtitle: String

    /// Output destination and disposition options shared across media commands.
    @OptionGroup var output: MediaOutputOptions

    /// ISO 639 language code recorded on the embedded subtitle track.
    @Option(name: .long, help: "ISO 639 subtitle language code.")
    var language = "eng"

    /// Human-readable title recorded on the embedded subtitle track.
    @Option(name: .long, help: "Subtitle track title.")
    var title = "ENG"

    /// Whether to delete the external subtitle file after it is successfully embedded.
    @Flag(
        name: .customLong("remove-subtitle"),
        help: "Permanently remove the external subtitle after success.")
    var shouldRemoveSubtitle = false

    /// Rejects a subtitle path that names the video itself.
    ///
    /// - Throws: `ValidationError` when both paths resolve to the same file.
    mutating func validate() throws {
        guard
            FilePathResolver.resolvedURL(for: video) != FilePathResolver.resolvedURL(for: subtitle)
        else {
            throw ValidationError("The video and subtitle must be different files.")
        }
    }

    /// Embeds the subtitle track into the video and reports the files changed.
    ///
    /// - Throws: A ``MediaDiscoveryError`` when either path does not exist, or
    ///   any error thrown while processing the video or removing the subtitle.
    mutating func run() async throws {
        let videoURL = FilePathResolver.resolvedURL(for: video)
        guard FileManager.default.fileExists(atPath: videoURL.path) else {
            throw MediaDiscoveryError.fileDoesNotExist(path: videoURL.path)
        }

        let embedding = SubtitleEmbedding(
            runner: MediaCommandRunner(output),
            language: language,
            title: title,
            removesSubtitle: shouldRemoveSubtitle
        )
        let subtitleURL = FilePathResolver.resolvedURL(for: subtitle)
        let report = try await embedding.runner.run([videoURL]) { video, progress in
            try await embedding.add(subtitleURL, to: video, progress: progress)
        }
        try JSONOutput.write(report)
    }
}

extension AddSubtitleCommand: DescribedCommand {
    static var contract: CommandContract {
        .mediaCommand(additionalDestructiveOptions: ["--remove-subtitle"])
    }
}

/// Embeds same-named external subtitle files into multiple videos in one pass.
struct AddMatchingSubtitlesCommand: AsyncParsableCommand {
    /// Declares the `add-matching` subcommand that batch-embeds subtitle tracks.
    static let configuration = CommandConfiguration(
        commandName: "add-matching",
        abstract: "Add same-named external subtitle files to multiple videos.",
        discussion: """
            Pairs each video with the file beside it that has the same basename \
            and --subtitle-extension, for example Movie.mkv with Movie.srt. A \
            video without a matching subtitle stops the batch with NOT_FOUND.

            Examples:
              vid subtitles add-matching Movie.mkv
              vid subtitles add-matching ~/Media/TV --recursive --replace --remove-subtitle
            """,
    )

    /// Input file discovery options shared across media commands.
    @OptionGroup var input: MediaInputOptions

    /// Output destination and disposition options shared across media commands.
    @OptionGroup var output: MediaOutputOptions

    /// File extension of the same-named subtitle file expected beside each video.
    @Option(name: .long, help: "Extension of same-named subtitle files.")
    var subtitleExtension = "srt"

    /// ISO 639 language code recorded on each embedded subtitle track.
    @Option(name: .long, help: "ISO 639 subtitle language code.")
    var language = "eng"

    /// Human-readable title recorded on each embedded subtitle track.
    @Option(name: .long, help: "Subtitle track title.")
    var title = "ENG"

    /// Whether to delete each matched external subtitle file after it is embedded.
    @Flag(
        name: .customLong("remove-subtitle"),
        help: "Permanently remove each matched subtitle after its video succeeds.")
    var shouldRemoveSubtitle = false

    private var normalizedExtension: String {
        subtitleExtension.trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }

    /// Rejects a subtitle extension that is empty once its dots are removed.
    ///
    /// - Throws: `ValidationError` when `--subtitle-extension` is empty.
    mutating func validate() throws {
        guard !normalizedExtension.isEmpty else {
            throw ValidationError("--subtitle-extension cannot be empty.")
        }
    }

    /// Embeds the matching subtitle file for each discovered video and reports
    /// the files changed.
    ///
    /// For every input video, this looks for a sibling file with the same base
    /// name and the configured subtitle extension and embeds it as a track. A
    /// missing subtitle stops the batch.
    ///
    /// - Throws: Any error thrown while discovering inputs, processing a
    ///   video, or removing a matched subtitle.
    mutating func run() async throws {
        let embedding = SubtitleEmbedding(
            runner: MediaCommandRunner(output),
            language: language,
            title: title,
            removesSubtitle: shouldRemoveSubtitle
        )
        let videos = try input.files()
        try embedding.runner.outputPolicy.validateDistinctDestinations(
            for: videos,
            outputFilenameSuffix: AddSubtitlePlan.outputFilenameSuffix
        )

        let subtitleExtension = normalizedExtension
        let report = try await embedding.runner.run(videos) { video, progress in
            let subtitle = video.deletingPathExtension().appendingPathExtension(subtitleExtension)
            return try await embedding.add(subtitle, to: video, progress: progress)
        }
        try JSONOutput.write(report)
    }
}

extension AddMatchingSubtitlesCommand: DescribedCommand {
    static var contract: CommandContract {
        .mediaCommand(additionalDestructiveOptions: ["--remove-subtitle"])
    }
}

/// Adds one external subtitle file to a video and optionally deletes the file.
private struct SubtitleEmbedding {
    let runner: MediaCommandRunner
    let language: String
    let title: String
    let removesSubtitle: Bool

    func add(
        _ subtitle: URL,
        to video: URL,
        progress: @escaping @Sendable (_ fraction: Double) async -> Void
    ) async throws -> MediaItemReport {
        guard FileManager.default.fileExists(atPath: subtitle.path) else {
            throw MediaDiscoveryError.fileDoesNotExist(path: subtitle.path)
        }
        // Deleting the subtitle happens after the output is committed, where a
        // failure can no longer be rolled back, so refuse up front.
        if removesSubtitle, !FileManager.default.isDeletableFile(atPath: subtitle.path) {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: subtitle.path])
        }

        let plan = AddSubtitlePlan(subtitle: subtitle, language: language, title: title)
        let changes = try await runner.apply(plan, to: video, progress: progress)
        guard removesSubtitle else {
            return runner.report(video, changes: changes)
        }
        if !runner.isDryRun {
            try FileManager.default.removeItem(at: subtitle)
        }
        return runner.report(video, changes: changes, removing: [subtitle])
    }
}
