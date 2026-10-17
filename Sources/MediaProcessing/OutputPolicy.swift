import Foundation

/// The resolved output behavior for a media operation, derived from command
/// options.
public struct OutputPolicy: Sendable {
    /// The directory the output should be written to, or `nil` to write beside
    /// the source file.
    public let outputDirectory: URL?
    /// Whether an existing file at the destination may be overwritten.
    public let shouldOverwriteExistingOutput: Bool
    /// Whether the source file should be removed after a successful commit.
    public let shouldRemoveSource: Bool
    /// Whether an MP4 input should be replaced in place and any other source
    /// container should be removed after the MP4 output is committed.
    public let shouldReplaceInput: Bool

    /// Creates a resolved media output policy.
    public init(
        outputDirectory: URL?,
        shouldOverwriteExistingOutput: Bool,
        shouldRemoveSource: Bool,
        shouldReplaceInput: Bool
    ) {
        self.outputDirectory = outputDirectory
        self.shouldOverwriteExistingOutput = shouldOverwriteExistingOutput
        self.shouldRemoveSource = shouldRemoveSource
        self.shouldReplaceInput = shouldReplaceInput
    }

    /// Returns the final output URL for `source` without touching the filesystem.
    ///
    /// The output is the source's basename with an `.mp4` extension, in
    /// ``outputDirectory`` or beside the source. When that name is the source
    /// itself and replacement was not requested, `outputFilenameSuffix` is
    /// inserted before the extension (for example `Movie.remuxed.mp4`).
    public func destination(for source: URL, outputFilenameSuffix: String) -> URL {
        let standardizedSource = source.standardizedFileURL
        let directory =
            outputDirectory?.standardizedFileURL ?? standardizedSource.deletingLastPathComponent()
        let baseName = standardizedSource.deletingPathExtension().lastPathComponent
        let mp4URL = directory.appendingPathComponent("\(baseName).mp4").standardizedFileURL

        if mp4URL == standardizedSource, !shouldReplaceInput {
            return directory.appendingPathComponent("\(baseName).\(outputFilenameSuffix).mp4")
                .standardizedFileURL
        }
        return mp4URL
    }

    /// Verifies that `destination` can be written for `source` under this policy.
    ///
    /// - Throws: ``MediaProcessingError/incompatibleOutputOptions(reason:)``
    ///   when replacement is combined with an output directory,
    ///   ``MediaProcessingError/invalidOutputDirectory(path:)`` when the output
    ///   directory is missing, or ``MediaProcessingError/outputExists(path:)``
    ///   when another file occupies `destination` and overwriting was not
    ///   requested.
    public func validate(destination: URL, for source: URL) throws {
        if shouldReplaceInput, outputDirectory != nil {
            throw MediaProcessingError.incompatibleOutputOptions(
                reason: "--replace cannot be combined with --output-directory."
            )
        }
        if let outputDirectory {
            var isDirectory: ObjCBool = false
            guard
                FileManager.default.fileExists(
                    atPath: outputDirectory.path,
                    isDirectory: &isDirectory
                ),
                isDirectory.boolValue
            else {
                throw MediaProcessingError.invalidOutputDirectory(path: outputDirectory.path)
            }
        }
        if destination != source.standardizedFileURL {
            try ensureCanWrite(destination)
        }
    }

    /// Verifies that no output in a batch collides with another input's output
    /// or with another input.
    ///
    /// Batches run in order, so an output written over a later input would
    /// destroy that input before its turn.
    ///
    /// - Throws: ``MediaProcessingError/duplicateDestination(path:)`` naming
    ///   the first output claimed by more than one input, or
    ///   ``MediaProcessingError/destinationIsInput(path:)`` naming the first
    ///   output that is also a different input.
    public func validateDistinctDestinations(
        for inputs: [URL],
        outputFilenameSuffix: String
    ) throws {
        let inputPaths = Set(inputs.map(\.standardizedFileURL.path))
        var destinations = Set<String>()
        for input in inputs {
            let destination = destination(for: input, outputFilenameSuffix: outputFilenameSuffix)
            guard destinations.insert(destination.path).inserted else {
                throw MediaProcessingError.duplicateDestination(path: destination.path)
            }
            if destination != input.standardizedFileURL, inputPaths.contains(destination.path) {
                throw MediaProcessingError.destinationIsInput(path: destination.path)
            }
        }
    }

    /// Whether a committed output is followed by deleting a distinct source.
    var removesSource: Bool {
        shouldRemoveSource || shouldReplaceInput
    }

    /// Throws when `file` exists and overwriting was not requested.
    func ensureCanWrite(_ file: URL) throws {
        if FileManager.default.fileExists(atPath: file.path), !shouldOverwriteExistingOutput {
            throw MediaProcessingError.outputExists(path: file.path)
        }
    }
}
