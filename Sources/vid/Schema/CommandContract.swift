import ArgumentParser

/// A command that declares the facts its argument definitions cannot express.
protocol DescribedCommand: ParsableCommand {
    static var contract: CommandContract { get }
}

/// Whether a command changes files, which of its options destroy data, and
/// what it writes to standard output.
struct CommandContract: Sendable {
    /// Whether a run can create, replace, or delete files.
    let changesFiles: Bool
    /// Options that delete files or replace existing ones.
    let destructiveOptions: [String]
    let output: OutputContract

    /// A command that never changes files.
    static func readOnly(output: OutputContract) -> CommandContract {
        CommandContract(changesFiles: false, destructiveOptions: [], output: output)
    }

    /// A command that applies a media operation to each input under the shared
    /// output options.
    static func mediaCommand(additionalDestructiveOptions: [String] = []) -> CommandContract {
        CommandContract(
            changesFiles: true,
            destructiveOptions: ["--overwrite", "--remove-source", "--replace"]
                + additionalDestructiveOptions,
            output: .mediaReport
        )
    }
}
