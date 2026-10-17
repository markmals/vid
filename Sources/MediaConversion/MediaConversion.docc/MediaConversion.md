# ``MediaConversion``

Convert files and recursive media-library inputs to Apple-compatible MP4 output.

The conversion policy copies already-compatible video, otherwise encodes H.264 or H.265, normalizes audio per stream, selects one text subtitle for embedding, and stages the remaining subtitles as sidecars.

```swift
import MediaConversion
import MediaProcessing

let converter = MediaConverter()
let policy = OutputPolicy(
    outputDirectory: nil,
    shouldOverwriteExistingOutput: false,
    shouldRemoveSource: false,
    shouldReplaceInput: true
)
for file in try converter.inputs(at: "~/Media/Incoming", outputPolicy: policy) {
    let planned = try await converter.preview(file, videoCodec: .h265, outputPolicy: policy)
    print("Will remove", planned.removedFiles)
    let changes = try await converter.convert(file, videoCodec: .h265, outputPolicy: policy)
    print("Created", changes.createdFiles)
}
```

`MediaConverter` discovers inputs and converts them one at a time, so the caller owns batch progress, ordering, and failure handling. For caller-owned discovery or transactions, create a `ConversionPlan` directly and pass it to `MediaProcessor`.

## Topics

### Conversion

- ``MediaConverter``
- ``ConversionPlan``
- ``ConversionVideoCodec``
- ``MediaConversionSettings``

### External subtitles

- ``ExternalSubtitle``
- ``ExternalSubtitleDiscovery``
- ``ConversionSubtitleRole``
