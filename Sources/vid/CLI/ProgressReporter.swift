import Foundation

#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#elseif canImport(Musl)
    import Musl
#endif

/// Reports per-input progress on standard error.
///
/// A terminal gets one redrawn progress bar per input. Anything else, such as
/// a log file or an agent's captured output, gets a single line when each
/// input starts, without terminal control sequences.
actor ProgressReporter {
    private let isTerminal = isatty(FileHandle.standardError.fileDescriptor) != 0
    private var label = ""
    private var isDrawing = false

    func start(_ input: URL, position: Int, count: Int) {
        guard isTerminal else {
            write("[\(position)/\(count)] \(input.path)\n")
            return
        }
        label = "[\(position)/\(count)] \(input.lastPathComponent)"
        update(fraction: 0)
    }

    func update(fraction: Double) {
        guard isTerminal else {
            return
        }
        isDrawing = true
        write("\r\(ProgressBar.render(fraction: fraction)) \(label)\u{001B}[K")
    }

    func finish() {
        guard isDrawing else {
            return
        }
        isDrawing = false
        write("\n")
    }

    private func write(_ text: String) {
        FileHandle.standardError.write(Data(text.utf8))
    }
}

/// Produces a fixed-width textual progress bar and percentage.
enum ProgressBar {
    static func render(fraction: Double, width: Int = 30) -> String {
        let clamped = min(max(fraction, 0), 1)
        let filledWidth = Int((clamped * Double(width)).rounded(.down))
        let emptyWidth = width - filledWidth
        let percentage = Int((clamped * 100).rounded())
        let bar =
            String(repeating: "=", count: filledWidth)
            + String(repeating: "-", count: emptyWidth)
        return "[\(bar)] \(percentage)%"
    }
}
