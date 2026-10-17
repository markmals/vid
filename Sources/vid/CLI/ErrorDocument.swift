import Foundation

/// The JSON document written to standard error when a command fails.
///
/// When a batch stopped partway, the document also lists the results that
/// were completed before the failure, the input that failed, and the inputs
/// that were never attempted.
struct ErrorDocument: Encodable, Sendable {
    let error: CommandFailure
    let items: (any Encodable & Sendable)?
    let failedInput: String?
    let remainingInputs: [String]?

    init(describing error: any Error, arguments: [String]) {
        guard let interruption = error as? BatchInterruption else {
            self.error = CommandFailure(describing: error, arguments: arguments)
            items = nil
            failedInput = nil
            remainingInputs = nil
            return
        }

        self.error = CommandFailure(describing: interruption.underlying, arguments: arguments)
        items = interruption.completedItems
        failedInput = interruption.failedInput.path
        remainingInputs = interruption.remainingInputs.map(\.path)
    }

    private enum CodingKeys: String, CodingKey {
        case error, items, failedInput, remainingInputs
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(error, forKey: .error)
        if let items {
            try container.encode(items, forKey: .items)
        }
        try container.encodeIfPresent(failedInput, forKey: .failedInput)
        try container.encodeIfPresent(remainingInputs, forKey: .remainingInputs)
    }
}
