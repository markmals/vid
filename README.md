# vid

`vid` is a Swift command-line interface for converting and organizing video files with FFmpeg. It can remux media into MP4, apply Apple-compatible codec tags, encode video as HEVC, repair problematic video, and add external subtitles.

## Requirements

- `ffmpeg` and `ffprobe` must be installed and available on `PATH`.
- Building from source requires [Mise](https://mise.jdx.dev/); `mise install` provisions the pinned Swift toolchain.
- The Swift package supports macOS 13 or later and Linux.

## Install with Homebrew

```sh
brew install markmals/tap/vid
```

On macOS, Homebrew installs FFmpeg with `vid`. On Linux, the formula intentionally leaves FFmpeg unmanaged and uses the `ffmpeg` and `ffprobe` already on `PATH`, preserving custom builds with codecs such as H.264 and HEVC.

## Command overview

```text
vid convert
vid remux
vid encode
vid repair
vid subtitles add
vid subtitles add-matching
vid inspect
vid schema
```

| Command                      | Accepts files                   | Accepts directories | Purpose                                                                        |
| ---------------------------- | ------------------------------- | ------------------- | ------------------------------------------------------------------------------ |
| `vid convert`                | One file                        | Yes, recursively    | Convert a file or media library to Apple-compatible MP4                        |
| `vid remux`                  | Yes, one or more                | Yes                 | Repackage media as MP4 without re-encoding video, optionally for Apple players |
| `vid encode`                 | Yes, one or more                | Yes                 | Encode video as HEVC in an Apple-compatible MP4                                |
| `vid repair`                 | Yes, one or more                | Yes                 | Deinterlace and encode problematic video as H.264/AAC                          |
| `vid subtitles add`          | One video and one subtitle file | No                  | Add one external text subtitle track                                           |
| `vid subtitles add-matching` | Yes, one or more                | Yes                 | Add same-named subtitle files to multiple videos                               |
| `vid inspect`                | Yes, one or more                | Yes                 | Report the streams in media files without changing them                        |
| `vid schema`                 | No                              | No                  | Describe commands, arguments, effects, output, and error codes as JSON         |

`vid subtitles` is only a command group; use either `subtitles add` or `subtitles add-matching` beneath it.

## Using vid from scripts and agents

`vid` describes itself, so a script or coding agent can use it without prior knowledge:

1. **Discover.** `vid schema` lists every command with whether it changes files, every error code with its exit status, and the output conventions described in [Results, progress, and errors](#results-progress-and-errors).
2. **Inspect.** `vid schema remux` (or `vid schema subtitles add`) describes one command: its arguments, options with defaults and allowed values, the options that delete or replace files, whether it supports `--dry-run`, and an example of its output.
3. **Preview.** Add `--dry-run` to see which files a run would create, replace, and remove.
4. **Run.** Standard output carries one JSON result; on failure, standard error ends with a JSON error document.
5. **Verify.** `vid inspect <output>` reports the streams of the file a run produced.

```sh
vid schema remux
vid remux ~/Media/Movies --recursive --apple-compatible --replace --dry-run
vid remux ~/Media/Movies --recursive --apple-compatible --replace | jq -r '.items[].output'
vid inspect ~/Media/Movies --recursive
```

`vid` never prompts for input, so it is safe to run unattended. Destructive effects require an explicit flag on every command.

## Passing files and directories

Commands that accept `<paths>` can receive any mixture of files and directories:

```sh
vid remux movie.mkv episode.mkv
vid remux movie.mkv ~/Downloads/another-movie.mkv --apple-compatible
vid encode ~/Media/Incoming movie.mkv
```

`vid convert` instead accepts exactly one file or directory path. A directory is always searched recursively; its fixed input set is `avi`, `mkv`, `mov`, and `mp4`.

A directory is processed at its top level by default. Pass `--recursive` or `-r` to descend into subdirectories:

```sh
vid encode ~/Media/Incoming --recursive
```

When scanning directories, `vid` recognizes these extensions:

```text
3gp avi flv m2ts m4v mkv mov mp4 mpeg mpg mts ts webm wmv
```

An explicitly supplied file is ignored unless its extension is in that list. Duplicate paths are processed once, and batches run sequentially in deterministic path order. Before any file is processed, a batch is rejected with `CONFLICT` when two inputs would be written to the same output, or when an output would overwrite another input of the same batch. Processing stops at the first error; see [Results, progress, and errors](#results-progress-and-errors) for how a partial batch is reported.

## Output and source-file behavior

Source files are preserved by default. Every media command, including `vid convert`, deletes or replaces a source only when `--remove-source` or `--replace` is passed.

For a non-MP4 input, the output uses the same basename with an `.mp4` extension:

```text
Movie.mkv -> Movie.mp4
```

For an MP4 input, the source cannot also be the default output. A suffix identifies the operation:

```text
Movie.mp4 -> Movie.converted.mp4
Movie.mp4 -> Movie.remuxed.mp4
Movie.mp4 -> Movie.encoded.mp4
Movie.mp4 -> Movie.repaired.mp4
Movie.mp4 -> Movie.subtitled.mp4
```

Every media command supports these output options:

| Option                           | Behavior                                                                                                               |
| -------------------------------- | ---------------------------------------------------------------------------------------------------------------------- |
| `--output-directory <directory>` | Write outputs to an existing directory instead of beside each source                                                   |
| `--overwrite`                    | Replace an existing output or extracted subtitle sidecar                                                               |
| `--remove-source`                | Permanently remove the source only after a valid output has been committed                                             |
| `--replace`                      | Replace an MP4 input in place; for another container, create the corresponding MP4 and remove the source after success |
| `--dry-run`                      | Report the files a run would create, replace, and remove without running FFmpeg or changing any file                   |

`--replace` cannot be combined with `--output-directory`.

> The `--remove-source`, `--replace`, and `--remove-subtitle` options permanently delete files. None of these operations move files to the macOS Trash or a Linux desktop trash directory.

FFmpeg always writes to a hidden temporary file first. `vid` verifies that the temporary output is non-empty before moving it into place or removing a source file. Existing outputs are rejected unless `--overwrite` is present.

### Previewing a run

Add `--dry-run` to any media command to see its effects first:

```sh
vid convert ~/Media/Library --replace --dry-run
```

A dry run parses and validates every option, discovers inputs, probes each one with `ffprobe`, and applies the same destination, collision, and overwrite checks as a real run, so it fails with the same error a real run would raise before encoding. It never runs `ffmpeg`, creates temporary files, or deletes anything. It cannot predict failures that only happen while FFmpeg is encoding.

## Results, progress, and errors

Every command writes exactly one JSON document to standard output when it succeeds, and nothing else; only `--help`, `--version`, and `--generate-completion-script` print text instead. The document is indented when standard output is a terminal and a single line otherwise, so it can be piped straight into `jq`:

```sh
vid remux Movie.mkv | jq -r '.items[].output'
```

A media command reports one item per input, in processing order:

```json
{
  "dryRun" : false,
  "items" : [
    {
      "createdFiles" : ["/Media/Movie.mp4"],
      "input" : "/Media/Movie.mkv",
      "output" : "/Media/Movie.mp4",
      "removedFiles" : ["/Media/Movie.mkv"],
      "replacedFiles" : [],
      "status" : "completed"
    }
  ]
}
```

| Field           | Meaning                                                                                            |
| --------------- | -------------------------------------------------------------------------------------------------- |
| `dryRun`        | Whether the items describe planned changes from `--dry-run`                                        |
| `input`         | Absolute path of the source                                                                        |
| `status`        | `completed`, `planned` in a dry run, or `skipped` with a `reason` (for example from `--skip-hevc`) |
| `output`        | The main MP4; absent for a skipped input                                                           |
| `createdFiles`  | Files that did not exist before, including extracted subtitle sidecars                             |
| `replacedFiles` | Existing files whose contents were replaced, such as an MP4 replaced in place                      |
| `removedFiles`  | Files deleted, such as a source removed by `--remove-source` or `--replace`                        |

Progress goes to standard error: a redrawn bar on a terminal, or one `[n/total] path` line per input otherwise. FFmpeg's own output is limited to warnings and errors, also on standard error.

A failure exits with a nonzero status, and the last thing written to standard error is a JSON error document:

```json
{"error":{"code":"CONFLICT","details":{"path":"/Media/Movie.mp4"},"message":"Output already exists at '/Media/Movie.mp4'.","retryable":false,"suggestion":"Pass --overwrite to replace existing files."},"failedInput":"/Media/Movie.mkv","items":[],"remainingInputs":[]}
```

When a batch stops partway, `items` lists the inputs that already completed (their changes are committed), `failedInput` names the input that failed (its staged work was rolled back), and `remainingInputs` lists the inputs that were never attempted.

| Code                | Exit status | Meaning                                                                            |
| ------------------- | ----------- | ---------------------------------------------------------------------------------- |
| `INVALID_ARGUMENT`  | 64          | An argument is missing, malformed, or combined with an incompatible one            |
| `UNSUPPORTED_MEDIA` | 65          | ffprobe could not read the input as media, it lacks a required stream, or its Dolby Vision video cannot be re-encoded |
| `NOT_FOUND`         | 66          | An input path does not exist, or no supported media files matched it               |
| `TOOL_NOT_FOUND`    | 69          | `ffmpeg` or `ffprobe` is not installed or not on `PATH`                            |
| `INTERNAL`          | 70          | An unexpected failure inside `vid`                                                 |
| `CONFLICT`          | 73          | An output already exists, or two inputs would be written to the same output        |
| `IO_ERROR`          | 74          | A filesystem operation failed for another reason, such as a full disk              |
| `PERMISSION_DENIED` | 77          | The filesystem refused to read or write a path                                     |
| `TOOL_FAILED`       | 1           | `ffmpeg` exited unsuccessfully or produced an empty output                         |

Every error document has `code`, `message`, `retryable`, and `details`; `suggestion` appears when a corrective action is known. `vid schema` lists the same codes and exit statuses as JSON.

## Subtitle handling modes

The `remux` and `encode` commands expose `--subtitles` with one of three values:

| Value     | Text subtitles                   | Bitmap subtitles          |
| --------- | -------------------------------- | ------------------------- |
| `text`    | Convert to MP4 `mov_text` tracks | Omit                      |
| `extract` | Convert to MP4 `mov_text` tracks | Extract beside the output |
| `none`    | Omit                             | Omit                      |

Extracted bitmap subtitles use names such as:

```text
Movie_sub3.sup
Movie_sub4.sub
Movie_sub5.xsub
```

The number is the original FFmpeg stream index. PGS subtitles use `.sup`; DVD and DVB subtitles use `.sub`; XSUB subtitles use `.xsub`.

## `vid convert`

Converts one media file or recursively converts an `avi`, `mkv`, `mov`, or `mp4` directory tree to Apple-compatible MP4 files. Sources are kept unless `--replace` or `--remove-source` is passed; with either, each source is removed only after its output has been committed.

```sh
vid convert Movie.mkv
vid convert ~/Media/Library --replace
vid convert Movie.mkv --video-codec h264 --output-directory ~/Media/Converted
```

To replace every source and overwrite MP4 files left by an earlier run, as `vid convert` did before replacement became opt-in, pass both flags:

```sh
vid convert ~/Media/Library --replace --overwrite
```

`--video-codec` controls re-encoding when the existing video cannot be copied.
The default `h265` mode copies HEVC and encodes other video with `libx265`.
The `h264` mode copies H.264 and HEVC and encodes other video with `libx264`.
Both modes use CRF 18 and the `veryslow` encoder preset. Copied Dolby Vision video keeps its Dolby Vision metadata; see [Dolby Vision](#dolby-vision).

AAC and E-AC-3 audio are copied. Other mono and stereo audio is encoded as AAC
at 192 kb/s; audio with more than two channels is encoded as E-AC-3 at 640 kb/s.
One preferred text subtitle is embedded, remaining text subtitles become SRT
sidecars, and bitmap subtitles are extracted beside the output. Matching
external text subtitle files are included in the selection.

Options specific to `convert`:

| Option                             | Default | Behavior                                            |
| ---------------------------------- | ------- | --------------------------------------------------- |
| `--video-codec` (`h264` or `h265`) | `h265`  | Select the codec used when video must be re-encoded |

`convert` accepts the shared output options, but its discovery, audio, and subtitle policies are fixed. It does not accept `--recursive` (directories are always searched recursively) or `--subtitles`.

## `vid remux`

Repackages the primary video stream, all audio streams, and selected subtitles into a fast-start MP4. Video is always copied, along with any Dolby Vision metadata. Audio is copied by default but can be encoded as E-AC-3 or AAC.

```sh
vid remux Movie.mkv
vid remux Movie.mkv --subtitles none
vid remux Movie.mkv --subtitles extract --remove-source
vid remux ~/Media/Incoming --recursive --output-directory ~/Media/Remuxed
```

Options specific to `remux`:

| Option                                       | Default | Behavior                                                                      |
| -------------------------------------------- | ------- | ----------------------------------------------------------------------------- |
| `--subtitles` (`text`, `extract`, or `none`) | `text`  | Select subtitle handling                                                      |
| `--apple-compatible`                         | Off     | Apply the codec tags Apple players require; see [below](#apple-compatible-mp4) |
| `--audio-codec` (`copy`, `eac3`, or `aac`)   | `copy`  | Select audio handling                                                         |
| `--audio-bitrate <bitrate>`                  | `320k`  | Set bitrate when encoding audio                                               |

### Apple-compatible MP4

Pass `--apple-compatible` when a file should play in QuickTime Player, Photos, Apple TV, or iOS. A plain remux can produce an MP4 that other players accept but Apple software refuses or plays without video, because Apple software expects particular codec tags on HEVC and Dolby tracks. `--apple-compatible` performs the same repackaging (video is still never re-encoded) and then applies those tags:

| Stream                                  | What `--apple-compatible` changes                                          |
| --------------------------------------- | -------------------------------------------------------------------------- |
| HEVC video                              | Tags the track `hvc1` instead of `hev1` and inserts access-unit delimiters |
| Dolby Vision profile 5 HEVC video       | Tags the track `dvh1`, which Apple software requires for it                |
| Copied AC-3 audio                       | Tags the track `ac-3`                                                      |
| Copied E-AC-3 audio                     | Tags the track `ec-3`                                                      |
| Audio encoded with `--audio-codec eac3` | Tags the track `ec-3`                                                      |
| H.264 video, AAC audio                  | Nothing; Apple software already recognizes them                            |

```sh
vid remux Movie.mkv --apple-compatible
vid remux Movie.mkv --apple-compatible --subtitles extract
vid remux Movie.mp4 --apple-compatible --replace
vid remux ~/Media/Movies --recursive --apple-compatible --remove-source
```

Use `vid inspect` on the output to confirm the tags: the video stream's `codecTag` reads `hvc1` (`dvh1` for Dolby Vision profile 5) and Dolby audio streams read `ac-3` or `ec-3`.

### Dolby Vision

Every command that copies video (`convert`, `remux`, and `subtitles add`) keeps the stream's Dolby Vision configuration in the MP4 and tags profile 5 HEVC video `dvh1`. Profile 5, common on streaming WEB-DL releases, has no picture that can be shown without its Dolby Vision metadata: an MP4 that loses the metadata plays with pink and green colors.

An encoder drops Dolby Vision metadata, so `encode`, `repair`, and a `convert` that would re-encode refuse profile 5 video with an `UNSUPPORTED_MEDIA` error instead of writing an unwatchable file. Remux it instead. Profiles 7 and 8 have a base layer that plays on its own, so they can still be encoded, as HDR10 or SDR without Dolby Vision.

> `vid remux --apple-compatible` replaces the former `vid tag` command. To reproduce `vid tag` exactly, pass `--subtitles extract`, because `tag` extracted bitmap subtitles by default and plain `remux` keeps only text subtitles. An MP4 input is now written to `Movie.remuxed.mp4` rather than `Movie.tagged.mp4`.

## `vid encode`

Encodes the primary video stream with `libx265`, tags it as `hvc1`, and writes an Apple-compatible MP4. By default, audio is encoded as E-AC-3 at 320 kb/s, text subtitles become `mov_text`, and bitmap subtitles are extracted. Dolby Vision profile 5 video is refused; see [Dolby Vision](#dolby-vision).

```sh
vid encode Movie.mkv
vid encode Movie.mkv --preset slow --crf 20
vid encode Movie.mkv --audio-codec copy --subtitles text
vid encode ~/Media/Incoming --recursive --skip-hevc --remove-source
```

Options specific to `encode`:

| Option                                       | Default   | Behavior                                                                                          |
| -------------------------------------------- | --------- | ------------------------------------------------------------------------------------------------- |
| `--subtitles` (`extract`, `text`, or `none`) | `extract` | Select subtitle handling                                                                          |
| `--audio-codec` (`eac3`, `aac`, or `copy`)   | `eac3`    | Select audio handling                                                                             |
| `--audio-bitrate <bitrate>`                  | `320k`    | Set bitrate when encoding audio                                                                   |
| `--crf <0...51>`                             | `23`      | Set the libx265 constant rate factor; lower values retain more quality and produce larger files   |
| `--preset <preset>`                          | `medium`  | Set the libx265 encoding preset                                                                   |
| `--exclude-audio-language <code>`            | None      | Exclude audio tracks with an ISO 639 language code; repeat the option for multiple codes          |
| `--normalize-dispositions`                   | Off       | Clear existing defaults, then make the first audio track and first English subtitle track default |
| `--skip-hevc`                                | Off       | Skip files whose primary video stream is already HEVC                                             |

Exclude more than one audio language by repeating the option:

```sh
vid encode Movie.mkv \
  --exclude-audio-language rus \
  --exclude-audio-language jpn
```

## `vid repair`

Uses a fixed compatibility-oriented H.264/AAC profile for problematic or interlaced video:

- Primary video stream only
- First audio stream only
- `libx264`, CRF 18, `medium` preset
- `yadif` deinterlacing and `yuv420p` pixel format
- AAC audio at 192 kb/s
- No subtitle tracks
- MP4 fast start

Dolby Vision profile 5 video is refused; see [Dolby Vision](#dolby-vision).

```sh
vid repair Broken.mkv
vid repair ~/Media/Problematic --recursive --output-directory ~/Media/Repaired
vid repair Broken.mp4 --replace
```

## `vid subtitles add`

Adds one external text subtitle file to one video. This command accepts files, not directories.

```sh
vid subtitles add Movie.mp4 Movie.srt
vid subtitles add Movie.mp4 Movie.es.srt --language spa --title Spanish
vid subtitles add Movie.mp4 Movie.srt --replace --remove-subtitle
```

Options specific to `subtitles add`:

| Option              | Default | Behavior                                               |
| ------------------- | ------- | ------------------------------------------------------ |
| `--language <code>` | `eng`   | Set the added subtitle track's ISO 639 language code   |
| `--title <title>`   | `ENG`   | Set the added subtitle track's title                   |
| `--remove-subtitle` | Off     | Permanently remove the external subtitle after success |

Existing text subtitles are retained and converted to `mov_text`. Existing bitmap subtitles are extracted as sidecars.

## `vid subtitles add-matching`

Pairs each video with a subtitle in the same directory that has the same basename:

```text
Movie.mkv + Movie.srt
Series/S01E01.mkv + Series/S01E01.srt
```

It accepts individual video files, directories, or a mixture of both:

```sh
vid subtitles add-matching Movie.mkv
vid subtitles add-matching ~/Media/Incoming
vid subtitles add-matching ~/Media/TV --recursive --replace --remove-subtitle
```

Options specific to `subtitles add-matching`:

| Option                             | Default | Behavior                                                    |
| ---------------------------------- | ------- | ----------------------------------------------------------- |
| `--subtitle-extension <extension>` | `srt`   | Select the extension used to find same-named subtitle files |
| `--language <code>`                | `eng`   | Set each added subtitle track's language code               |
| `--title <title>`                  | `ENG`   | Set each added subtitle track's title                       |
| `--remove-subtitle`                | Off     | Permanently remove each matched subtitle after success      |

A missing matching subtitle is an error; it is not silently skipped. With `--remove-subtitle`, both subtitle commands check that each subtitle can be deleted before processing its video, so a permission problem stops the batch before that video's output is written.

## `vid inspect`

Probes each input with `ffprobe` and reports its duration and streams without changing anything. Use it to choose options before a run (for example, whether `--skip-hevc` or `--subtitles extract` matters) and to verify an output afterward.

```sh
vid inspect Movie.mkv
vid inspect ~/Media/Incoming --recursive
vid inspect "$(vid remux Movie.mkv --apple-compatible | jq -r '.items[0].output')"
```

```json
{
  "items" : [
    {
      "durationSeconds" : 5423.2,
      "input" : "/Media/Movie.mp4",
      "streams" : [
        { "codec" : "hevc", "codecTag" : "hvc1", "dispositions" : ["default"], "index" : 0, "type" : "video" },
        { "channels" : 6, "codec" : "eac3", "codecTag" : "ec-3", "dispositions" : ["default"], "index" : 1, "language" : "eng", "type" : "audio" },
        { "codec" : "mov_text", "codecTag" : "tx3g", "dispositions" : [], "index" : 2, "language" : "spa", "subtitleFormat" : "text", "title" : "Spanish", "type" : "subtitle" }
      ]
    }
  ]
}
```

`dispositions` lists the enabled flags among `default`, `forced`, `hearingImpaired`, and `attachedPicture`. `subtitleFormat` appears only on subtitle streams: `text` subtitles can be embedded in MP4, while `bitmap` subtitles can only be extracted. Fields that `ffprobe` does not report are omitted.

## Getting command help

The generated help and `vid schema` are the authoritative option references. Both come from the same argument definitions, so they always agree with what the parser accepts:

```sh
vid --help
vid convert --help
vid remux --help
vid encode --help
vid repair --help
vid subtitles --help
vid subtitles add --help
vid subtitles add-matching --help
vid inspect --help
vid schema --help
vid schema remux
```

## Build from source

Install the pinned toolchain, then build and run the executable locally:

```sh
mise install
mise run build:release
.build/release/vid --help
```

Common development commands are exposed as Mise tasks:

```sh
mise run build
mise run run -- --help
mise run test
mise run test:integration
mise run lint
mise run format
mise run docs
mise run docs:preview -- --target MediaConversion
```

The integration suite generates temporary synthetic media and exercises real
`ffmpeg` and `ffprobe` processes. It requires the runtime tools on `PATH` with
the MPEG-4, AAC, H.264 (`libx264`), and HEVC (`libx265`) encoders available.

Target-specific release tasks encode the product, target triple or Swift SDK, and scratch path:

```sh
mise run build:release:macos:arm64
mise run build:release:macos:x86_64
mise run build:release:linux:arm64
mise run build:release:linux:x86_64
```

The aggregate tasks also stage the resulting binaries:

```sh
mise run build:release:macos # staging/macos/vid
mise run build:release:linux # staging/linux-{aarch64,x86_64}/vid
mise run build:all           # all of the above
```

Cross-platform and universal builds require macOS. The Linux tasks install the matching Static Linux SDK when needed.

## Library products

The package exposes focused library products in addition to the `vid`
executable. A client target should depend on and import only the products whose
APIs it uses:

```swift
.target(
    name: "MyDaemon",
    dependencies: [
        .product(name: "MediaConversion", package: "vid"),
    ]
)
```

| Product            | Responsibility                                     | Internal package dependencies                  |
| ------------------ | -------------------------------------------------- | ---------------------------------------------- |
| `CommandExecution` | Replaceable subprocess capture and streaming       | None                                           |
| `FFmpeg`           | FFmpeg execution and progress parsing              | `CommandExecution`                             |
| `FFprobe`          | Typed media metadata and probing                   | `CommandExecution`                             |
| `MediaDiscovery`   | Path resolution and directory discovery            | None                                           |
| `MediaProcessing`  | Operation contracts, staging, rollback, and commit | `FFmpeg`, `FFprobe`                            |
| `MediaConversion`  | Recursive Apple-compatible conversion policy       | `FFprobe`, `MediaDiscovery`, `MediaProcessing` |
| `MediaEncoding`    | HEVC encoding plans                                | `FFprobe`, `MediaProcessing`                   |
| `MediaRemux`       | Container remux and Apple tagging plans            | `FFprobe`, `MediaProcessing`                   |
| `MediaRepair`      | H.264/AAC deinterlacing repair plans               | `FFprobe`, `MediaProcessing`                   |
| `MediaSubtitles`   | External subtitle embedding plans                  | `FFprobe`, `MediaProcessing`                   |

Each product has an independent DocC landing page under its source directory
with its contract, dependencies, and a standalone usage example. The feature
products author plans; `MediaProcessing` owns execution and filesystem safety.
Probe and FFmpeg execution can be replaced independently through
`MediaProbing` and `FFmpegRunning`.

Build every DocC archive with `mise run docs`. To validate one target while
iterating, run its task, for example `mise run docs:media-processing`. Preview
one target with `mise run docs:preview -- --target MediaProcessing`.
