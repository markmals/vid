import ArgumentParser
import Foundation

/// The `vid` executable entry point that dispatches to media subcommands.
@main
struct Vid: AsyncParsableCommand {
    /// Declares the root command, its version, and the top-level subcommands.
    static let configuration = CommandConfiguration(
        commandName: "vid",
        abstract: "Convert and organize media with FFmpeg.",
        discussion: """
            Every command writes one JSON document to standard output when it \
            succeeds. Progress, FFmpeg warnings, and failures go to standard error; \
            a failure ends with a JSON error document and a nonzero exit status.

            Run `vid schema` for a JSON list of commands and error codes, and \
            `vid schema <command>` for one command's arguments, effects, and \
            output. Commands that change files accept --dry-run to report their \
            effects first; `vid inspect` reads back a file's streams afterward.
            """,
        version: "0.1.0",
        subcommands: [
            ConvertCommand.self,
            RemuxCommand.self,
            TagCommand.self,
            EncodeCommand.self,
            RepairCommand.self,
            SubtitlesCommand.self,
            InspectCommand.self,
            SchemaCommand.self,
        ],
    )

    /// Parses and runs a command, reporting any failure as a JSON error document.
    static func main() async {
        let arguments = Array(CommandLine.arguments.dropFirst())
        do {
            var command = try parseAsRoot(arguments)
            if var asyncCommand = command as? AsyncParsableCommand {
                try await asyncCommand.run()
            } else {
                try command.run()
            }
        } catch {
            exit(reporting: error, arguments: arguments)
        }
    }

    private static func exit(reporting error: any Error, arguments: [String]) -> Never {
        guard exitCode(for: error) != .success else {
            exit(withError: error)
        }

        let document = ErrorDocument(describing: error, arguments: arguments)
        // The document holds only strings, booleans, and arrays, so encoding cannot fail.
        try? JSONOutput.write(document, to: .standardError)
        exit(withError: ExitCode(document.error.code.exitStatus))
    }
}
