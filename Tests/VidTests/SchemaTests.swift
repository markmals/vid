import Foundation
import Testing

@testable import vid

@Suite("Command schema")
struct SchemaTests {
    @Test("Every runnable command's contract matches the options it accepts")
    func contractsMatchParser() throws {
        let parserRoot = try ParserCommandInfo.root()
        let commands = CommandReference.root.runnableDescendants
        #expect(!commands.isEmpty)

        for command in commands {
            let parserInfo = try #require(parserRoot.descendant(named: command.path.dropFirst()))
            let specification = try CommandSpecification(command, parserInfo: parserInfo)
            let optionNames = Set(specification.options.map(\.name))

            #expect(
                optionNames.isSuperset(of: specification.destructiveOptions),
                "\(command.name) lists a destructive option it does not accept")
            #expect(
                specification.supportsDryRun == specification.changesFiles,
                "\(command.name) must support --dry-run exactly when it changes files")
        }
    }

    @Test("Options carry the parser's aliases, defaults, and allowed values")
    func optionDetails() throws {
        let remux = try #require(CommandReference.named(["remux"]))
        let parserInfo = try #require(try ParserCommandInfo.root().descendant(named: ["remux"]))
        let specification = try CommandSpecification(remux, parserInfo: parserInfo)
        let options = Dictionary(uniqueKeysWithValues: specification.options.map { ($0.name, $0) })

        #expect(specification.arguments.map(\.name) == ["paths"])
        #expect(specification.arguments.first?.required == true)
        #expect(specification.arguments.first?.repeating == true)
        #expect(options["--recursive"]?.aliases == ["-r"])
        #expect(options["--recursive"]?.kind == "flag")
        #expect(options["--subtitles"]?.defaultValue == "text")
        #expect(options["--subtitles"]?.allowedValues == ["extract", "none", "text"])
        #expect(options["--help"] == nil)
        #expect(options["--version"] == nil)
    }

    @Test("Command paths resolve exactly or not at all")
    func commandLookup() {
        #expect(CommandReference.named(["subtitles", "add"])?.name == "vid subtitles add")
        #expect(CommandReference.named(["subtitles", "missing"]) == nil)
        #expect(
            CommandReference.matching(["subtitles", "add", "movie.mkv"]).name == "vid subtitles add"
        )
        #expect(CommandReference.matching(["--help"]).name == "vid")
    }
}
