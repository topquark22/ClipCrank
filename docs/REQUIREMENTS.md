# Requirements

## Overview

`clipcrank` is a shell wrapper around `ffmpeg` and `ffprobe` that provides simpler, more intuitive commands for common video operations.

The script is intended to be:
- simple,
- practical,
- portable across environments where the required FFmpeg tools are available,
- and robust enough to handle old or awkward media formats when `ffmpeg` can decode them.

The current implementation supports H.264/AAC MP4 re-encoding, video and audio clipping, JPEG frame capture, metadata inspection and editing for MP4 and MP3 output, frame-rate control, audio addition or replacement, still-image plus audio video creation, MP3 audio extraction, audio removal, container remuxing, and safe overwrite handling.

Operations must normally be selected explicitly. `--start` or `--end` may select clip creation directly, with re-encoding as the default behavior. Running the script with an input file but no operation or clip boundary shall print usage information rather than implicitly re-encoding the file.

## Functional Requirements

### 1. Operation Selection

The script shall support the following operations:

- `--reencode` to create standardized H.264/AAC MP4 output from video input, standardized MP3 output from audio-only input, or JPEG output from still-image input,
- `--add-audio` to add or replace audio using video or still-image visual input,
- `--extract-audio` to extract the first audio stream as MP3,
- `--remove-audio` to create H.264 MP4 output without an audio stream,
- `--remux` to change the media container without re-encoding streams,
- `--add-thumbnail` to add an attached thumbnail to MP4 video output,
- `--show-metadata` to display stored input metadata tags and exit,
- `--frame TIME` to capture one or more JPEG still frames.

The planned `--info` operation shall provide concise technical media information without changing the file.

Only one operation may be selected per invocation.

`--start` or `--end` without another operation shall select clip creation. Video input shall re-encode to standardized H.264/AAC MP4 by default. Audio-only input shall be trimmed and encoded as MP3.

`--copy-stream` shall be available as an explicit clipping option to request stream copying instead of re-encoding.

When one or more metadata-editing options are supplied without another primary operation or clip boundary, the metadata options shall select a standalone metadata-editing operation. Standalone metadata editing shall currently be supported for MP3 input and output.

If no operation, clip boundary, or standalone metadata edit is selected, the script shall print a usage message and exit non-zero.

### 2. Input Handling

The script shall:

- accept one required input path argument,
- accept one optional output path argument when the selected operation permits output,
- accept a separate required audio input path for `--add-audio`,
- require an explicit output path for `--remove-audio`, `--remux`, and `--add-thumbnail`,
- derive an output path when no explicit output path is provided and the selected operation permits default naming,
- reject execution when the wrong number of arguments is provided,
- reject execution when an input file does not exist,
- reject execution when an input path is not a regular file,
- reject execution when an input file is not readable,
- reject execution when input and output paths are the same.

For `--add-audio`, the visual input shall be classified using `ffprobe` rather than by filename extension. A single-frame visual input shall be treated as a still image; visual input containing multiple frames shall be treated as video. Input that cannot be classified as either a supported still image or video shall be rejected.

For `--remove-audio`, both the input path and output path shall be required. The operation shall not derive a default output filename.

For `--remux`, both the input path and output path shall be required. The output path shall include a filename extension so that FFmpeg can determine the requested target container.

For `--add-thumbnail`, both the input path and output path shall be required. When `--image IMAGE` is supplied, the image path shall refer to a readable regular file that the installed FFmpeg build can decode as a still image.

The planned `--info` operation shall accept exactly one input file and no output path.

### 3. Output Naming

For video re-encoding, when no explicit output path is given, the script shall:

- replace the input file extension with `.mp4`, if an extension exists,
- otherwise append `.mp4` to the input path.

For audio-only `--reencode`, when no explicit output path is given, the script shall:

- replace the input file extension with `.mp3`, if an extension exists,
- otherwise append `.mp3` to the input path,
- require an explicit output path when the derived `.mp3` path would be identical to the input path.

Explicit audio-only `--reencode` output paths shall use the `.mp3` extension.

For still-image `--reencode`, an explicit `.jpg` or `.jpeg` output shall select JPEG output. For WebP input, including a still image named with a `.webp` extension, the default output name shall replace the input extension with `.jpg` or append `.jpg` if no extension exists. An explicit `.mp4` output shall retain video re-encoding behavior. The input file shall not be overwritten, even with `--force`.

For stream-copy video clipping, the same derived `.mp4` output naming rule shall apply when no explicit output path is given.

For audio-only clipping, output shall use the `.mp3` extension. If deriving the default `.mp3` output path would produce the same path as the input, an explicit output path shall be required.

For `--add-audio` with video input, the default output path shall be derived from the video input path.

For `--add-audio` with still-image input, the default output basename shall be derived from the audio input filename with an `.mp4` extension.

For `--extract-audio`, when no explicit output path is given, the script shall replace the input extension with `.mp3`, or append `.mp3` if the input has no extension.

Explicit `--extract-audio` output paths shall use the `.mp3` extension.

For `--remove-audio`, an explicit `.mp4` output path shall be mandatory. No default output path shall be generated.

For `--remux`, an explicit output path with a filename extension shall be mandatory. The extension shall determine the requested target container. No default output path shall be generated.

For `--add-thumbnail`, an explicit `.mp4` output path shall be mandatory. No default output path shall be generated.

For single-frame capture, when no explicit output path is given, the script shall append a normalized timestamp to the input base name and use a `.jpg` extension.

Frame timestamps used in filenames shall:

- zero-pad supplied hour, minute, and second fields as needed,
- normalize seconds values greater than 59 into minutes and seconds,
- include hours only when required by the supplied timestamp or by a multi-frame sequence that crosses an hour boundary,
- include milliseconds only when milliseconds are supplied or required by the frame interval,
- remain sortable in chronological order within a generated sequence.

The script shall write media output to a temporary output path before moving the completed file into place.

Temporary video output shall preserve a `.mp4` suffix so that `ffmpeg` can infer or accept the MP4 container correctly. Temporary extracted-audio output shall preserve a `.mp3` suffix. Temporary remux output shall preserve the requested target filename extension.

### 4. Overwrite Behavior

The script shall refuse to overwrite existing output files by default.

The script shall support `-f` and `--force` to allow existing output files to be replaced.

For multi-frame capture without `--force`, all target filenames shall be checked before capture begins. If any target already exists, no frames shall be created.

With `--force`, an existing final output shall be replaced only after the new temporary output has been created successfully.

### 5. Re-encoding Behavior

When `--reencode` is selected, the script shall classify the input as video, audio-only, or still-image input using `ffprobe` and the requested output format.

For video input, or when video clipping is requested without `--copy-stream`, the script shall invoke `ffmpeg` to:

- read the input media file,
- include the first ordinary video stream,
- include audio streams when audio exists,
- tolerate missing audio streams,
- omit subtitle streams,
- omit data streams,
- generate timestamps when needed,
- write MP4 output,
- move the completed temporary file into place only after successful conversion.

For audio-only input, `--reencode` shall:

- require at least one usable audio stream and no ordinary video stream,
- treat attached-picture streams as cover art rather than ordinary video,
- use the first audio stream,
- omit subtitle and data streams,
- encode the audio as MP3,
- write `.mp3` output,
- preserve descriptive metadata by default,
- honor `--preserve-metadata`, `--clear-metadata`, and explicit metadata-editing options using the same precedence rules as other MP3-producing operations,
- preserve embedded cover art when the target MP3 container and local FFmpeg build support it,
- otherwise print a warning if embedded cover art must be dropped,
- move the completed temporary file into place only after successful conversion.

Audio-only `--reencode` shall accept any input audio format that the installed FFmpeg build can decode, including formats such as M4A, WAV, FLAC, Ogg Vorbis, and MP3. This requirement does not imply arbitrary output codec selection: audio-only `--reencode` output shall currently be MP3.

For still-image JPEG re-encoding, the script shall:

- require a single decoded visual frame and no audio stream,
- classify the image from content rather than requiring a particular filename extension,
- encode one standard 8-bit 4:2:0 JPEG with the original image dimensions,
- honor `--jpeg-quality` with the same range and default as frame capture,
- omit descriptive metadata and reject clipping, frame-rate, and metadata-editing options,
- write temporary output and replace the final output only after a successful encode.

JPEG output does not support an alpha channel.

### 6. Video Encoding

The script shall encode re-encoded video as H.264.

The script shall select an available H.264 encoder at runtime rather than assuming a single encoder is always present.

The current preferred encoder order is:

1. `libx264`
2. `libopenh264`
3. `h264_nvenc`
4. `h264_qsv`
5. `h264_amf`
6. `h264_mf`
7. `h264_d3d12va`
8. `h264_vulkan`
9. `h264_videotoolbox`

The script shall fail with a clear error message if no supported H.264 encoder is available.

The script shall normalize output to `yuv420p`.

The script shall scale output dimensions to even-numbered width and height values.

The script shall use `+faststart` for MP4 output.

### 7. Audio Encoding

The script shall encode audio as AAC when audio is present in standardized MP4 output.

The script shall verify that an AAC encoder is available in the local `ffmpeg` environment before attempting re-encoding or `--add-audio` output.

The script shall fail with a clear error message if no AAC encoder is available.

For `--extract-audio`, audio-only clipping, and audio-only `--reencode`, the script shall select an available MP3 encoder from supported local FFmpeg encoders and encode MP3 output at 192 kb/s.

The current MP3 encoder preference is:

1. `libmp3lame`
2. `libshine`
3. `mp3_mf`

The script shall fail with a clear error message if no supported MP3 encoder is available.

### 8. Add Audio

The script shall support:

```text
--add-audio VISUAL AUDIO [OUTPUT]
```

When `VISUAL` is video, the supplied audio shall replace or provide the output audio stream.

When `VISUAL` is a still image, the image shall be repeated for the duration of the supplied audio and combined with the audio to create H.264/AAC MP4 output.

Still-image input shall not be restricted by filename extension. Any still-image format that the installed FFmpeg build can decode may be used.

The script shall classify still-image versus video input from decoded media content using `ffprobe`.

The script shall decode the still image once and repeat the decoded frame using a generic video filter rather than repeatedly looping the compressed input or depending on an image-format-specific looping option.

For still-image input the script shall encode the supplied first audio stream
once as AAC in a temporary MP4 container, measure the finalized audio stream's
duration, and calculate the finite output frame count by rounding up to the
next video frame boundary. It shall copy the complete prepared AAC stream to
the final MP4 without a second audio encode or truncation. The video duration
shall differ from the prepared audio duration by no more than one output
frame (subject to container timestamp rounding). At least one frame shall
be created for a nonempty audio stream, even when audio is shorter than a
video frame. Temporary audio shall be removed on completion or failure.

`--add-audio` shall not accept `--start` or `--end`.

`--add-audio` with still-image input shall not accept `--preserve-metadata`.

### 9. Extract Audio

The script shall support:

```text
--extract-audio INPUT [OUTPUT]
```

The operation shall extract the first audio stream from the input and encode it as MP3.

The operation shall omit video, subtitle, and data streams.

If the input does not contain a usable audio stream, the operation shall print an informational message, create no output file, and exit successfully.

`--extract-audio` shall not accept clipping or frame-rate options.

`--extract-audio` shall accept metadata-editing options. When metadata options are supplied, the operation shall extract and encode the first audio stream as MP3 and shall write the requested metadata to the resulting MP3 in the same output operation.

By default, metadata that FFmpeg can map from the source input shall be preserved in extracted MP3 output. `--clear-metadata` shall suppress inherited metadata. Explicit metadata options shall be applied after inherited or cleared metadata and shall take precedence over any inherited field with the same key.

Attached pictures or other video streams from the source shall not be copied into `--extract-audio` MP3 output unless a future requirement explicitly adds that behavior.

### 10. Remove Audio

The script shall support:

```text
--remove-audio INPUT OUTPUT
```

Both input and output paths shall be mandatory.

The operation shall omit all audio streams from the output rather than muting them.

The output shall contain the first video stream encoded as H.264 in an MP4 container.

The operation shall omit subtitle and data streams.

`--remove-audio` shall not accept clipping, frame-rate, or metadata options.

### 11. Frame Rate

The script shall support `--fps N` to convert output video to an explicit frame rate.

The script shall support `--cfr` to force constant-frame-rate output while allowing `ffmpeg` to determine the rate.

`--fps` and `--cfr` shall not be accepted together.

Frame-rate options shall not be accepted with frame-capture operations.

### 12. Media Clipping

The script shall support `--start TIME` and `--end TIME` for both video and audio-only input.

For video input, clipping shall re-encode to standardized H.264/AAC MP4 by default. The explicit `--reencode` form shall remain valid but shall not be required.

For audio-only input, clipping shall encode the selected audio range as MP3 using the normal MP3 encoder-selection behavior. Video output shall not be created for audio-only input.

Accepted timestamps shall use:

```text
[[h:]m:]s[.ms]
```

The script shall:

- default `--start` to the beginning of the input when omitted,
- default `--end` to the end of the input when omitted,
- accept seconds-only, minutes-and-seconds, and hours-minutes-seconds forms,
- accept up to three decimal digits of milliseconds,
- require `--end` to be later than `--start` when both are supplied,
- reject invalid minute or second fields,
- reject clipping options when frame capture is selected.

For audio-only clipping:

- the input shall contain at least one audio stream and no video stream,
- the first audio stream shall be used,
- output shall be encoded as MP3,
- `--start` shall trim audio before the requested timestamp,
- `--end` shall trim audio after the requested timestamp,
- when both are supplied, only the requested interval shall be retained,
- the same timestamp syntax and bounds validation used for video clipping shall apply,
- clipping timestamps shall be interpreted against the input media duration,
- an explicit output path shall be required when the default `.mp3` path would be identical to the input path,
- metadata-editing options shall be accepted,
- existing descriptive metadata shall be preserved by default,
- `--clear-metadata` shall remove inherited metadata before explicitly supplied metadata is applied,
- explicitly supplied metadata shall take precedence over inherited metadata with the same key,
- an attached-picture stream shall not cause an MP3 to be classified as ordinary video,
- attached cover art shall be dropped when audio-only clipping is performed, and the script shall print a warning when this occurs.

The script shall support `--copy-stream` only for video clipping and only in combination with `--start` or `--end`.

`--copy-stream` shall not be accepted with `--reencode` or another primary operation.

When `--copy-stream` is used, the script shall use `ffprobe` to verify that:

- the first video stream uses H.264,
- every audio stream, if present, uses AAC.

H.264 video with no audio stream shall be eligible for stream-copy clipping.

If the input is eligible, `--copy-stream` shall create MP4 output by copying the existing video and audio streams without re-encoding.

If the input is not eligible, `--copy-stream` shall fail clearly and shall not silently fall back to re-encoding.

`--copy-stream` clipping shall not accept frame-rate or metadata-editing options.

When `--copy-stream` clipping includes `--start`, the script shall use `ffprobe` to determine the preceding usable video keyframe and shall print the requested timestamp and actual keyframe timestamp before creating output. If they differ, the script shall also print the difference.

No confirmation prompt shall be used for keyframe adjustment because stream copying has been explicitly requested by the user.

Stream-copy clipping is constrained by existing keyframes and is not required to be frame-exact at the requested start timestamp. Default clipping remains available when exact transcoded clipping or codec normalization is required.

Clip timestamps are not required to be incorporated automatically into the default output filename.

Audio-only clipping shall preserve the normal overwrite protection and temporary-output behavior used by other output-producing operations.

### 13. JPEG Frame Capture

The script shall support capture of a single JPEG frame using:

```text
--frame TIME
```

The script shall support capture of multiple JPEG frames using:

```text
--frame START --interval TIME --count N
```

For multi-frame capture:

- `--interval` and `--count` shall require each other,
- the interval shall be greater than zero,
- the count shall be a positive integer,
- generated filenames shall include normalized timestamps,
- if any generated timestamp reaches hour 1 or later, all filenames in the sequence shall include an hour field.

The script shall support `--jpeg-quality N`, with values from 1 through 100.

JPEG quality shall default to 90 when not specified.

`--jpeg-quality` shall require frame-capture mode or still-image JPEG re-encoding.

Frame capture shall not be accepted with clipping, frame-rate, or metadata-editing options.

### 14. Metadata

The script shall support display of stored metadata tags using:

```text
--show-metadata INPUT
```

Metadata inspection shall use `ffprobe`, shall not create output, and shall not accept output-modifying options.

`--show-metadata` shall remain semantically limited to stored descriptive metadata tags. Technical media properties such as codec, resolution, frame rate, duration, and bitrate shall belong to `--info` rather than `--show-metadata`.

The script shall support the following metadata controls for MP4 and MP3 output:

- `--metadata KEY=VALUE`, repeatable for arbitrary metadata fields,
- `--title TEXT`,
- `--artist TEXT`,
- `--album TEXT`,
- `--date TEXT`,
- `--comment TEXT`,
- `--preserve-metadata`,
- `--clear-metadata`.

`--preserve-metadata` and `--clear-metadata` shall not be accepted together.

When metadata-editing options are supplied without another primary operation or clip boundary, the script shall perform a standalone MP3 metadata update:

```text
clipcrank [METADATA OPTIONS] INPUT.mp3 OUTPUT.mp3
```

For standalone MP3 metadata editing:

- both input and output shall use the `.mp3` extension,
- an explicit output path shall be required,
- input and output paths shall be different,
- normal output-exists protection and `--force` behavior shall apply,
- the MP3 audio stream shall be copied without re-encoding,
- existing metadata shall be preserved by default,
- `--preserve-metadata` shall explicitly request the same preservation behavior,
- `--clear-metadata` shall remove inherited metadata,
- explicitly supplied metadata shall be applied after inherited or cleared metadata and shall take precedence over any existing field with the same key,
- embedded cover art shall be preserved during metadata-only editing,
- temporary-output and atomic replacement behavior shall match other output-producing operations.

Metadata-editing options shall also be accepted with:

- `--extract-audio`,
- audio-only clipping selected by `--start`, `--end`, or both,
- audio-only `--reencode`,
- existing MP4 re-encoding operations that already support metadata editing.

For `--extract-audio`, audio-only clipping, and audio-only `--reencode`, metadata shall be written as part of the MP3-producing FFmpeg operation rather than by a second re-encoding pass.

Metadata options shall not be accepted with frame capture, `--remove-audio`, `--remux`, or `--copy-stream` clipping.

### 15. Media Information

The planned `--info` operation shall support:

```text
--info INPUT
```

`--info` shall be a read-only inspection operation and shall not create or modify any output file.

`--info` shall use `ffprobe` to report concise, human-readable technical media information, including where applicable:

- container format,
- duration,
- overall bitrate,
- video codec,
- resolution,
- frame rate,
- pixel format,
- video bitrate,
- audio codec,
- sample rate,
- channel count,
- audio bitrate.

Information shall be grouped into logical sections such as File or Container, Video, and Audio.

Sections that do not apply to the input shall be omitted or clearly reported as absent. Audio-only input shall not require a Video section, and video without audio shall clearly indicate that no audio stream is present.

`--info` shall accept exactly one input file, shall not accept an output path, and shall not accept output-modifying options.

`--info` shall not replace or duplicate `--show-metadata`; the two operations shall remain distinct, with `--info` reporting technical media properties and `--show-metadata` reporting stored metadata tags.

### 16. Dependency Handling

The script shall require `ffmpeg` to be installed and available on `PATH` for media-writing operations.

The script shall require `ffprobe` to be installed and available on `PATH` for metadata inspection, planned `--info` media inspection, `--add-audio` visual-input classification, `--copy-stream` codec validation, stream-copy keyframe inspection, and `--add-thumbnail` thumbnail detection and frame selection.

The script shall fail clearly when a required executable is unavailable.

Because FFmpeg builds differ by platform and distribution, the script shall adapt to the encoders and decoders exposed by the local FFmpeg installation.

### 17. Messaging and Exit Behavior

The script shall:

- print a usage message for invalid invocation,
- print clear error messages to standard error,
- print the selected video or audio encoder when applicable,
- print created output paths after successful operations,
- exit non-zero on failure,
- exit zero on success.

### 18. Remux

The script shall support:

```text
--remux INPUT OUTPUT
```

Both input and output paths shall be mandatory.

The operation shall copy all input streams with FFmpeg stream copying rather than re-encoding them.

The operation shall use the output filename extension to select the target container.

The operation shall not silently fall back to transcoding. If the target container cannot accept one or more input streams, the remux operation shall fail without creating the final output file.

`--remux` shall not select or require H.264, AAC, or MP3 encoders.

`--remux` shall not accept clipping, frame-rate, or metadata-editing options.

The operation shall preserve normal overwrite protection and temporary-output cleanup behavior.

### 19. Add Thumbnail

The script shall support:

```text
--add-thumbnail INPUT OUTPUT
--add-thumbnail --frame TIMESTAMP INPUT OUTPUT
--add-thumbnail --image IMAGE INPUT OUTPUT
```

`--add-thumbnail INPUT OUTPUT` shall be equivalent to:

```text
--add-thumbnail --frame 0 INPUT OUTPUT
```

When `--frame TIMESTAMP` is supplied with `--add-thumbnail`, the script shall capture a still frame from the input video at the requested timestamp and embed it as an attached thumbnail.

When `--image IMAGE` is supplied, the script shall use the supplied still image as the attached thumbnail instead of extracting a frame from the video.

Within `--add-thumbnail`, `--frame` shall act as a modifier of the thumbnail operation rather than as the standalone JPEG frame-capture operation.

`--frame` and `--image` shall not be accepted together with `--add-thumbnail`.

Thumbnail frame timestamps shall use the existing `[[h:]m:]s[.ms]` syntax and shall be validated against the input duration. A timestamp at or beyond the end of the video shall be rejected.

The operation shall use FFmpeg attached-picture or cover-art semantics.

The ordinary input video and audio streams shall be copied without re-encoding.

A thumbnail extracted using `--frame` shall retain the video's frame dimensions and aspect ratio.

A user-supplied thumbnail shall retain its original dimensions and aspect ratio where supported. The script shall not automatically crop or resize it.

The thumbnail image itself may be converted or re-encoded when required for MP4 container compatibility. Such conversion shall not re-encode the ordinary video or audio streams.

If the input already contains an attached thumbnail, `--add-thumbnail` shall fail unless `--replace` is supplied.

`--replace` shall be accepted only with `--add-thumbnail`.

With `--replace`, an existing attached thumbnail shall be removed and replaced by the new thumbnail.

If `--replace` is supplied and the input does not already contain a thumbnail, the operation shall add the new thumbnail normally rather than fail.

`--replace` shall be distinct from `--force`: `--replace` permits replacement of an embedded thumbnail, while `--force` permits replacement of an existing output file.

Whether a media player, file manager, or operating system displays an embedded attached picture as the video's thumbnail is outside the script's control.

### 20. Cleanup Behavior

The script shall remove partial temporary output files when an operation fails or is interrupted.

The script shall avoid leaving incomplete output in the final destination path.

## Non-Functional Requirements

### 1. Simplicity

The project should remain easy to read and maintain.

The implementation should remain a single flat shell script unless a clear reason emerges to increase structure.

ClipCrank should expose common user intentions rather than merely reproducing raw `ffmpeg` command-line syntax under different option names.

### 2. Practical Portability

The script should work across different environments where shell execution and the required FFmpeg tools are available.

Behavior shall not depend on the presence of a single specific H.264 or MP3 encoder implementation.

Tests that invoke native Windows FFmpeg tools under Cygwin shall avoid POSIX absolute paths where native Windows executables cannot resolve them.

### 3. Conservative Output Compatibility

Standard re-encoded output should be broadly playable in common software and devices.

To support this, the script should:
- use MP4 output,
- use H.264 video,
- use AAC audio,
- use `yuv420p`,
- use `+faststart`.

Extracted and re-encoded audio-only output should use MP3 for broad compatibility.

Audio-removed video should use H.264 MP4 without an audio stream.

### 4. Safety

The script should avoid accidental overwrites by default.

The script should avoid leaving broken partial output files behind.

## Current Known Limitations

The script does not currently aim to:

- preserve subtitle streams,
- preserve data streams,
- preserve chapter information,
- provide configurable video quality settings,
- provide configurable extracted-audio or audio-reencode output format,
- provide batch conversion as a built-in operation,
- provide recursive directory traversal,
- provide a `--verbose` or `--quiet` mode,
- guarantee identical output across different `ffmpeg` builds,
- guarantee support for every possible codec, still-image format, or damaged media file.

Hardware-backed encoders may be detected by `ffmpeg` but still fail at runtime depending on the local system configuration, drivers, or device availability.

## Testing Requirements

The project shall be tested using both:

1. manual media-based testing, and
2. automated smoke and fixture-based testing.

At minimum, testing should cover:

- operation-selection validation,
- standalone clip operation selection with `--start` or `--end`,
- audio-only clipping with `--start`,
- audio-only clipping with `--end`,
- audio-only clipping with both `--start` and `--end`,
- MP3 output verification for audio-only clipping,
- duration verification of audio-only clipping with `ffprobe`,
- millisecond timestamp handling for audio-only clipping,
- rejection of audio-only clipping timestamps beyond the input duration,
- explicit-output requirement when trimming an MP3 input would otherwise overwrite itself,
- normal overwrite and `--force` behavior for audio-only clipping,
- rejection of `--copy-stream` for audio-only clipping,
- default re-encoding of clips without requiring `--reencode`,
- H.264 verification of default clip output from non-H.264 input,
- `--copy-stream` requirement for a clip boundary,
- rejection of `--copy-stream` with `--reencode` or another operation,
- rejection of `--copy-stream` for non-H.264/AAC input,
- successful `--copy-stream` clipping of H.264/AAC input,
- preservation of H.264/AAC codecs in stream-copy clip output,
- reporting of the requested and usable keyframe start timestamps for `--copy-stream`,
- successful VP9-to-H.264 conversion of the committed Big Buck Bunny sample video,
- verification of the input and output video codecs with `ffprobe`,
- successful audio-only `--reencode` from at least one non-MP3 source format to MP3,
- audio-only `--reencode` from M4A to MP3,
- MP3 codec verification of audio-only `--reencode` output with `ffprobe`,
- default `.mp3` output naming for audio-only `--reencode`,
- explicit-output requirement when audio-only `--reencode` of an MP3 would otherwise overwrite itself,
- rejection of a non-`.mp3` output path for audio-only `--reencode`,
- normal output-exists and `--force` behavior for audio-only `--reencode`,
- preservation of descriptive metadata by default during audio-only `--reencode`,
- `--clear-metadata` and explicit metadata override behavior during audio-only `--reencode`,
- classification of audio-only input with embedded cover art as audio rather than video,
- preservation of embedded cover art during audio-only `--reencode` where supported, or a warning if it must be dropped,
- still-image plus audio creation using the committed Lenna and `bah.wav` fixtures,
- video plus replacement-audio creation using the committed video and audio fixtures,
- still-image detection that does not depend on a `.jpg` or `.png` filename extension,
- H.264/AAC verification of `--add-audio` output,
- default still-image output basename derivation from the audio input filename,
- extraction of MP3 audio from a generated video containing AAC audio,
- MP3 codec verification with `ffprobe`,
- default `.mp3` output naming,
- mandatory output handling for `--remove-audio`,
- H.264 verification of `--remove-audio` output,
- verification that `--remove-audio` output contains no audio stream,
- mandatory output handling for `--remux`,
- rejection of incompatible video or metadata options with `--remux`,
- successful remuxing to a different container,
- verification of the requested remux container with `ffprobe`,
- verification that remuxing preserves the input video and audio codecs,
- missing input handling,
- invalid input path handling,
- output-already-exists handling,
- force-overwrite parsing and behavior,
- timestamp validation,
- clipping across an hour boundary,
- frame filename normalization,
- multi-frame filename sorting across an hour boundary,
- metadata inspection,
- standalone MP3 metadata editing with `--title`, `--artist`, `--album`, `--date`, `--comment`, and arbitrary `--metadata KEY=VALUE`,
- preservation of unspecified MP3 metadata fields by default,
- clearing MP3 metadata with `--clear-metadata`,
- explicit `--preserve-metadata` behavior for MP3 metadata operations,
- verification that standalone MP3 metadata editing does not re-encode the audio stream,
- preservation of embedded cover art during standalone MP3 metadata editing using the committed `examples/with_image.mp3` fixture,
- explicit-output requirement for standalone MP3 metadata editing,
- normal output-exists and `--force` behavior for standalone MP3 metadata editing,
- `--extract-audio` combined with metadata-editing options,
- preservation of source metadata by default during `--extract-audio` where FFmpeg can map it,
- `--clear-metadata` combined with `--extract-audio`,
- audio-only clipping combined with metadata-editing options,
- preservation of existing MP3 metadata by default during audio-only clipping,
- `--clear-metadata` combined with audio-only clipping,
- precedence of explicitly supplied metadata over inherited metadata for extracted and trimmed MP3 output,
- warning and removal of embedded cover art during audio-only clipping,
- planned `--info` technical media inspection,
- encoder-detection behavior,
- default `--add-thumbnail` extraction from frame 0,
- `--add-thumbnail` extraction from an explicit frame timestamp,
- rejection of an `--add-thumbnail` frame timestamp at or beyond the input duration,
- successful `--add-thumbnail --image` using a supplied still image,
- preservation of a supplied thumbnail's dimensions and aspect ratio where supported,
- rejection of `--add-thumbnail` when a thumbnail already exists without `--replace`,
- replacement of an existing thumbnail with `--replace`,
- successful `--replace` when the input has no existing thumbnail,
- rejection of `--replace` outside `--add-thumbnail`,
- rejection of `--frame` and `--image` together with `--add-thumbnail`,
- mandatory output handling for `--add-thumbnail`,
- verification with `ffprobe` that thumbnail output contains an attached-picture stream,
- verification that `--add-thumbnail` preserves the ordinary video and audio codecs,
- cleanup of temporary output artifacts on failure.

The real-media codec tests shall tolerate CRLF line endings from native Windows `ffprobe` when run under Cygwin.

## Future Requirements Candidates

The project roadmap is maintained in `docs/ROADMAP.md`.

Potential future capabilities include:

- resizing and scaling,
- cropping and padding,
- rotation and flipping,
- audio normalization and volume adjustment,
- playback-speed changes,
- concatenation,
- GIF and animated-image creation,
- subtitle handling,
- text and image overlays,
- target-quality or target-size compression,
- additional output codecs and containers.