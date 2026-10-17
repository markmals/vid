import Foundation

/// Renders conversion progress as terminal progress bars.
actor TerminalConversionProgressReporter {
    func reportFile(_ file: URL, fraction: Double) {
        let line = "Converting \(ProgressBar.render(fraction: fraction)) \(file.lastPathComponent)"
        write(line, completesLine: fraction >= 1)
    }

    func reportBatch(processed: Int, total: Int) {
        let fraction = total == 0 ? 1 : Double(processed) / Double(total)
        let line = "Files      \(ProgressBar.render(fraction: fraction)) \(processed)/\(total)"
        write(line, completesLine: processed >= total)
    }

    private func write(_ line: String, completesLine: Bool) {
        let terminator = completesLine ? "\n" : ""
        FileHandle.standardError.write(Data("\r\(line)\u{001B}[K\(terminator)".utf8))
    }
}

/// Produces a fixed-width textual progress bar and percentage.
enum ProgressBar {
    static func render(fraction: Double, width: Int = 30) -> String {
        let clamped = min(max(fraction, 0), 1)
        let filledWidth = Int((clamped * Double(width)).rounded(.down))
        let emptyWidth = width - filledWidth
        let percentage = Int((clamped * 100).rounded())
        return
            "[\(String(repeating: "=", count: filledWidth))\(String(repeating: "-", count: emptyWidth))] \(percentage)%"
    }
}
