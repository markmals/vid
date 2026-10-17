# ``MediaProcessing``

Compose probe metadata, FFmpeg plans, and staged filesystem commits.

An operation implements `MediaOperationPlan`. `MediaProcessor` probes the input, asks the operation for an `FFmpegExecutionPlan`, stages the main output and subtitle sidecars, and commits only non-empty results. Both a preview and a completed run return `MediaFileChanges`, which lists the files the operation creates, replaces, and removes.

```swift
import Foundation
import MediaProcessing

func process(
    _ input: URL,
    with plan: some MediaOperationPlan
) async throws -> MediaFileChanges {
    let policy = OutputPolicy(
        outputDirectory: nil,
        shouldOverwriteExistingOutput: false,
        shouldRemoveSource: false,
        shouldReplaceInput: false
    )
    let processor = MediaProcessor()
    let planned = try await processor.preview(input, outputPolicy: policy, plan: plan)
    guard planned.replacedFiles.isEmpty else {
        throw CancellationError()
    }
    return try await processor.process(input, outputPolicy: policy, plan: plan)
}
```

A preview runs ffprobe and the same destination and overwrite validation as a real run, but it never runs FFmpeg or touches the filesystem. Use `OutputPolicy/validateDistinctDestinations(for:outputFilenameSuffix:)` before a batch so that two inputs cannot claim the same output.

Probe and FFmpeg execution are independently replaceable through `MediaProbing` and `FFmpegRunning`. The module depends on the `FFprobe` and `FFmpeg` products; it does not define a codec policy.

## Topics

### Operation contracts

- ``MediaOperationPlan``
- ``FFmpegExecutionPlan``
- ``SubtitleExtractionPlan``
- ``SubtitleSidecarEncoding``

### Processing

- ``MediaProcessor``
- ``MediaFileChanges``
- ``OutputPolicy``
- ``OutputTransaction``
- ``MediaProcessingError``

### Plan building

- ``FFmpegPlanSupport``
- ``AudioEncoding``
- ``SubtitleHandling``
