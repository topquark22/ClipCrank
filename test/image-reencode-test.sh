#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d ./test/image-reencode.XXXXXX)
trap 'rm -rf "$work"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
probe() { ffprobe -v error -select_streams v:0 -show_entries "$1" -of default=noprint_wrappers=1:nokey=1 "$2" | tr -d '\r'; }
reject() {
  expected=$1
  shift
  if ./clipcrank "$@" > "$work/error" 2>&1; then fail "unexpected success: $*"; fi
  grep -Fq -- "$expected" "$work/error" || { cat "$work/error" >&2; fail "missing error: $expected"; }
}
check_jpeg() {
  [ "$(probe stream=codec_name "$1")" = mjpeg ] || fail 'not JPEG'
  [ "$(probe stream=width,height "$1")" = "$2" ] || fail 'dimensions changed'
  [ "$(probe stream=pix_fmt "$1")" = yuvj420p ] || fail 'not standard 8-bit JPEG pixel format'
  [ "$(od -An -tx1 -N3 "$1" | tr -d ' \r\n')" = ffd8ff ] || fail 'missing JPEG signature'
  ffmpeg -v error -i "$1" -f null -
}

cp test/fixtures/icc-profile.webp "$work/grok.webp"
cp test/fixtures/plain.webp "$work/lossless.WEBP"
cp "$work/grok.webp" "$work/original.webp"
./clipcrank --reencode "$work/grok.webp"
check_jpeg "$work/grok.jpg" $'64\n48'
cmp "$work/grok.webp" "$work/original.webp" || fail 'source modified'
printf 'PASS: ICC WebP default JPEG output\n'

./clipcrank --reencode --jpeg-quality 100 "$work/lossless.WEBP" "$work/explicit.JPEG"
check_jpeg "$work/explicit.JPEG" $'64\n48'
printf 'PASS: lossless WebP and explicit JPEG output\n'

mkdir "$work/dotted.dir"
cp "$work/lossless.WEBP" "$work/dotted.dir/extensionless"
./clipcrank --reencode "$work/dotted.dir/extensionless"
check_jpeg "$work/dotted.dir/extensionless.jpg" $'64\n48'
printf 'PASS: WebP detection without file extension\n'

cp "$work/grok.jpg" "$work/mislabeled.webp"
./clipcrank --reencode "$work/mislabeled.webp"
check_jpeg "$work/mislabeled.jpg" $'64\n48'
cp "$work/lossless.WEBP" "$work/wrong.jpg"
./clipcrank --reencode "$work/wrong.jpg" "$work/converted.jpg"
check_jpeg "$work/converted.jpg" $'64\n48'
printf 'PASS: mislabeled JPEG and WebP inputs\n'

ffmpeg -v error -f lavfi -i color=red:s=64x48 -vf crop=63:47:exact=1 -frames:v 1 "$work/odd.png"
./clipcrank --reencode "$work/odd.png" "$work/odd.jpg"
check_jpeg "$work/odd.jpg" $'63\n47'
printf 'PASS: other still-image formats and odd dimensions\n'

./clipcrank --reencode "$work/grok.webp" "$work/still.mp4"
[ "$(probe stream=codec_name "$work/still.mp4")" = h264 ] || fail 'explicit MP4 output no longer works'
printf 'PASS: explicit MP4 output remains supported\n'

cp "$work/grok.jpg" "$work/before.jpg"
reject 'output file already exists' --reencode "$work/grok.webp"
cmp "$work/grok.jpg" "$work/before.jpg" || fail 'existing output changed'
./clipcrank --reencode --force --jpeg-quality 10 "$work/grok.webp"
check_jpeg "$work/grok.jpg" $'64\n48'
reject 'input and output paths must be different' --reencode --force "$work/wrong.jpg"
ln "$work/grok.webp" "$work/alias.jpg"
reject 'input and output paths must be different' --reencode --force "$work/grok.webp" "$work/alias.jpg"
cmp "$work/grok.webp" "$work/original.webp" || fail 'source modified through alias'
printf 'PASS: overwrite and input-alias protection\n'

reject 'must use .jpg or .jpeg' --reencode "$work/grok.webp" "$work/wrong.png"
reject 'must use .jpg or .jpeg' --reencode "$work/grok.webp" "$work/wrong.mp3"
reject 'jpeg-quality must be an integer' --reencode --jpeg-quality 0 "$work/grok.webp"
reject 'cannot be combined with clipping' --reencode --start 0 "$work/grok.webp" "$work/clip.jpg"
reject 'cannot be combined with clipping' --reencode --fps 30 "$work/grok.webp" "$work/rate.jpg"
reject 'cannot be combined with clipping' --reencode --title hello "$work/grok.webp" "$work/tagged.jpg"
mkdir "$work/directory.jpg"
reject 'output path is a directory' --reencode --force "$work/grok.webp" "$work/directory.jpg"
printf 'PASS: invalid output names and options rejected\n'

ffmpeg -v error -f lavfi -i color=blue:s=64x48:r=25 -t 1 -c:v libx264 "$work/video.mp4"
ffmpeg -v error -f lavfi -i sine=duration=1 -c:a libmp3lame "$work/audio.mp3"
./clipcrank --add-thumbnail --image "$work/grok.jpg" "$work/audio.mp3" "$work/covered.mp3"
reject 'requires a single-frame image without audio' --reencode "$work/video.mp4" "$work/video.jpg"
reject 'requires a single-frame image without audio' --reencode "$work/covered.mp3" "$work/audio.jpg"
reject '--jpeg-quality requires --frame or still-image --reencode' --reencode --jpeg-quality 90 "$work/video.mp4" "$work/video-out.mp4"
printf 'not an image\n' > "$work/invalid.webp"
reject 'requires a single-frame image without audio' --reencode "$work/invalid.webp" "$work/invalid.jpg"
[ ! -e "$work/video.jpg" ] && [ ! -e "$work/audio.jpg" ] && [ ! -e "$work/invalid.jpg" ] || fail 'output created on rejection'
printf 'PASS: invalid, multi-frame and audio inputs rejected\n'

mkdir "$work/bin"
cat > "$work/bin/ffmpeg" <<'SH'
#!/usr/bin/env bash
for arg in "$@"; do
  output=$arg
done
printf 'incomplete JPEG\n' > "$output"
exit 1
SH
chmod +x "$work/bin/ffmpeg"
cp "$work/grok.jpg" "$work/before.jpg"
PATH="$work/bin:$PATH" reject 'image re-encoding failed' --reencode --force "$work/grok.webp"
cmp "$work/grok.jpg" "$work/before.jpg" || fail 'failed conversion damaged output'
[ -z "$(find "$work" -name '*.part.*' -print)" ] || fail 'temporary files left behind'
printf 'PASS: failed encoding preserves existing output and cleans up\n'
