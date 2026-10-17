import FFprobe
import Foundation
import MediaProcessing

/// Applies media operations to a batch of inputs under one output policy and
/// collects the per-input report.
///
/// In a dry run, every operation is previewed instead of performed: inputs are
/// probed and validated, but FFmpeg never runs and no file changes.
struct MediaCommandRunner {
    let outputPolicy: OutputPolicy
    let isDryRun: Bool
    private let processor = MediaProcessor()

    init(_ options: MediaOutputOptions) {
        outputPolicy = options.makeOutputPolicy()
        isDryRun = options.isDryRun
    }

    /// Applies `plan` to every input after rejecting colliding destinations.
    func run(_ inputs: [URL], plan: some MediaOperationPlan) async throws -> MediaCommandReport {
        try outputPolicy.validateDistinctDestinations(
            for: inputs,
            outputFilenameSuffix: plan.outputFilenameSuffix
        )
        return try await run(inputs) { input, progress in
            try await report(input, changes: apply(plan, to: input, progress: progress))
        }
    }

    /// Runs a per-input operation over every input, showing progress on
    /// standard error unless this is a dry run.
    func run(
        _ inputs: [URL],
        _ operation: (
            _ input: URL,
            _ progress: @escaping @Sendable (_ fraction: Double) async -> Void
        ) async throws -> MediaItemReport
    ) async throws -> MediaCommandReport {
        let items = try await InputBatch(reportsProgress: !isDryRun).run(over: inputs, operation)
        return MediaCommandReport(dryRun: isDryRun, items: items)
    }

    /// Processes one input with `plan`, or previews it in a dry run.
    func apply(
        _ plan: some MediaOperationPlan,
        to input: URL,
        probe: MediaProbe? = nil,
        progress: @escaping @Sendable (_ fraction: Double) async -> Void
    ) async throws -> MediaFileChanges {
        if isDryRun {
            return try await processor.preview(
                input,
                outputPolicy: outputPolicy,
                plan: plan,
                probe: probe
            )
        }
        return try await processor.process(
            input,
            outputPolicy: outputPolicy,
            plan: plan,
            probe: probe,
            progress: progress
        )
    }

    /// Describes one input's changes as planned in a dry run, or as completed.
    func report(
        _ input: URL,
        changes: MediaFileChanges,
        removing additionalFiles: [URL] = []
    ) -> MediaItemReport {
        MediaItemReport(
            input: input,
            status: isDryRun ? .planned : .completed,
            changes: changes,
            removing: additionalFiles
        )
    }
}
