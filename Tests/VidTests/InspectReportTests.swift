import Foundation
import Testing

@testable import FFprobe
@testable import vid

@Suite("Media inspection")
struct InspectReportTests {
    @Test("Inspection reports dispositions and subtitle formats as vid classifies them")
    func streamDescriptions() throws {
        let probe = try conversionProbe(
            streams: [
                ProbeStreamFixture(
                    index: 0, codec: "hevc", type: "video", codecTag: "hvc1", isDefault: true),
                ProbeStreamFixture(
                    index: 1, codec: "eac3", type: "audio", channels: 6, language: "ENG"),
                ProbeStreamFixture(
                    index: 2, codec: "subrip", type: "subtitle", language: "spa",
                    title: "Spanish", isForced: true),
                ProbeStreamFixture(
                    index: 3, codec: "hdmv_pgs_subtitle", type: "subtitle",
                    isHearingImpaired: true),
            ],
            duration: 12.5
        )

        let media = InspectedMedia(input: URL(fileURLWithPath: "/media/movie.mkv"), probe: probe)

        #expect(media.input == "/media/movie.mkv")
        #expect(media.durationSeconds == 12.5)
        #expect(
            media.streams.map(\.dispositions) == [["default"], [], ["forced"], ["hearingImpaired"]])
        #expect(media.streams.map(\.subtitleFormat) == [nil, nil, .text, .bitmap])
        #expect(media.streams.map(\.language) == [nil, "eng", "spa", nil])
        #expect(media.streams.map(\.codecTag) == ["hvc1", nil, nil, nil])
    }
}
