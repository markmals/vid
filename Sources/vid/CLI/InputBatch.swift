import Foundation

/// Runs one operation per input in order, stopping at the first failure.
struct InputBatch {
    /// Whether per-input progress is written to standard error.
    let reportsProgress: Bool

    /// Applies `operation` to every input and returns the results in input order.
    ///
    /// - Throws: ``BatchInterruption`` wrapping the first error, together with
    ///   the results completed before it and the inputs never attempted.
    func run<Item: Encodable & Sendable>(
        over inputs: [URL],
        _ operation: (
            _ input: URL,
            _ progress: @escaping @Sendable (_ fraction: Double) async -> Void
        ) async throws -> Item
    ) async throws -> [Item] {
        let reporter = reportsProgress ? ProgressReporter() : nil
        var items: [Item] = []
        items.reserveCapacity(inputs.count)

        for (offset, input) in inputs.enumerated() {
            await reporter?.start(input, position: offset + 1, count: inputs.count)
            do {
                items.append(
                    try await operation(input) { fraction in
                        await reporter?.update(fraction: fraction)
                    })
                await reporter?.finish()
            } catch {
                await reporter?.finish()
                throw BatchInterruption(
                    completedItems: items,
                    failedInput: input,
                    remainingInputs: Array(inputs[(offset + 1)...]),
                    underlying: error
                )
            }
        }
        return items
    }
}

/// A batch that stopped at a failing input after completing earlier ones.
struct BatchInterruption: Error {
    /// The results of the inputs that finished before the failure.
    let completedItems: any Encodable & Sendable
    let failedInput: URL
    let remainingInputs: [URL]
    let underlying: any Error
}
