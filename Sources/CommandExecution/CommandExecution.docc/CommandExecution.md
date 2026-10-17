# ``CommandExecution``

Run external commands through small, replaceable capabilities.

`ToolRunner` locates executables through `PATH` or explicit overrides. Use `CommandOutputCapturing`, `CommandOutputStreaming`, or `CommandLineStreaming` when a consumer needs only one execution style; use `CommandRunning` when it needs all three.

```swift
import CommandExecution

let runner = ToolRunner()
let version = try await runner.captureOutput(
    of: "ffmpeg",
    arguments: ["-version"]
)
```

The module depends only on Swift Subprocess. It has no media-specific behavior. `ToolRunner` never writes to standard output: streamed tool output goes to standard error, so callers can reserve standard output for their own results. A missing executable throws `ExecutableNotFoundError`. A non-zero exit throws `CommandExecutionError`, which records the failed command line.

## Topics

### Capabilities

- ``CommandOutputCapturing``
- ``CommandOutputStreaming``
- ``CommandLineStreaming``
- ``CommandRunning``

### Implementation

- ``ToolRunner``
- ``CommandExecutionError``
- ``ExecutableNotFoundError``
