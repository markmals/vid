import ArgumentParser

/// Describes `vid` itself as JSON so a caller can discover commands and
/// inspect their arguments without prior knowledge of the tool.
struct SchemaCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "schema",
        abstract: "Describe vid's commands, arguments, effects, and output as JSON.",
        discussion: """
            Without arguments, lists every command with whether it changes files, \
            every error code with its exit status, and the conventions all \
            commands follow. With a command path, describes that command's \
            arguments, options and their defaults and allowed values, the options \
            that delete or replace files, whether it supports --dry-run, and an \
            example of its output. Never changes anything.

            Examples:
              vid schema
              vid schema remux
              vid schema subtitles add
            """,
    )

    /// The command path to describe, for example `subtitles add`.
    @Argument(help: "The command to describe, for example 'remux' or 'subtitles add'.")
    var command: [String] = []

    /// Writes the catalog or the requested command's specification.
    ///
    /// - Throws: An `INVALID_ARGUMENT` ``CommandFailure`` when the command path
    ///   names no command.
    mutating func run() async throws {
        let names = command.flatMap { $0.split(separator: " ").map(String.init) }
        let path = names.first == Vid._commandName ? Array(names.dropFirst()) : names
        guard !path.isEmpty else {
            try JSONOutput.write(CommandCatalog())
            return
        }

        guard let reference = CommandReference.named(path),
            let parserInfo = try ParserCommandInfo.root().descendant(named: path)
        else {
            let name = ([Vid._commandName] + path).joined(separator: " ")
            throw CommandFailure(
                code: .invalidArgument,
                message: "There is no command named '\(name)'.",
                details: ["command": name],
                suggestion: "Run 'vid schema' to list every command."
            )
        }
        if reference.subcommands.isEmpty {
            try JSONOutput.write(CommandSpecification(reference, parserInfo: parserInfo))
        } else {
            try JSONOutput.write(CommandGroupSpecification(reference))
        }
    }
}

extension SchemaCommand: DescribedCommand {
    static var contract: CommandContract {
        .readOnly(output: .schema)
    }
}
