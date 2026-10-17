import Foundation

/// A staged subtitle sidecar that is promoted beside the main output on commit
/// and restored to its previous state on rollback.
final class SidecarTransaction: @unchecked Sendable {
    let extraction: SubtitleExtractionPlan
    let finalURL: URL
    let temporaryURL: URL

    private let backupURL: URL
    private var didCommit = false

    init(
        extraction: SubtitleExtractionPlan,
        outputDirectory: URL,
        temporaryDirectory: URL,
        policy: OutputPolicy
    ) throws {
        self.extraction = extraction
        finalURL = outputDirectory.appendingPathComponent(extraction.outputFilename)
        try policy.ensureCanWrite(finalURL)

        let outputExtension = finalURL.pathExtension
        temporaryURL = temporaryDirectory.appendingPathComponent(
            "sidecar-\(UUID().uuidString).\(outputExtension)"
        )
        backupURL = temporaryDirectory.appendingPathComponent(
            "replaced-sidecar-\(UUID().uuidString).\(outputExtension)"
        )
    }

    func commit() throws {
        try ensureNonEmptyOutput()
        let fileManager = FileManager.default
        let replacesExistingOutput = fileManager.fileExists(atPath: finalURL.path)
        if replacesExistingOutput {
            try fileManager.moveItem(at: finalURL, to: backupURL)
        }

        do {
            try fileManager.moveItem(at: temporaryURL, to: finalURL)
            didCommit = true
        } catch {
            if replacesExistingOutput, fileManager.fileExists(atPath: backupURL.path) {
                try? fileManager.moveItem(at: backupURL, to: finalURL)
            }
            throw error
        }
    }

    func rollback() {
        let fileManager = FileManager.default
        if didCommit, fileManager.fileExists(atPath: finalURL.path) {
            try? fileManager.removeItem(at: finalURL)
        }
        if fileManager.fileExists(atPath: backupURL.path) {
            try? fileManager.moveItem(at: backupURL, to: finalURL)
        }
        if fileManager.fileExists(atPath: temporaryURL.path) {
            try? fileManager.removeItem(at: temporaryURL)
        }
        didCommit = false
    }

    func ensureNonEmptyOutput() throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: temporaryURL.path)
        guard let fileSize = attributes[.size] as? NSNumber, fileSize.int64Value > 0 else {
            throw MediaProcessingError.emptyOutput(path: temporaryURL.path)
        }
    }
}
