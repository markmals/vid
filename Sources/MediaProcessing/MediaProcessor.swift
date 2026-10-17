import FFmpeg
import FFprobe
import Foundation

/// A concrete FFmpeg invocation and its staged subtitle sidecar work.
public struct FFmpegExecutionPlan: Sendable {
    /// The arguments to pass to the main `ffmpeg` invocation.
    public let ffmpegArguments: [String]
    /// Subtitle streams extracted or converted before the main output commits.
    public let subtitleExtractions: [SubtitleExtractionPlan]

    /// Creates a concrete media execution plan.
    public init(
        ffmpegArguments: [String],
        subtitleExtractions: [SubtitleExtractionPlan]
    ) {
        self.ffmpegArguments = ffmpegArguments
        self.subtitleExtractions = subtitleExtractions
    }
}

/// Runs a ``MediaOperationPlan`` against an input file, probing it, invoking
/// FFmpeg, extracting sidecar subtitles, and committing the output.
public struct MediaProcessor: Sendable {
    private let prober: any MediaProbing
    private let runner: any FFmpegRunning

    /// Creates a processor with independently replaceable probe and FFmpeg services.
    public init(
        prober: any MediaProbing = MediaProber(),
        runner: any FFmpegRunning = FFmpegRunner()
    ) {
        self.prober = prober
        self.runner = runner
    }

    /// Reports the file changes that processing one input would make, without
    /// making them.
    ///
    /// The preview probes the input, builds the plan, and applies the same
    /// destination and overwrite validation as
    /// ``process(_:outputPolicy:plan:probe:temporaryDirectoryRoot:progress:)``.
    /// It never runs FFmpeg, creates a temporary workspace, or modifies files.
    ///
    /// - Parameters:
    ///   - input: The source media file.
    ///   - outputPolicy: The destination and source-replacement behavior.
    ///   - plan: The operation that builds FFmpeg and subtitle extraction work.
    ///   - suppliedProbe: Probe metadata to use instead of invoking the prober.
    /// - Returns: The files processing would create, replace, and remove.
    /// - Throws: An error from probing, planning, or output validation.
    public func preview(
        _ input: URL,
        outputPolicy: OutputPolicy,
        plan: some MediaOperationPlan,
        probe suppliedProbe: MediaProbe? = nil,
    ) async throws -> MediaFileChanges {
        let probe = try await probe(input, suppliedProbe)
        let destination = outputPolicy.destination(
            for: input,
            outputFilenameSuffix: plan.outputFilenameSuffix
        )
        try outputPolicy.validate(destination: destination, for: input)
        let executionPlan = try plan.makeExecutionPlan(
            input: input,
            output: destination,
            probe: probe
        )
        let sidecars = executionPlan.subtitleExtractions.map { extraction in
            destination.deletingLastPathComponent()
                .appendingPathComponent(extraction.outputFilename)
        }
        for sidecar in sidecars {
            try outputPolicy.ensureCanWrite(sidecar)
        }
        return MediaFileChanges(
            source: input,
            output: destination,
            sidecars: sidecars,
            policy: outputPolicy
        )
    }

    /// Processes one input through a staged FFmpeg transaction.
    ///
    /// The method prints processing and creation messages to standard output.
    /// It commits the main output and extracted subtitle sidecars only after all
    /// FFmpeg work succeeds, and rolls staged work back after a failure.
    ///
    /// - Parameters:
    ///   - input: The source media file.
    ///   - outputPolicy: The destination and source-replacement behavior.
    ///   - plan: The operation that builds FFmpeg and subtitle extraction work.
    ///   - suppliedProbe: Probe metadata to use instead of invoking the prober.
    ///   - temporaryDirectoryRoot: The root under which the method creates its
    ///     isolated temporary workspace.
    ///   - progress: An asynchronous observer for completion fractions emitted
    ///     by the configured FFmpeg runner.
    /// - Returns: The files the committed operation created, replaced, and removed.
    /// - Throws: An error from probing, planning, staging, FFmpeg execution,
    ///   output validation, or transaction commit.
    public func process(
        _ input: URL,
        outputPolicy: OutputPolicy,
        plan: some MediaOperationPlan,
        probe suppliedProbe: MediaProbe? = nil,
        temporaryDirectoryRoot: URL = FileManager.default.temporaryDirectory,
        progress: @escaping @Sendable (_ fraction: Double) async -> Void = { _ in },
    ) async throws -> MediaFileChanges {
        print("Processing \(input.path)")
        let probe = try await probe(input, suppliedProbe)
        let output = try OutputTransaction(
            sourceURL: input,
            outputFilenameSuffix: plan.outputFilenameSuffix,
            policy: outputPolicy,
            temporaryDirectoryRoot: temporaryDirectoryRoot
        )
        var sidecars: [SidecarTransaction] = []
        let changes: MediaFileChanges
        do {
            let executionPlan = try plan.makeExecutionPlan(
                input: input,
                output: output.temporaryURL,
                probe: probe
            )
            sidecars = try executionPlan.subtitleExtractions.map { extraction in
                try SidecarTransaction(
                    extraction: extraction,
                    outputDirectory: output.finalURL.deletingLastPathComponent(),
                    temporaryDirectory: output.temporaryDirectoryURL,
                    policy: outputPolicy
                )
            }
            changes = MediaFileChanges(
                source: input,
                output: output.finalURL,
                sidecars: sidecars.map(\.finalURL),
                policy: outputPolicy
            )

            for sidecar in sidecars {
                try await extract(sidecar)
            }
            try await runner.run(
                arguments: executionPlan.ffmpegArguments,
                durationSeconds: probe.durationSeconds,
                onProgress: progress
            )
            for sidecar in sidecars {
                try sidecar.commit()
            }
            try output.commit()
        } catch {
            for sidecar in sidecars.reversed() {
                sidecar.rollback()
            }
            output.discardTemporaryOutput()
            throw error
        }

        print("Created \(output.finalURL.path)")
        for sidecar in sidecars {
            print("Extracted \(sidecar.finalURL.path)")
        }
        return changes
    }

    private func probe(_ input: URL, _ suppliedProbe: MediaProbe?) async throws -> MediaProbe {
        if let suppliedProbe {
            return suppliedProbe
        }
        return try await prober.probe(input)
    }

    private func extract(_ sidecar: SidecarTransaction) async throws {
        let extraction = sidecar.extraction
        var arguments = FFmpegPlanSupport.inputArguments(for: extraction.inputURL)
        arguments += [
            "-map", "0:\(extraction.stream.index)?",
            "-c:s", extraction.encoding.ffmpegCodecName,
            sidecar.temporaryURL.path,
        ]
        try await runner.run(arguments: arguments)
        try sidecar.ensureNonEmptyOutput()
    }
}
