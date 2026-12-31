# ClipCrank

`clipcrank` is a command-line utility for video manipulation. The code is `bash` shell script, to run in a POSIX-compatible environment.

`clipcrank` can convert (re-encode) many kinds of video files into standardized MP4 output using `ffmpeg`. It can also create video or audio clips based on starting and/or ending timestamps, capture one or more JPEG still frames from a video, add or replace audio using either a video or still image as the visual source, extract audio to MP3, remove audio from video, add or replace an embedded video thumbnail, and change media containers without re-encoding.

`clipcrank` is a wrapper for `ffmpeg`, intended to simplify the invocation of common `ffmpeg` operations and provide a more intuitive command-line interface. It does not replace `ffmpeg`; instead, it handles the underlying invocation and options for common video conversion, clipping, frame-capture, metadata, audio, and remuxing tasks.

## Features

- Converts (re-encodes) video to H.264/AAC MP4
- Converts WebP and other still images to standard JPEG
- Creates video clips using optional start/end times, re-encoding to H.264/AAC by default
- Trims audio-only input using optional start/end times and encodes the result as MP3
- Captures single or multiple JPEG frames
- Adds or replaces audio on video input
- Creates H.264/AAC MP4 video from a still image plus audio
- Extracts audio from video to MP3
- Removes audio from video
- Adds or replaces an embedded video thumbnail or MP3 cover art
- Remuxes media to a different container without re-encoding
- Displays technical media information

## Requirements

- Bash in a POSIX-like shell environment
- `ffmpeg` and `ffprobe` installed and available on `PATH`

Linux and other POSIX-like systems can normally use their native Bash and FFmpeg packages.

Windows does not provide a native POSIX shell environment. To run ClipCrank on Windows, use a POSIX-compatible environment such as Cygwin. Native Windows builds of `ffmpeg` and `ffprobe` may be used from Cygwin and are the recommended configuration tested during ClipCrank development. See [INSTALL.md](./INSTALL.md) for installation instructions and important notes about Cygwin paths when using native Windows FFmpeg executables.

## Supported Input Video Formats

`clipcrank` does not maintain its own list of input formats. It relies on the locally installed `ffmpeg`, so it can accept any video container and codec combination that the local `ffmpeg` build can demux and decode.

Common supported video file formats include:

- MP4 / MPEG-4 (`.mp4`, `.m4v`)
- QuickTime (`.mov`)
- Matroska (`.mkv`)
- WebM (`.webm`)
- AVI (`.avi`)
- Flash Video (`.flv`, `.f4v`)
- MPEG Program Stream (`.mpg`, `.mpeg`, `.vob`)
- MPEG Transport Stream (`.ts`, `.m2ts`, `.mts`)
- Windows Media / ASF (`.wmv`, `.asf`)
- Ogg Video (`.ogv`, `.ogg`)
- 3GPP / 3GPP2 (`.3gp`, `.3g2`)
- Material Exchange Format (`.mxf`)
- NUT (`.nut`)
- General eXchange Format (`.gxf`)
- raw H.264 / AVC (`.h264`, `.264`)
- raw H.265 / HEVC (`.h265`, `.265`, `.hevc`)
- raw MPEG-1 / MPEG-2 video (`.m1v`, `.m2v`)
- raw MPEG-4 Part 2 video (`.m4v`)
- Motion JPEG (`.mjpg`, `.mjpeg`)
- AV1 bitstreams where supported by the installed `ffmpeg`

This list covers common video formats rather than imposing a whitelist. Less common and legacy formats may also work if `ffmpeg` can read and decode them.

To see the input formats enabled in your installed `ffmpeg` build, run:

```sh
ffmpeg -demuxers
```

or, for the combined list of input and output formats:

```sh
ffmpeg -formats
```

Actual codec support can vary between `ffmpeg` builds, so a recognized container is usable only when the streams inside it can also be decoded by the installed build.

## Usage

```sh
./clipcrank [OPTIONS] INPUT [OUTPUT]
```

An operation must be selected explicitly, except that `--start` or `--end` may directly select clip creation. Video clip creation re-encodes to H.264/AAC by default. Audio-only clip creation encodes the selected range as MP3. Otherwise, if no operation is specified, `clipcrank` prints its usage message and exits without processing the input.

The available operations currently are:

- `--join` — join compatible videos or audio, or normalize all inputs with `--reencode`
- `--reencode` — recode video as H.264/AAC MP4, audio as MP3, or still images as JPEG
- `--add-audio` — add or replace audio using a video or still image as input
- `--extract-audio` — extract the first audio stream as MP3
- `--remove-audio` — remove the audio stream and create H.264 MP4 output
- `--remux` — change the media container without re-encoding streams
- `--add-thumbnail` — add or replace an MP4 video thumbnail or MP3 cover art
- `--info` — display technical media information and exit
- `--show-metadata` — display metadata and exit
- `--frame TIME` — capture one or more JPEG frames

Only one operation may be selected at a time.

### Joining videos and audio

```sh
./clipcrank --join first.mp4 second.mp4 joined.mp4
./clipcrank --join --reencode first.mov second.webm joined.mp4
```

Supply at least two input videos followed by an explicit `.mp4` output.
Inputs are joined in argument order. Without `--reencode`, ClipCrank checks
stream order, codecs, codec initialization data, dimensions, pixel formats,
frame rates, time bases, and audio parameters before copying streams. Incompatible
inputs fail with a message requiring `--reencode`; matching codec names alone
are insufficient. Compatible streams must also be supported by MP4.

With `--join --reencode`, every input is encoded to H.264 with AAC audio.
The first ordinary video stream and first audio stream are selected from each
input. Output uses the first video's dimensions (rounded down to even numbers)
and frame rate; `--fps N` overrides the rate. Videos are scaled to fit with
padding and square pixels. Audio is normalized to stereo 48 kHz and padded or
trimmed to each video's duration. When some inputs lack audio, those segments
receive silence; if all inputs lack audio, output has no audio track.
Subtitles, additional streams, thumbnails, and input metadata are omitted in
this mode. Joining cannot be combined with clipping, other operations, or
metadata options. Existing output requires `--force`; inputs cannot be overwritten.

For audio-only inputs, use an explicit `.mp3` output:

```sh
./clipcrank --join first.mp3 second.mp3 joined.mp3
./clipcrank --join --reencode first.mp3 second.mp3 joined.mp3
```

Compatible MP3 audio is copied without re-encoding, including any existing
encoder padding in its frames. Different sample rates,
channel layouts, or other decoding parameters require `--reencode`. Audio
re-encoding accepts any audio-only input supported by FFmpeg, normalizes it to
stereo 48 kHz, then encodes the combined audio to MP3 at 192 kb/s. Encoding once
after joining avoids adding encoder padding between segments. Only the first
audio stream is joined; embedded cover art and input metadata are omitted.
Cover art does not cause an MP3 to be classified as video. Audio-only inputs
cannot be mixed with videos, and `--fps` is unavailable for audio joining.

### Re-encoding

Use `--reencode` to convert an input video into standardized MP4 output:

```sh
./clipcrank --reencode input.mov
./clipcrank --reencode input.mov output.mp4
```

#### Still-image re-encoding

WebP images can be re-encoded as standard 8-bit JPEG files:

```sh
./clipcrank --reencode image.webp
./clipcrank --reencode image.webp output.jpg
./clipcrank --reencode --jpeg-quality 95 original.jpg normalized.jpeg
```

With WebP input (including a still image named `.webp`), the default output
replaces the input extension with `.jpg` (or appends it if there is no extension).
An explicit `.jpg` or `.jpeg`
output also supports other still-image formats that FFmpeg can decode. Use
an explicit different output path if the default name would be the input.
An explicit `.mp4` output retains the existing video re-encoding behavior.

JPEG output retains the source dimensions, uses 8-bit 4:2:0 color and does not
preserve transparency. `--jpeg-quality N` accepts 1–100 (default 90).
Still-image re-encoding does not accept clipping, frame-rate, or metadata
editing options. Descriptive metadata is not copied. Existing output requires
`--force`; the input file is never overwritten.

### Adding or replacing audio

Use `--add-audio` with a video input to add or replace its audio track:

```sh
./clipcrank --add-audio input.mp4 soundtrack.wav output.mp4
```

The replacement audio may use any format that the installed `ffmpeg` can decode. Output is standardized H.264/AAC MP4. With video input, the output retains the duration of the video: replacement audio that is longer than the video is trimmed at the video end, while shorter replacement audio is padded with silence to the video end.

`--add-audio` also accepts a still image as the visual input:

```sh
./clipcrank --add-audio image.jpg soundtrack.wav output.mp4
./clipcrank --add-audio image.tiff soundtrack.mp3 output.mp4
```

Still-image input is detected from the media itself rather than from a filename-extension whitelist, so any still-image format that the installed FFmpeg can decode may be used. This includes WebP images with embedded ICC colour profiles. The still image is decoded once and repeated for the duration of the audio. ClipCrank first encodes the soundtrack to AAC, then calculates a finite image-frame count from the finalized audio duration. The complete AAC stream is copied into the MP4 without a second audio encode; the video duration is rounded up to the next frame boundary. If the output filename is omitted for still-image input, the default output basename is derived from the audio filename plus an `.mp4` extension.

### Extracting audio

Use `--extract-audio` to extract the first audio stream from a video and encode it as MP3:

```sh
./clipcrank --extract-audio input.mp4
./clipcrank --extract-audio input.mp4 output.mp3
```

If the output filename is omitted, the input extension is replaced with `.mp3`. Explicit output filenames must use the `.mp3` extension.

### Removing audio

Use `--remove-audio` to create an H.264 MP4 containing the video stream without audio:

```sh
./clipcrank --remove-audio input.mp4 output.mp4
```

The output filename is mandatory. No default output filename is generated.

### Adding or replacing a thumbnail

Use `--add-thumbnail` to add an embedded thumbnail to an MP4 video or cover art to an MP3. Both input and output filenames are mandatory.

For audio-only MP3 input, supply a still image with `--image` and an explicit
MP3 output filename:

```sh
./clipcrank --add-thumbnail --image cover.jpg song.mp3 song-with-cover.mp3
./clipcrank --add-thumbnail --replace --image cover.png song.mp3 song-with-cover.mp3
```

The audio is copied without re-encoding and existing song metadata is retained.
The image is converted to JPEG and embedded as front cover art in an ID3v2.3
tag. `--replace` replaces existing cover art; without it, an MP3 that already
has cover art is rejected. `--force` separately permits overwriting an existing
output file. Audio-only input requires `--image` and does not support `--frame`.

With no thumbnail selector, ClipCrank uses the first frame of the video:

```sh
./clipcrank --add-thumbnail input.mp4 output.mp4
```

This is equivalent to:

```sh
./clipcrank --add-thumbnail --frame 0 input.mp4 output.mp4
```

Use `--frame TIME` to choose a different frame from the video:

```sh
./clipcrank --add-thumbnail --frame 12.500 input.mp4 output.mp4
```

The timestamp uses the normal `[[h:]m:]s[.ms]` syntax and must be before the end of the input video.

Use `--image IMAGE` to supply a separate still image:

```sh
./clipcrank --add-thumbnail --image lenna.png input.mp4 output.mp4
```

The supplied image must exist and be readable. ClipCrank accepts still-image formats that the installed FFmpeg build can decode. It does not automatically crop or resize the image; its dimensions and aspect ratio are retained where supported.

The video's ordinary video and audio streams are copied without re-encoding. The thumbnail image itself may be converted as required for MP4 compatibility.

If the input already contains an embedded thumbnail, ClipCrank refuses to add another one by default. Use `--replace` to replace the existing thumbnail:

```sh
./clipcrank --add-thumbnail --replace input.mp4 output.mp4
./clipcrank --add-thumbnail --replace --frame 12.500 input.mp4 output.mp4
./clipcrank --add-thumbnail --replace --image lenna.png input.mp4 output.mp4
```

If `--replace` is used on a video that does not already contain a thumbnail, ClipCrank simply adds the new thumbnail.

`--replace` is different from `--force`: `--replace` allows replacement of an embedded thumbnail, while `--force` allows replacement of an existing output file.

Whether a particular media player, file manager, or operating system displays the embedded image as the video's thumbnail depends on that software.

### Remuxing

Use `--remux` to change the media container without re-encoding the streams:

```sh
./clipcrank --remux input.mp4 output.mkv
./clipcrank --remux input.mkv output.mp4
```

Both input and output filenames are mandatory. The output filename extension selects the target container. ClipCrank uses FFmpeg stream copying, so the existing video, audio, subtitle, and other streams are copied rather than transcoded.

`--remux` does not fall back to re-encoding. If the target container cannot accept one or more streams from the input file, the operation fails without creating the final output file.

### Overwriting existing files

By default, `clipcrank` refuses to overwrite an existing output file. Use `-f` or `--force` to allow replacement:

```sh
./clipcrank --reencode -f input.mov output.mp4
./clipcrank --force --frame 1:23.500 input.mp4 still.jpg
./clipcrank -f --frame 10 --interval 5 --count 4 input.mp4
```

This applies to recoding, clipping, audio operations, thumbnail operations, remuxing, single-frame capture, and every output in multi-frame capture. Temporary files are still used, so the existing final output is replaced only after the new output has been successfully created.

## Media Information

Use `--info` to display technical information about the input file without creating an output file:

```sh
./clipcrank --info input.mp4
```

This reports technical media properties using `ffprobe`, including the container format, duration and bitrate, and available video and audio stream information such as codecs, resolution, frame rate, pixel format, sample rate, and channel count. `--info` is an inspection mode and cannot be combined with output or conversion options.

## Metadata

Use `--show-metadata` to display the metadata already stored in the input file without creating an output file:

```sh
./clipcrank --show-metadata input.mp4
```

This displays container-level and stream-level metadata using `ffprobe`, then exits. `--show-metadata` is an inspection mode and cannot be combined with output or conversion options.

## Media Clips

Use `--start TIME`, `--end TIME`, or both. Times use:

```text
[[h:]m:]s[.ms]
```

For video input, ClipCrank re-encodes clips to standardized H.264/AAC MP4 by default:

```sh
./clipcrank --start 12.500 input.mov clip.mp4
./clipcrank --end 2:05 input.mov clip.mp4
./clipcrank --start 1:12.500 --end 2:05 input.mov clip.mp4
```

For audio-only input, the same `--start` and `--end` options trim the first audio stream and encode the result as MP3:

```sh
./clipcrank --start 1:00 input.mp3 output.mp3
./clipcrank --end 3:34 input.mp3 output.mp3
./clipcrank --start 1:00 --end 3:34 input.mp3 output.mp3
```

Audio-only clipping uses the normal MP3 encoder selection. `--copy-stream` is not supported for audio-only clipping.

If the input is already an MP3, an explicit output filename is required because the normal derived `.mp3` name would be identical to the input filename. Normal overwrite protection and `--force` behavior apply.
--- a/README.md
+++ b/README.md
@@
An MP3 may contain embedded cover art that FFmpeg exposes as an attached-picture video stream. ClipCrank does not treat attached cover art as ordinary video when deciding whether an input is audio-only. When trimming audio, existing embedded cover art is preserved in the output.

The explicit `--reencode` form remains valid but is not required for video clipping:

```sh
./clipcrank --reencode --start 12.500 --end 2:05 input.mov clip.mp4
```

If the input already uses H.264 video and AAC audio, use `--copy-stream` to create the clip without re-encoding:

```sh
./clipcrank --copy-stream --start 12.500 input.mp4 clip.mp4
./clipcrank --copy-stream --end 2:05 input.mp4 clip.mp4
./clipcrank --copy-stream --start 1:12.500 --end 2:05 input.mp4 clip.mp4
```

A video with H.264 video and no audio can also be clipped with `--copy-stream`. If audio streams are present, they must all use AAC. `--copy-stream` does not silently fall back to re-encoding if those requirements are not met.

Stream-copy clipping does not create new keyframes. Before clipping with a specified `--start`, ClipCrank determines and reports the usable keyframe timestamp. When it differs from the requested start, ClipCrank also reports the difference. No confirmation prompt is used because stream copying is explicitly requested by `--copy-stream`.

Use the default clipping mode when an exact transcoded start or codec normalization is required.

If `--start` is omitted, output begins at the start of the input. If `--end` is omitted, output continues to the end. When both are supplied, `--end` must be later than `--start`.

Clip timestamps are not automatically included in the default output filename. For video input, if `OUTPUT` is omitted, the normal derived `.mp4` filename is used regardless of whether `--start`, `--end`, or both are specified. For audio-only input, the normal derived `.mp3` filename is used when it differs from the input path; an explicit output is required when it would be identical to the input. Specify `OUTPUT` explicitly if you want the clip boundaries reflected in the filename.

## JPEG Frame Capture

### Single frame

```sh
./clipcrank --frame 1:23.500 input.mp4
```

With no output filename, the timestamp is normalized and appended so generated filenames sort chronologically:

```text
input-01-23.500.jpg
```

Minutes and seconds are zero-padded to at least two digits. Hours are included only when hours were supplied in the `--frame` timestamp. Milliseconds are included only when milliseconds were supplied. Seconds-only values are normalized into minutes and seconds, so `--frame 72` produces a suffix of `01-12`.

Use `--jpeg-quality N` for quality 1–100; the default is 90.

### Multiple frames

Use `--frame START`, `--interval TIME`, and `--count N` together:

```sh
./clipcrank --frame 10 --interval 5 --count 4 input.mp4
```

This produces:

```text
input-00-10.jpg
input-00-15.jpg
input-00-20.jpg
input-00-25.jpg
```

An optional output argument supplies the base name:

```sh
./clipcrank --frame 1:00 --interval 10 --count 3 input.mp4 shots.jpg
```

produces `shots-01-00.jpg`, `shots-01-10.jpg`, and `shots-01-20.jpg`.

If either the starting timestamp or interval includes milliseconds, generated filenames include milliseconds consistently across the sequence. If the starting timestamp includes hours, generated filenames include hours consistently across the sequence.

Without `--force`, all multi-frame target names are checked before capture starts; if any already exists, nothing is created. With `--force`, existing target images are replaced as each newly captured frame completes successfully.

## Frame Rate

Use `--reencode` with `--fps N` to convert output video to an explicit frame rate. `--cfr` forces constant-frame-rate output while allowing `ffmpeg` to determine the rate. They cannot be used together.

## Frame-capture option compatibility

`--frame` cannot be combined with `--reencode`, `--add-audio`, `--extract-audio`, `--remove-audio`, `--remux`, `--show-metadata`, `--start`, `--end`, `--fps`, `--cfr`, or MP4 metadata options when used for JPEG frame capture. With `--add-thumbnail`, `--frame TIME` instead selects the video frame to use as the embedded thumbnail.

## Testing

The repository includes `docs/TEST_PLAN.md` and `test/smoke-test.sh`.

```sh
chmod +x test/smoke-test.sh
./test/smoke-test.sh
bash test/join-test.sh
bash test/join-audio-test.sh
bash test/mp3-thumbnail-test.sh
bash test/webp-test.sh
bash test/image-reencode-test.sh
bash test/still-audio-duration-test.sh
```

## Exit Behavior

- status `0` on success
- non-zero status on failure

Errors are reported on standard error.
