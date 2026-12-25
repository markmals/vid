import FFprobe
import Foundation
import MediaProcessing

/// A media operation plan that re-encodes the video to H.264 and the first
/// audio stream to AAC, deinterlacing the picture to repair a damaged source.
public struct RepairPlan: MediaOperationPlan {
    /// The filename suffix (`repaired`) applied when the default output would
    /// collide with the source file.
    public let outputFilenameSuffix = "repaired"

    /// Creates a repair operation plan.
    public init() {}

    /// Builds the FFmpeg execution plan that repairs the source file.
    ///
    /// Only the video and first audio stream are kept; the video is re-encoded
    /// with `libx264` and a `yadif` deinterlacing filter, the audio is encoded
    /// to AAC, and all subtitles are discarded.
    ///
    /// - Parameters:
    ///   - input: The source media file to repair.
    ///   - output: The destination file path written by FFmpeg.
    ///   - probe: The probe describing the source streams.
    /// - Returns: The execution plan with the FFmpeg arguments and no bitmap
    ///   subtitles to extract.
    /// - Throws: `MediaProcessingError.noVideoStream(path:)` when `input` has no
    ///   video stream, or `MediaProcessingError.unencodableDolbyVision(path:profile:)`
    ///   when its video is profile 5 Dolby Vision.
    public func makeExecutionPlan(
        input: URL,
        output: URL,
        probe: MediaProbe,
    ) throws -> FFmpegExecutionPlan {
        let video = try FFmpegPlanSupport.requiredVideoStream(in: probe, input: input)
        try FFmpegPlanSupport.requireEncodableVideo(video, input: input)
        let firstAudio = Array(probe.audioStreams.prefix(1))

        var arguments = FFmpegPlanSupport.inputArguments(for: input)
        FFmpegPlanSupport.appendMaps(
            video: video,
            audio: firstAudio,
            subtitles: [],
            to: &arguments,
        )
        arguments += [
            "-c:v", "libx264",
            "-crf", "18",
            "-preset", "medium",
            "-vf", "yadif,format=yuv420p",
            "-c:a", "aac",
            "-b:a", "192k",
            "-sn",
            "-movflags", "+faststart",
            output.path,
        ]

        return FFmpegExecutionPlan(
            ffmpegArguments: arguments,
            subtitleExtractions: []
        )
    }
}
