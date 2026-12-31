#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d ./test/webp-test.XXXXXX)
trap 'rm -rf "$work"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
probe() { ffprobe -v error -select_streams "$1" -show_entries "$2" -of default=noprint_wrappers=1:nokey=1 "$3" | tr -d '\r'; }
reject() { if ./clipcrank "$@" > "$work/error" 2>&1; then fail "unexpected success: $*"; fi; }

# Fixtures: a lossless WebP and a lossy WebP with an embedded sRGB ICC profile.
plain=test/fixtures/plain.webp
icc=test/fixtures/icc-profile.webp
cp "$icc" "$work/mislabeled.jpg"
ffmpeg -v error -f lavfi -i sine=frequency=440:duration=2 -c:a pcm_s16le "$work/sound.wav"
ffmpeg -v error -i "$work/sound.wav" -c:a libmp3lame -metadata title='WebP test' "$work/sound.mp3"

for image in "$plain" "$icc" "$work/mislabeled.jpg"; do
  name=$(basename "$image")
  output="$work/$name.mp4"
  [ "$(probe v:0 stream=codec_name "$image")" = webp ] || fail 'fixture is not WebP'
  ./clipcrank --add-audio "$image" "$work/sound.wav" "$output"
  [ "$(probe v:0 stream=codec_name,width,height "$output")" = $'h264\n64\n48' ] || fail 'incorrect video stream'
  [ "$(probe a:0 stream=codec_name "$output")" = aac ] || fail 'missing AAC audio'
  duration=$(probe v:0 stream=duration "$output")
  awk -v d="$duration" 'BEGIN {exit !(d >= 1.95 && d <= 2.10)}' || fail 'still image did not last for the audio duration'
  printf 'PASS: WebP plus audio (%s)\n' "$name"
done

./clipcrank --add-audio "$icc" "$work/sound.wav"
[ -f "$work/sound.mp4" ] || fail 'incorrect default output name'

printf 'PASS: WebP default output name\n'

# JPEG data can also have a misleading .webp suffix. Disallow demuxer
# looping so this test detects the repeated-decoding regression regardless
# of the speed of the machine running it.
ffmpeg -v error -i "$plain" -frames:v 1 -c:v mjpeg "$work/jpeg.jpg"
cp "$work/jpeg.jpg" "$work/jpeg.webp"
[ "$(probe v:0 stream=codec_name "$work/jpeg.webp")" = mjpeg ] || fail 'fixture is not JPEG'
mkdir "$work/bin"
real_ffmpeg=$(command -v ffmpeg)
cat > "$work/bin/ffmpeg" <<'SH'
#!/usr/bin/env bash
for arg in "$@"; do
  if [ "$arg" = -stream_loop ]; then
    echo 'FAIL: still image must not use demuxer looping' >&2
    exit 1
  fi
done
exec "$REAL_FFMPEG" "$@"
SH
chmod +x "$work/bin/ffmpeg"
cp "$work/sound.mp3" "$work/jpeg-audio.mp3"
PATH="$work/bin:$PATH" REAL_FFMPEG="$real_ffmpeg" ./clipcrank --add-audio --fps 30 "$work/jpeg.webp" "$work/jpeg-audio.mp3"
[ "$(probe v:0 stream=codec_name,width,height "$work/jpeg-audio.mp4")" = $'h264\n64\n48' ] || fail 'incorrect JPEG video stream'
[ "$(probe v:0 stream=r_frame_rate "$work/jpeg-audio.mp4")" = 30/1 ] || fail 'requested frame rate was not retained'
[ "$(probe a:0 stream=codec_name "$work/jpeg-audio.mp4")" = aac ] || fail 'missing JPEG video audio'
duration=$(probe v:0 stream=duration "$work/jpeg-audio.mp4")
awk -v d="$duration" 'BEGIN {exit !(d >= 1.95 && d <= 2.10)}' || fail 'JPEG was not displayed for the audio duration'
printf 'PASS: mislabeled JPEG decoded once with MP3 audio and custom frame rate\n'

# A video with frame side data must not be looped like a still image.
ffmpeg -v error -f lavfi -i sine=frequency=440:duration=3 -c:a pcm_s16le "$work/long.wav"
./clipcrank --add-audio "$work/icc-profile.webp.mp4" "$work/long.wav" "$work/replacement.mp4"
duration=$(probe v:0 stream=duration "$work/replacement.mp4")
awk -v d="$duration" 'BEGIN {exit !(d >= 1.95 && d <= 2.10)}' || fail 'video was treated as a still image'
printf 'PASS: multi-frame video audio replacement\n'

./clipcrank --add-thumbnail --image "$icc" "$work/plain.webp.mp4" "$work/thumbnail.mp4"
[ "$(probe v:1 stream=codec_name,width,height:stream_disposition=attached_pic "$work/thumbnail.mp4")" = $'mjpeg\n64\n48\n1' ] || fail 'incorrect MP4 thumbnail'
[ "$(probe v:0 stream=codec_name "$work/thumbnail.mp4")" = h264 ] || fail 'MP4 video codec changed'
[ "$(probe a:0 stream=codec_name "$work/thumbnail.mp4")" = aac ] || fail 'MP4 audio codec changed'
printf 'PASS: WebP MP4 thumbnail\n'

./clipcrank --add-thumbnail --image "$work/mislabeled.jpg" "$work/sound.mp3" "$work/covered.mp3"
[ "$(probe v:0 stream=codec_name,width,height:stream_disposition=attached_pic "$work/covered.mp3")" = $'mjpeg\n64\n48\n1' ] || fail 'incorrect MP3 cover'
[ "$(ffprobe -v error -show_entries format_tags=title -of csv=p=0 "$work/covered.mp3" | tr -d '\r')" = 'WebP test' ] || fail 'MP3 metadata lost'
for name in sound covered; do
  ffmpeg -v error -i "$work/$name.mp3" -map 0:a:0 -c copy -f data "$work/$name.data"
done
cmp "$work/sound.data" "$work/covered.data" || fail 'MP3 audio was modified'
printf 'PASS: WebP MP3 cover art\n'

# Multiple decoded frames are still video, and invalid images must be rejected.
reject --add-thumbnail --image "$work/plain.webp.mp4" "$work/sound.mp4" "$work/rejected.mp4"
grep -q 'not a still image' "$work/error" || fail 'missing rejection of video as thumbnail'
printf 'not an image\n' > "$work/invalid.webp"
reject --add-audio "$work/invalid.webp" "$work/sound.wav" "$work/invalid.mp4"
grep -q 'not a supported video or still image' "$work/error" || fail 'missing invalid image rejection'
[ ! -e "$work/rejected.mp4" ] && [ ! -e "$work/invalid.mp4" ] || fail 'created output after rejection'
printf 'PASS: invalid and multi-frame inputs rejected\n'
