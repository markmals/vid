import FFprobe
import Foundation
import MediaProcessing

/// Applies media operations to a batch of inputs under one output policy and
/// collects the per-input report.
struct MediaCommandRunner {
    let outputPolicy: OutputPolicy
    private let processor = MediaProcessor()

    init(outputPolicy: OutputPolicy) {
        self.outputPolicy = outputPolicy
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

    /// Runs a per-input operation over every input, showing progress on standard error.
    func run(
        _ inputs: [URL],
        _ operation: (
            _ input: URL,
            _ progress: @escaping @Sendable (_ fraction: Double) async -> Void
        ) async throws -> MediaItemReport
    ) async throws -> MediaCommandReport {
        let items = try await InputBatch(reportsProgress: true).run(over: inputs, operation)
        return MediaCommandReport(items: items)
    }

    /// Processes one input with `plan`.
    func apply(
        _ plan: some MediaOperationPlan,
        to input: URL,
        probe: MediaProbe? = nil,
        progress: @escaping @Sendable (_ fraction: Double) async -> Void
    ) async throws -> MediaFileChanges {
        try await processor.process(
            input,
            outputPolicy: outputPolicy,
            plan: plan,
            probe: probe,
            progress: progress
        )
    }

    func report(
        _ input: URL,
        changes: MediaFileChanges,
        removing additionalFiles: [URL] = []
    ) -> MediaItemReport {
        MediaItemReport(input: input, changes: changes, removing: additionalFiles)
    }
}
