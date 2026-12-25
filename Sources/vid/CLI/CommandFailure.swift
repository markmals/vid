import ArgumentParser
import CommandExecution
import FFprobe
import Foundation
import MediaDiscovery
import MediaProcessing

/// A failure described for agents: its category, what went wrong, the paths or
/// tools involved, and a corrective action when one is reliably known.
///
/// A command can throw one directly when it knows more than a generic error
/// would convey.
struct CommandFailure: Error, Encodable, Sendable {
    let code: ErrorCode
    let message: String
    let retryable: Bool
    let details: [String: String]
    let suggestion: String?

    init(
        code: ErrorCode,
        message: String,
        details: [String: String] = [:],
        suggestion: String? = nil
    ) {
        self.code = code
        self.message = message
        retryable = code.isRetryable
        self.details = details
        self.suggestion = suggestion
    }
}

extension CommandFailure {
    /// Describes an error thrown while parsing or running a command.
    ///
    /// - Parameters:
    ///   - error: The thrown error.
    ///   - arguments: The command-line arguments, used to identify the command
    ///     whose usage an invalid-argument failure refers to.
    init(describing error: any Error, arguments: [String]) {
        switch error {
        case let failure as CommandFailure:
            self = failure
        case let error as MediaDiscoveryError:
            self.init(error)
        case let error as MediaProcessingError:
            self.init(error)
        case let error as MediaProbeError:
            self.init(error)
        case let error as CommandExecutionError:
            self.init(error)
        case let error as ExecutableNotFoundError:
            self.init(
                code: .toolNotFound,
                message: error.localizedDescription,
                details: ["tool": error.tool],
                suggestion: "Install FFmpeg so that both ffmpeg and ffprobe are on PATH."
            )
        case let error as CocoaError:
            self.init(error)
        case is POSIXError:
            self.init(code: .ioError, message: error.localizedDescription)
        default:
            self.init(unclassified: error, arguments: arguments)
        }
    }

    private init(_ error: MediaDiscoveryError) {
        switch error {
        case .fileDoesNotExist(let path):
            self.init(code: .notFound, message: error.localizedDescription, details: ["path": path])
        case .noInputFiles:
            self.init(code: .notFound, message: error.localizedDescription)
        }
    }

    private init(_ error: MediaProcessingError) {
        let message = error.localizedDescription
        switch error {
        case .destinationIsInput(let path), .duplicateDestination(let path):
            self.init(code: .conflict, message: message, details: ["path": path])
        case .emptyOutput(let path):
            self.init(code: .toolFailed, message: message, details: ["path": path])
        case .incompatibleOutputOptions:
            self.init(code: .invalidArgument, message: message)
        case .invalidOutputDirectory(let path):
            self.init(
                code: .invalidArgument,
                message: message,
                details: ["path": path, "option": "--output-directory"],
                suggestion: "Create the directory first; --output-directory must already exist."
            )
        case .noVideoStream(let path):
            self.init(code: .unsupportedMedia, message: message, details: ["path": path])
        case .unencodableDolbyVision(let path, _):
            self.init(
                code: .unsupportedMedia,
                message: message,
                details: ["path": path],
                suggestion:
                    "Use vid remux, which copies the video and keeps its Dolby Vision metadata."
            )
        case .outputExists(let path):
            self.init(
                code: .conflict,
                message: message,
                details: ["path": path],
                suggestion: "Pass --overwrite to replace existing files."
            )
        }
    }

    private init(_ error: MediaProbeError) {
        switch error {
        case .unreadableProbe(let path):
            self.init(
                code: .unsupportedMedia,
                message: error.localizedDescription,
                details: ["path": path]
            )
        }
    }

    /// ffprobe fails only when it cannot read its input as media, so its
    /// failures describe the input rather than the tool.
    private init(_ error: CommandExecutionError) {
        var details = [
            "tool": error.tool,
            "status": error.status,
            "command": error.commandLine,
        ]
        if let diagnostic = error.diagnostic, !diagnostic.isEmpty {
            details["diagnostic"] = diagnostic
        }
        self.init(
            code: error.tool == "ffprobe" ? .unsupportedMedia : .toolFailed,
            message: error.localizedDescription,
            details: details
        )
    }

    private init(_ error: CocoaError) {
        let code: ErrorCode =
            switch error.code {
            case .fileNoSuchFile, .fileReadNoSuchFile: .notFound
            case .fileReadNoPermission, .fileWriteNoPermission: .permissionDenied
            default: .ioError
            }
        let path = error.userInfo[NSFilePathErrorKey] as? String
        self.init(
            code: code,
            message: error.localizedDescription,
            details: path.map { ["path": $0] } ?? [:]
        )
    }

    private init(unclassified error: any Error, arguments: [String]) {
        guard Vid.exitCode(for: error) == .validationFailure else {
            self.init(code: .internalError, message: String(describing: error))
            return
        }

        let command = CommandReference.matching(arguments)
        let schemaCommand = (["vid", "schema"] + command.path.dropFirst()).joined(separator: " ")
        self.init(
            code: .invalidArgument,
            message: Vid.message(for: error),
            details: [
                "command": command.name,
                "usage": Vid.usageString(for: command.type),
            ],
            suggestion: "Run '\(schemaCommand)' for the accepted arguments and their values."
        )
    }
}
