import Foundation

/// A staged filesystem transaction that writes a media operation's output to a
/// temporary file and promotes it to its final location on commit.
///
/// The transaction chooses a collision-free destination, tracks whether the
/// source should be removed, and cleans up the temporary file if the operation
/// is abandoned.
public struct OutputTransaction: Sendable {
    /// The destination the committed output will occupy.
    public let finalURL: URL
    /// The standardized source file the operation reads from.
    public let sourceURL: URL
    /// The temporary file the operation writes before commit.
    public let temporaryURL: URL
    /// The private directory containing every intermediate artifact.
    public let temporaryDirectoryURL: URL

    private let backupURL: URL
    private let shouldRemoveSource: Bool

    /// Resolves and validates the final output, then creates an isolated
    /// temporary directory.
    ///
    /// - Parameters:
    ///   - sourceURL: The media file the operation reads.
    ///   - outputFilenameSuffix: The suffix used to avoid replacing an MP4
    ///     source when replacement was not requested.
    ///   - policy: The destination and source-removal behavior.
    ///   - temporaryDirectoryRoot: The root under which the transaction creates
    ///     its workspace. Use the destination filesystem when atomic promotion
    ///     is required.
    /// - Throws: Any error from ``OutputPolicy/validate(destination:for:)``,
    ///   or a filesystem error when the temporary directory cannot be created.
    public init(
        sourceURL: URL,
        outputFilenameSuffix: String,
        policy: OutputPolicy,
        temporaryDirectoryRoot: URL = FileManager.default.temporaryDirectory,
    ) throws {
        let standardizedSourceURL = sourceURL.standardizedFileURL
        finalURL = policy.destination(
            for: standardizedSourceURL,
            outputFilenameSuffix: outputFilenameSuffix
        )
        try policy.validate(destination: finalURL, for: standardizedSourceURL)
        try FileManager.default.createDirectory(
            at: temporaryDirectoryRoot,
            withIntermediateDirectories: true
        )
        temporaryDirectoryURL = temporaryDirectoryRoot.appendingPathComponent(
            "vid-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: temporaryDirectoryURL,
            withIntermediateDirectories: false
        )
        temporaryURL = temporaryDirectoryURL.appendingPathComponent("output.mp4")
        backupURL = temporaryDirectoryURL.appendingPathComponent("replaced-output.mp4")
        shouldRemoveSource = policy.removesSource
        self.sourceURL = standardizedSourceURL
    }

    /// Promotes the validated output and removes the source only after promotion.
    public func commit() throws {
        try ensureNonEmptyOutput()
        let fileManager = FileManager.default

        if finalURL == sourceURL {
            _ = try fileManager.replaceItemAt(finalURL, withItemAt: temporaryURL)
            discardTemporaryOutput()
            return
        }

        let replacedExistingOutput = fileManager.fileExists(atPath: finalURL.path)
        if replacedExistingOutput {
            try fileManager.moveItem(at: finalURL, to: backupURL)
        }

        do {
            try fileManager.moveItem(at: temporaryURL, to: finalURL)
            if shouldRemoveSource, fileManager.fileExists(atPath: sourceURL.path) {
                try fileManager.removeItem(at: sourceURL)
            }
        } catch {
            if fileManager.fileExists(atPath: finalURL.path) {
                try? fileManager.removeItem(at: finalURL)
            }
            if replacedExistingOutput, fileManager.fileExists(atPath: backupURL.path) {
                try? fileManager.moveItem(at: backupURL, to: finalURL)
            }
            throw error
        }

        discardTemporaryOutput()
    }

    /// Attempts to delete the complete temporary workspace if it still exists.
    ///
    /// Removal failures are ignored, so the workspace may remain on disk.
    public func discardTemporaryOutput() {
        guard FileManager.default.fileExists(atPath: temporaryDirectoryURL.path) else {
            return
        }
        try? FileManager.default.removeItem(at: temporaryDirectoryURL)
    }

    private func ensureNonEmptyOutput() throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: temporaryURL.path)
        guard let fileSize = attributes[.size] as? NSNumber, fileSize.int64Value > 0 else {
            throw MediaProcessingError.emptyOutput(path: temporaryURL.path)
        }
    }
}
