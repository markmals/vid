import FFprobe
import Foundation
import MediaProcessing

/// What a command writes to standard output on success, with an example
/// encoded from the same types the command uses, so its fields cannot drift.
struct OutputContract: Encodable, Sendable {
    let description: String
    let example: (any Encodable & Sendable)?

    private enum CodingKeys: String, CodingKey {
        case description, example
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(description, forKey: .description)
        if let example {
            try container.encode(example, forKey: .example)
        }
    }
}

extension OutputContract {
    static let mediaReport = OutputContract(
        description: """
            One item per input in processing order. status is completed, planned \
            (with --dry-run), or skipped (with a reason). createdFiles, \
            replacedFiles, and removedFiles list absolute paths; output is the \
            main MP4.
            """,
        example: MediaCommandReport(
            dryRun: false,
            items: [
                MediaItemReport(
                    input: URL(fileURLWithPath: "/Media/Movie.mkv"),
                    status: .completed,
                    changes: MediaFileChanges(
                        output: URL(fileURLWithPath: "/Media/Movie.mp4"),
                        createdFiles: [
                            URL(fileURLWithPath: "/Media/Movie.mp4"),
                            URL(fileURLWithPath: "/Media/Movie_sub3.sup"),
                        ],
                        replacedFiles: [],
                        removedFiles: [URL(fileURLWithPath: "/Media/Movie.mkv")]
                    )
                )
            ]
        )
    )

    static let inspectReport = OutputContract(
        description: """
            One item per input with its duration in seconds and every stream. \
            dispositions lists enabled flags; subtitleFormat (text or bitmap) \
            appears only on subtitle streams. Fields ffprobe does not report are \
            omitted.
            """,
        example: InspectReport(items: [
            InspectedMedia(
                input: URL(fileURLWithPath: "/Media/Movie.mp4"),
                probe: MediaProbe(
                    streams: [
                        MediaStream(
                            index: 0,
                            codecName: "hevc",
                            codecType: "video",
                            disposition: MediaStream.Disposition(defaultFlag: 1),
                            tags: nil,
                            codecTagString: "hvc1"
                        ),
                        MediaStream(
                            index: 1,
                            codecName: "eac3",
                            codecType: "audio",
                            disposition: MediaStream.Disposition(defaultFlag: 1),
                            tags: MediaStream.Tags(language: "eng"),
                            codecTagString: "ec-3",
                            channels: 6
                        ),
                        MediaStream(
                            index: 2,
                            codecName: "hdmv_pgs_subtitle",
                            codecType: "subtitle",
                            disposition: MediaStream.Disposition(forcedFlag: 1),
                            tags: MediaStream.Tags(language: "eng", title: "Forced")
                        ),
                    ],
                    format: MediaProbe.Format(duration: "5423.2")
                )
            )
        ])
    )

    static let schema = OutputContract(
        description: """
            Without arguments, the command catalog, error codes, and output \
            conventions. With a command path, that command's arguments, options, \
            effects, and output.
            """,
        example: nil
    )
}
