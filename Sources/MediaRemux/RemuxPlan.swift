import FFprobe
import Foundation
import MediaProcessing

/// A media operation plan that repackages the source into an MP4 container
/// without re-encoding the video, optionally applying Apple-compatible tagging.
public struct RemuxPlan: MediaOperationPlan {
    /// The filename suffix applied when the default output would collide with
    /// the source file (for example `remuxed`), chosen by the caller.
    public let outputFilenameSuffix: String

    /// The settings controlling Apple compatibility, audio, and subtitle handling.
    public let settings: RemuxSettings

    /// Creates a remux operation plan.
    public init(outputFilenameSuffix: String, settings: RemuxSettings) {
        self.outputFilenameSuffix = outputFilenameSuffix
        self.settings = settings
    }

    /// Builds the FFmpeg execution plan that remuxes the source to MP4.
    ///
    /// The video stream is copied; audio and subtitles are mapped per the
    /// settings. A Dolby Vision configuration is kept. When Apple compatibility
    /// is requested, HEVC video gains an access-unit-delimiter bitstream filter
    /// and an `hvc1` tag (`dvh1` for profile 5 Dolby Vision), and audio streams
    /// receive Apple codec tags.
    ///
    /// - Parameters:
    ///   - input: The source media file to remux.
    ///   - output: The destination file path written by FFmpeg.
    ///   - probe: The probe describing the source streams.
    /// - Returns: The execution plan with the FFmpeg arguments and any bitmap
    ///   subtitles to extract.
    /// - Throws: `MediaProcessingError.noVideoStream(path:)` when `input` has no
    ///   video stream.
    public func makeExecutionPlan(
        input: URL,
        output: URL,
        probe: MediaProbe,
    ) throws -> FFmpegExecutionPlan {
        let video = try FFmpegPlanSupport.requiredVideoStream(in: probe, input: input)
        let audio = probe.audioStreams
        let subtitles = FFmpegPlanSupport.subtitleStreams(
            in: probe,
            handling: settings.subtitleHandling,
        )

        var arguments = FFmpegPlanSupport.inputArguments(for: input)
        FFmpegPlanSupport.appendMaps(
            video: video,
            audio: audio,
            subtitles: subtitles,
            to: &arguments,
        )
        arguments += ["-c:v", "copy"]
        FFmpegPlanSupport.appendDolbyVisionOptions(forCopied: video, to: &arguments)
        FFmpegPlanSupport.appendAudioEncoding(settings.audioEncoding, to: &arguments)
        FFmpegPlanSupport.appendSubtitleOutputOptions(for: subtitles, to: &arguments)
        arguments += ["-map_metadata", "0"]

        if settings.isAppleCompatible {
            if video.codecName == "hevc" {
                arguments += [
                    "-bsf:v", "hevc_metadata=aud=insert",
                    "-tag:v:0", FFmpegPlanSupport.appleTag(forCopiedHEVC: video),
                ]
            }
            FFmpegPlanSupport.appendAudioTags(
                sourceStreams: audio,
                encoding: settings.audioEncoding,
                to: &arguments,
            )
        }

        arguments += ["-movflags", "+faststart", output.path]
        return FFmpegExecutionPlan(
            ffmpegArguments: arguments,
            subtitleExtractions: FFmpegPlanSupport.bitmapSubtitleExtractions(
                in: probe,
                handling: settings.subtitleHandling,
                input: input
            )
        )
    }
}
