import ArgumentParser
import Foundation

/// The subset of ArgumentParser's `--experimental-dump-help` document that
/// `vid schema` republishes.
///
/// Reading the parser's own description of each command keeps the schema's
/// arguments, defaults, and allowed values identical to what the parser
/// accepts.
struct ParserCommandInfo: Decodable {
    let commandName: String
    let abstract: String?
    let discussion: String?
    let subcommands: [ParserCommandInfo]?
    let arguments: [ParserArgumentInfo]?

    /// The parser's description of the whole `vid` command tree.
    static func root() throws -> ParserCommandInfo {
        struct Document: Decodable {
            let command: ParserCommandInfo
        }
        return try JSONDecoder().decode(Document.self, from: Data(Vid._dumpHelp().utf8)).command
    }

    /// The descendant reached by following `names` from this command.
    func descendant(named names: some Sequence<String>) -> ParserCommandInfo? {
        var command = self
        for name in names {
            guard let subcommand = command.subcommands?.first(where: { $0.commandName == name })
            else {
                return nil
            }
            command = subcommand
        }
        return command
    }
}

/// One argument, option, or flag as ArgumentParser describes it.
struct ParserArgumentInfo: Decodable {
    struct Name: Decodable {
        let kind: String
        let name: String

        /// The name as typed on the command line, for example `--recursive` or `-r`.
        var spelling: String {
            kind == "short" ? "-\(name)" : "--\(name)"
        }
    }

    let kind: String
    let shouldDisplay: Bool
    let isOptional: Bool
    let isRepeating: Bool
    let names: [Name]?
    let preferredName: Name?
    let valueName: String?
    let defaultValue: String?
    let allValues: [String]?
    let abstract: String?
}
