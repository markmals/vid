import FFprobe
import Foundation

/// The JSON document `vid inspect` writes to standard output on success.
struct InspectReport: Encodable, Sendable {
    let items: [InspectedMedia]
}

/// The probed duration and streams of one media file.
struct InspectedMedia: Encodable, Sendable {
    let input: String
    let durationSeconds: Double?
    let streams: [InspectedStream]

    init(input: URL, probe: MediaProbe) {
        self.input = input.path
        durationSeconds = probe.durationSeconds
        streams = probe.streams.map(InspectedStream.init)
    }
}

/// One stream as `vid` sees it when choosing what to copy, encode, or extract.
struct InspectedStream: Encodable, Sendable {
    enum SubtitleFormat: String, Encodable, Sendable {
        /// Text subtitles, which MP4 outputs embed as `mov_text`.
        case text
        /// Image-based subtitles, which MP4 outputs cannot embed.
        case bitmap
    }

    let index: Int
    let type: String?
    let codec: String?
    let codecTag: String?
    let channels: Int?
    /// The lowercased language tag.
    let language: String?
    let title: String?
    /// Enabled flags among `default`, `forced`, `hearingImpaired`, and `attachedPicture`.
    let dispositions: [String]
    /// Present only for subtitle streams.
    let subtitleFormat: SubtitleFormat?

    init(_ stream: MediaStream) {
        index = stream.index
        type = stream.codecType
        codec = stream.codecName
        codecTag = stream.codecTagString
        channels = stream.channels
        language = stream.language
        title = stream.tags?.title
        dispositions = Self.enabledDispositions(stream.disposition)
        subtitleFormat =
            stream.codecType == "subtitle" ? (stream.isBitmapSubtitle ? .bitmap : .text) : nil
    }

    private static func enabledDispositions(_ disposition: MediaStream.Disposition?) -> [String] {
        guard let disposition else {
            return []
        }
        let flags: [(name: String, value: Int?)] = [
            ("default", disposition.defaultFlag),
            ("forced", disposition.forcedFlag),
            ("hearingImpaired", disposition.hearingImpairedFlag),
            ("attachedPicture", disposition.attachedPictureFlag),
        ]
        return flags.filter { $0.value == 1 }.map(\.name)
    }
}
