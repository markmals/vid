import Foundation
import MediaProcessing

/// The JSON document a media command writes to standard output on success.
struct MediaCommandReport: Encodable, Sendable {
    /// Whether the items describe planned rather than completed changes.
    let dryRun: Bool
    let items: [MediaItemReport]
}

/// The outcome for one input of a media command.
///
/// The file lists use the same meaning whether the changes are planned or
/// completed, so a dry run's report can be compared with a real run's.
struct MediaItemReport: Encodable, Sendable {
    enum Status: String, Encodable, Sendable {
        /// The operation ran and its output is committed.
        case completed
        /// A dry run validated the operation; nothing was changed.
        case planned
        /// The input was deliberately left unprocessed; ``MediaItemReport/reason`` says why.
        case skipped
    }

    let input: String
    let status: Status
    /// The main MP4 output, absent for a skipped input.
    let output: String?
    /// Files that did not exist before the operation.
    let createdFiles: [String]
    /// Existing files whose contents the operation replaces.
    let replacedFiles: [String]
    /// Files the operation deletes.
    let removedFiles: [String]
    let reason: String?

    /// Describes a planned or processed input, adding any files the command
    /// removes beyond those reported by the processor.
    init(
        input: URL,
        status: Status,
        changes: MediaFileChanges,
        removing additionalFiles: [URL] = []
    ) {
        self.input = input.path
        self.status = status
        output = changes.output.path
        createdFiles = changes.createdFiles.map(\.path)
        replacedFiles = changes.replacedFiles.map(\.path)
        removedFiles = (changes.removedFiles + additionalFiles).map(\.path)
        reason = nil
    }

    /// Describes an input that was intentionally not processed.
    init(skipping input: URL, reason: String) {
        self.input = input.path
        status = .skipped
        output = nil
        createdFiles = []
        replacedFiles = []
        removedFiles = []
        self.reason = reason
    }
}
