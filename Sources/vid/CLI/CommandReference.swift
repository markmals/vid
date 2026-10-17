import ArgumentParser

/// A command in the `vid` hierarchy, identified by its full name path.
struct CommandReference {
    /// The command names from the root, for example `["vid", "subtitles", "add"]`.
    let path: [String]
    let type: any ParsableCommand.Type

    static var root: CommandReference {
        CommandReference(path: [Vid._commandName], type: Vid.self)
    }

    /// The executable command path, for example `vid subtitles add`.
    var name: String {
        path.joined(separator: " ")
    }

    var subcommands: [CommandReference] {
        type.configuration.subcommands.map { subcommand in
            CommandReference(path: path + [subcommand._commandName], type: subcommand)
        }
    }

    /// The deepest command whose subcommand names lead `arguments`.
    static func matching(_ arguments: [String]) -> CommandReference {
        var command = root
        for argument in arguments {
            guard let subcommand = command.subcommand(named: argument) else {
                break
            }
            command = subcommand
        }
        return command
    }

    /// The command reached by following exactly `names` from the root, if any.
    static func named(_ names: [String]) -> CommandReference? {
        names.reduce(Optional(root)) { command, name in command?.subcommand(named: name) }
    }

    private func subcommand(named name: String) -> CommandReference? {
        subcommands.first { $0.path.last == name }
    }
}
