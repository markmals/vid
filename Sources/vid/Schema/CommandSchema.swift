import ArgumentParser
import Foundation
import MediaProcessing

/// `vid schema` without arguments: every runnable command, the error codes,
/// and the conventions shared by all commands.
struct CommandCatalog: Encodable {
    struct Entry: Encodable {
        let command: String
        let summary: String?
        let changesFiles: Bool
    }

    struct ErrorCodeEntry: Encodable {
        let code: ErrorCode
        let exitStatus: Int32
        let retryable: Bool
        let meaning: String
    }

    let name: String
    let version: String
    let summary: String
    let conventions: [String]
    let commands: [Entry]
    let errors: [ErrorCodeEntry]
    let errorOutput: OutputContract

    init() throws {
        name = Vid._commandName
        version = Vid.configuration.version
        summary = Vid.configuration.abstract
        conventions = Self.conventions
        commands = try CommandReference.root.runnableDescendants.map { command in
            Entry(
                command: command.name,
                summary: command.type.configuration.abstract,
                changesFiles: try command.contract.changesFiles
            )
        }
        errors = ErrorCode.allCases.map { code in
            ErrorCodeEntry(
                code: code,
                exitStatus: code.exitStatus,
                retryable: code.isRetryable,
                meaning: code.meaning
            )
        }
        errorOutput = Self.errorOutput
    }

    private static let conventions = [
        "On success, standard output holds exactly one JSON document and nothing else. Only --help, --version, and --generate-completion-script print text instead.",
        "Progress and FFmpeg warnings go to standard error. On failure, the exit status is nonzero and the last thing on standard error is a JSON error document.",
        "Every command that changes files accepts --dry-run, which reports the planned changes without making them.",
        "Paths in results are absolute. Run 'vid inspect' on an output to verify its streams.",
    ]

    private static let errorOutput = OutputContract(
        description: """
            error holds code, message, retryable, details, and an optional \
            suggestion. When a batch stops partway, items lists the inputs \
            already completed, failedInput the input that failed, and \
            remainingInputs the inputs never attempted.
            """,
        example: ErrorDocument(
            describing: BatchInterruption(
                completedItems: [MediaItemReport](),
                failedInput: URL(fileURLWithPath: "/Media/Movie.mkv"),
                remainingInputs: [URL(fileURLWithPath: "/Media/Other.mkv")],
                underlying: MediaProcessingError.outputExists(path: "/Media/Movie.mp4")
            ),
            arguments: []
        )
    )
}

/// `vid schema <command>`: everything needed to invoke one command correctly.
struct CommandSpecification: Encodable {
    struct Argument: Encodable {
        let name: String
        let required: Bool
        let repeating: Bool
        let help: String?
    }

    struct Option: Encodable {
        let name: String
        /// Other spellings, such as `-r` for `--recursive`; absent when there are none.
        let aliases: [String]?
        let kind: String
        let valueName: String?
        let defaultValue: String?
        let allowedValues: [String]?
        let required: Bool
        let repeating: Bool
        let help: String?

        private enum CodingKeys: String, CodingKey {
            case name, aliases, kind, valueName, allowedValues, required, repeating, help
            case defaultValue = "default"
        }
    }

    let command: String
    let summary: String?
    let discussion: String?
    let usage: String
    let changesFiles: Bool
    let supportsDryRun: Bool
    let destructiveOptions: [String]
    let arguments: [Argument]
    let options: [Option]
    let output: OutputContract

    init(_ command: CommandReference, parserInfo: ParserCommandInfo) throws {
        let contract = try command.contract
        let parsed = (parserInfo.arguments ?? []).filter(Self.isCommandSpecific)
        self.command = command.name
        summary = parserInfo.abstract
        discussion = parserInfo.discussion
        usage = Vid.usageString(for: command.type)
        changesFiles = contract.changesFiles
        destructiveOptions = contract.destructiveOptions
        arguments = parsed.filter { $0.kind == "positional" }.map { argument in
            Argument(
                name: argument.valueName ?? "",
                required: !argument.isOptional,
                repeating: argument.isRepeating,
                help: argument.abstract
            )
        }
        options = parsed.filter { $0.kind != "positional" }.map(Self.option)
        supportsDryRun = options.contains { $0.name == "--dry-run" }
        output = contract.output
    }

    private static func isCommandSpecific(_ argument: ParserArgumentInfo) -> Bool {
        argument.shouldDisplay && !["help", "version"].contains(argument.preferredName?.name)
    }

    private static func option(_ argument: ParserArgumentInfo) -> Option {
        let preferred = argument.preferredName?.spelling ?? ""
        let aliases = (argument.names ?? []).map(\.spelling).filter { $0 != preferred }
        return Option(
            name: preferred,
            aliases: aliases.isEmpty ? nil : aliases,
            kind: argument.kind,
            valueName: argument.kind == "option" ? argument.valueName : nil,
            defaultValue: argument.defaultValue,
            allowedValues: argument.allValues,
            required: !argument.isOptional,
            repeating: argument.isRepeating,
            help: argument.abstract
        )
    }
}

/// `vid schema <group>`: a command that only groups subcommands.
struct CommandGroupSpecification: Encodable {
    let command: String
    let summary: String?
    let subcommands: [String]

    init(_ group: CommandReference) {
        command = group.name
        summary = group.type.configuration.abstract
        subcommands = group.subcommands.map(\.name)
    }
}

extension CommandReference {
    /// Every command beneath this one that can be run, in declaration order.
    var runnableDescendants: [CommandReference] {
        subcommands.flatMap { subcommand in
            subcommand.subcommands.isEmpty ? [subcommand] : subcommand.runnableDescendants
        }
    }

    var contract: CommandContract {
        get throws {
            guard let described = type as? any DescribedCommand.Type else {
                throw MissingContractError(command: name)
            }
            return described.contract
        }
    }
}

/// A runnable command was added without a ``CommandContract``.
private struct MissingContractError: Error, CustomStringConvertible {
    let command: String

    var description: String {
        "'\(command)' does not declare a command contract."
    }
}
