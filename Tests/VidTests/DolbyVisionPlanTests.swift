import Foundation
import Testing

@testable import FFprobe
@testable import MediaConversion
@testable import MediaEncoding
@testable import MediaProcessing
@testable import MediaRemux
@testable import MediaRepair
@testable import MediaSubtitles

/// Profile 5 Dolby Vision (compatibility ID 0) has no picture that plays
/// without its metadata, so an MP4 that loses the `dvcC` box, or carries it
/// under an `hvc1` tag Apple software reads as plain HEVC, plays pink and
/// green. Profile 8.1 (compatibility ID 1) has an HDR10 base layer.
@Suite("Dolby Vision plans")
struct DolbyVisionPlanTests {
    private let input = URL(fileURLWithPath: "/media/movie.mkv")
    private let output = URL(fileURLWithPath: "/tmp/output.mp4")

    @Test("Probe decoding reads the Dolby Vision configuration record")
    func probeDecoding() throws {
        let json = """
            {"streams": [
              {"index": 0, "codec_name": "hevc", "codec_type": "video", "side_data_list": [
                {"side_data_type": "DOVI configuration record", "dv_profile": 5, "dv_bl_signal_compatibility_id": 0}
              ]},
              {"index": 1, "codec_name": "hevc", "codec_type": "video", "side_data_list": [
                {"side_data_type": "DOVI configuration record", "dv_profile": 8, "dv_bl_signal_compatibility_id": 1}
              ]},
              {"index": 2, "codec_name": "eac3", "codec_type": "audio", "side_data_list": [
                {"side_data_type": "Audio Service Type"}
              ]}
            ]}
            """
        let probe = try JSONDecoder().decode(MediaProbe.self, from: Data(json.utf8))

        #expect(probe.streams[0].dolbyVisionConfiguration?.dolbyVisionProfile == 5)
        #expect(probe.streams[0].requiresDolbyVisionMetadata)
        #expect(probe.streams[1].dolbyVisionConfiguration?.dolbyVisionProfile == 8)
        #expect(!probe.streams[1].requiresDolbyVisionMetadata)
        #expect(probe.streams[2].dolbyVisionConfiguration == nil)
    }

    @Test("Apple-compatible remux keeps the configuration and tags profile 5 dvh1")
    func appleCompatibleRemux() throws {
        let plan = remuxPlan(isAppleCompatible: true)
        let profile5 = try plan.makeExecutionPlan(
            input: input, output: output, probe: probe(compatibility: 0))
        #expect(profile5.ffmpegArguments.containsSequence(["-strict", "unofficial"]))
        #expect(profile5.ffmpegArguments.containsSequence(["-tag:v:0", "dvh1"]))

        let profile8 = try plan.makeExecutionPlan(
            input: input, output: output, probe: probe(compatibility: 1))
        #expect(profile8.ffmpegArguments.containsSequence(["-strict", "unofficial"]))
        #expect(profile8.ffmpegArguments.containsSequence(["-tag:v:0", "hvc1"]))

        let plain = try plan.makeExecutionPlan(
            input: input, output: output, probe: probe(compatibility: nil))
        #expect(!plain.ffmpegArguments.contains("-strict"))
        #expect(plain.ffmpegArguments.containsSequence(["-tag:v:0", "hvc1"]))
    }

    @Test("Plain remux keeps the configuration without retagging")
    func plainRemux() throws {
        let execution = try remuxPlan(isAppleCompatible: false)
            .makeExecutionPlan(input: input, output: output, probe: probe(compatibility: 0))
        #expect(execution.ffmpegArguments.containsSequence(["-strict", "unofficial"]))
        #expect(!execution.ffmpegArguments.contains("-tag:v:0"))
    }

    @Test("Conversion copies profile 5 with its configuration under dvh1")
    func conversionCopy() throws {
        for target in [ConversionVideoCodec.h264, .h265] {
            let execution = try ConversionPlan(settings: conversionSettings(target))
                .makeExecutionPlan(input: input, output: output, probe: probe(compatibility: 0))
            #expect(execution.ffmpegArguments.containsSequence(["-c:v", "copy"]))
            #expect(execution.ffmpegArguments.containsSequence(["-strict", "unofficial"]))
            #expect(execution.ffmpegArguments.containsSequence(["-tag:v:0", "dvh1"]))
        }
    }

    @Test("Conversion refuses to re-encode profile 5 video")
    func conversionEncode() throws {
        #expect(throws: MediaProcessingError.self) {
            try ConversionPlan(settings: conversionSettings(.h265))
                .makeExecutionPlan(
                    input: input, output: output, probe: probe(codec: "av1", compatibility: 0))
        }
    }

    @Test("Encode and repair refuse profile 5 but encode profile 8")
    func encodeAndRepair() throws {
        let encode = EncodePlan(
            settings: EncodeSettings(
                audioEncoding: .copy,
                crf: 23,
                excludedAudioLanguages: [],
                shouldNormalizeDispositions: false,
                preset: "medium",
                subtitleHandling: .none,
            ))
        let plans: [any MediaOperationPlan] = [encode, RepairPlan()]
        for plan in plans {
            do {
                _ = try plan.makeExecutionPlan(
                    input: input, output: output, probe: probe(compatibility: 0))
                Issue.record("\(type(of: plan)) must refuse profile 5")
            } catch MediaProcessingError.unencodableDolbyVision(let path, let profile) {
                #expect(path == input.path)
                #expect(profile == 5)
            }

            let profile8 = try plan.makeExecutionPlan(
                input: input, output: output, probe: probe(compatibility: 1))
            #expect(!profile8.ffmpegArguments.contains("-strict"))
        }
    }

    @Test("Adding a subtitle keeps the configuration and tags profile 5 dvh1")
    func addSubtitle() throws {
        let execution = try AddSubtitlePlan(
            subtitle: URL(fileURLWithPath: "/media/movie.srt"),
            language: "eng",
            title: "English"
        ).makeExecutionPlan(input: input, output: output, probe: probe(compatibility: 0))
        #expect(execution.ffmpegArguments.containsSequence(["-strict", "unofficial"]))
        #expect(execution.ffmpegArguments.containsSequence(["-tag:v:0", "dvh1"]))
    }

    private func remuxPlan(isAppleCompatible: Bool) -> RemuxPlan {
        RemuxPlan(
            outputFilenameSuffix: "remuxed",
            settings: RemuxSettings(
                isAppleCompatible: isAppleCompatible,
                audioEncoding: .copy,
                subtitleHandling: .none,
            ),
        )
    }

    /// A video stream with a Dolby Vision configuration record carrying
    /// `compatibility`, or none when it is `nil`, plus one audio stream.
    private func probe(codec: String = "hevc", compatibility: Int?) -> MediaProbe {
        let sideData = compatibility.map { compatibility in
            [
                MediaStream.SideData(
                    type: "DOVI configuration record",
                    dolbyVisionProfile: compatibility == 0 ? 5 : 8,
                    dolbyVisionCompatibilityID: compatibility,
                )
            ]
        }
        return MediaProbe(streams: [
            MediaStream(
                index: 0,
                codecName: codec,
                codecType: "video",
                disposition: nil,
                tags: nil,
                sideData: sideData,
            ),
            mediaStream(index: 1, codec: "eac3", type: "audio", language: "eng"),
        ])
    }
}
