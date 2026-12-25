/// A stable, machine-readable failure category and its process exit status.
///
/// Exit statuses follow the BSD `sysexits` conventions where one applies.
enum ErrorCode: String, CaseIterable, Encodable, Sendable {
    case invalidArgument = "INVALID_ARGUMENT"
    case notFound = "NOT_FOUND"
    case conflict = "CONFLICT"
    case unsupportedMedia = "UNSUPPORTED_MEDIA"
    case permissionDenied = "PERMISSION_DENIED"
    case toolNotFound = "TOOL_NOT_FOUND"
    case toolFailed = "TOOL_FAILED"
    case ioError = "IO_ERROR"
    case internalError = "INTERNAL"

    var exitStatus: Int32 {
        switch self {
        case .invalidArgument: 64
        case .unsupportedMedia: 65
        case .notFound: 66
        case .toolNotFound: 69
        case .internalError: 70
        case .conflict: 73
        case .ioError: 74
        case .permissionDenied: 77
        case .toolFailed: 1
        }
    }

    /// Whether repeating the failed operation unchanged can reasonably succeed.
    var isRetryable: Bool {
        self == .ioError
    }

    var meaning: String {
        switch self {
        case .invalidArgument:
            "An argument or option is missing, malformed, or combined with an incompatible one."
        case .notFound:
            "An input path does not exist, or no supported media files matched it."
        case .conflict:
            "An output already exists, or two inputs would be written to the same output."
        case .unsupportedMedia:
            "ffprobe could not read the input as media, it lacks a stream the command requires, or its video cannot be re-encoded without ruining the picture."
        case .permissionDenied:
            "The filesystem refused to read or write a path."
        case .toolNotFound:
            "ffmpeg or ffprobe is not installed or not on PATH."
        case .toolFailed:
            "ffmpeg exited unsuccessfully or produced an empty output."
        case .ioError:
            "A filesystem operation failed for another reason, such as a full disk."
        case .internalError:
            "An unexpected failure inside vid."
        }
    }
}
