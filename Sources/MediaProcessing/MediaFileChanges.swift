import Foundation

/// The files a media operation writes and deletes for one input.
///
/// ``MediaProcessor`` returns the same description from a preview and from a
/// completed run, so a caller can compare planned effects with actual ones.
public struct MediaFileChanges: Equatable, Sendable {
    /// The main MP4 output.
    public let output: URL
    /// Outputs and subtitle sidecars that did not exist before the operation.
    public let createdFiles: [URL]
    /// Existing files whose contents the operation replaces, including an MP4
    /// source replaced in place.
    public let replacedFiles: [URL]
    /// Files the operation deletes after its output is committed.
    public let removedFiles: [URL]

    /// Creates a description of one input's file changes.
    public init(output: URL, createdFiles: [URL], replacedFiles: [URL], removedFiles: [URL]) {
        self.output = output
        self.createdFiles = createdFiles
        self.replacedFiles = replacedFiles
        self.removedFiles = removedFiles
    }

    /// Classifies the planned writes by whether each file exists right now.
    init(source: URL, output: URL, sidecars: [URL], policy: OutputPolicy) {
        let writes = [output] + sidecars
        let replacedFiles = writes.filter { FileManager.default.fileExists(atPath: $0.path) }
        let source = source.standardizedFileURL
        self.init(
            output: output,
            createdFiles: writes.filter { !replacedFiles.contains($0) },
            replacedFiles: replacedFiles,
            removedFiles: policy.removesSource && output != source ? [source] : []
        )
    }
}
