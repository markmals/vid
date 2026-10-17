import Foundation
import MediaDiscovery
import MediaProcessing

/// Converts existing media to Apple-compatible MP4 files, one input at a time.
///
/// Discovery searches directories recursively for `avi`, `mkv`, `mov`, and
/// `mp4` files. Each conversion includes matching external subtitle files,
/// embeds the preferred text subtitle, and stages the remaining subtitles as
/// sidecars. Where outputs go, and whether sources are replaced, is decided by
/// the caller's `OutputPolicy`.
public struct MediaConverter: Sendable {
    private let processor: MediaProcessor
    private let temporaryDirectoryRoot: URL

    /// Creates a converter with an injectable processor and temporary storage root.
    public init(
        processor: MediaProcessor = MediaProcessor(),
        temporaryDirectoryRoot: URL = FileManager.default.temporaryDirectory
    ) {
        self.processor = processor
        self.temporaryDirectoryRoot = temporaryDirectoryRoot
    }

    /// Finds every convertible file at a file or directory path.
    ///
    /// - Parameters:
    ///   - path: The file or directory to search; directories are searched recursively.
    ///   - outputPolicy: The policy whose destinations must not collide.
    /// - Returns: The discovered files, sorted by path.
    /// - Throws: A discovery error when the path is missing or contains no
    ///   convertible files, or `MediaProcessingError.duplicateDestination(path:)`
    ///   when two inputs would be written to the same output.
    public func inputs(at path: String, outputPolicy: OutputPolicy) throws -> [URL] {
        let files = try InputDiscovery().mediaFiles(
            at: [path],
            recursive: true,
            supportedExtensions: Self.supportedExtensions
        )
        try outputPolicy.validateDistinctDestinations(
            for: files,
            outputFilenameSuffix: ConversionPlan.outputFilenameSuffix
        )
        return files
    }

    /// Reports the file changes converting one input would make, without making them.
    ///
    /// - Throws: An error from subtitle discovery, probing, planning, or output validation.
    public func preview(
        _ file: URL,
        videoCodec: ConversionVideoCodec,
        outputPolicy: OutputPolicy
    ) async throws -> MediaFileChanges {
        try await processor.preview(
            file,
            outputPolicy: outputPolicy,
            plan: plan(for: file, videoCodec: videoCodec)
        )
    }

    /// Converts one input to an Apple-compatible MP4.
    ///
    /// - Parameters:
    ///   - file: The source media file.
    ///   - videoCodec: The video codec to use when re-encoding is required.
    ///   - outputPolicy: The destination and source-replacement behavior.
    ///   - progress: An asynchronous observer for the FFmpeg completion fraction.
    /// - Returns: The files the conversion created, replaced, and removed.
    /// - Throws: An error from subtitle discovery, probing, FFmpeg execution,
    ///   or the output transaction.
    public func convert(
        _ file: URL,
        videoCodec: ConversionVideoCodec,
        outputPolicy: OutputPolicy,
        progress: @escaping @Sendable (_ fraction: Double) async -> Void = { _ in }
    ) async throws -> MediaFileChanges {
        try await processor.process(
            file,
            outputPolicy: outputPolicy,
            plan: plan(for: file, videoCodec: videoCodec),
            temporaryDirectoryRoot: temporaryDirectoryRoot,
            progress: progress
        )
    }

    private func plan(for file: URL, videoCodec: ConversionVideoCodec) throws -> ConversionPlan {
        ConversionPlan(
            settings: .makeHighQuality(videoCodec: videoCodec),
            externalSubtitles: try ExternalSubtitleDiscovery().subtitles(matching: file)
        )
    }

    private static let supportedExtensions: Set<String> = [
        "avi", "mkv", "mov", "mp4",
    ]
}
