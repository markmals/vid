# ``FFmpeg``

Execute authored FFmpeg argument arrays with replaceable process execution.

`FFmpegRunner` runs FFmpeg with or without `-progress` parsing. It limits FFmpeg's own logging to warnings and errors, which go to standard error. The module deliberately does not decide codecs, streams, output paths, or transaction behavior.

```swift
import FFmpeg

let runner = FFmpegRunner()
try await runner.run(arguments: [
    "-hide_banner", "-i", inputPath, "-c", "copy", outputPath,
])
```

Inject any `FFmpegRunning` implementation into higher-level processing code. `FFmpegRunner` itself accepts a `CommandRunning` implementation from the `CommandExecution` product.

## Topics

### Execution

- ``FFmpegRunning``
- ``FFmpegRunner``
