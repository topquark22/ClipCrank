#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d ./test/still-audio-duration.XXXXXX)
trap 'rm -rf "$work"' EXIT
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
probe() { ffprobe -v error -select_streams "$1" -show_entries "$2" -of default=noprint_wrappers=1:nokey=1 "$3" | tr -d '\r'; }
reject() {
  expected=$1
  shift
  if ./clipcrank "$@" > "$work/error" 2>&1; then fail "unexpected success: $*"; fi
  grep -Fq -- "$expected" "$work/error" || { cat "$work/error" >&2; fail "missing error: $expected"; }
}

image=test/fixtures/icc-profile.webp
cp "$image" "$work/mislabeled.jpg"
ffmpeg -v error -f lavfi -i sine=frequency=440:duration=2.137 -c:a pcm_s16le "$work/sound.wav"
# Omit the Xing header so the input MP3 container duration can be estimated
# incorrectly. The finalized AAC stream, not this estimate, is the reference.
ffmpeg -v error -i "$work/sound.wav" -c:a libmp3lame -q:a 4 -write_xing 0 "$work/vbr.mp3"
ffmpeg -v error -f lavfi -i sine=frequency=440:sample_rate=48000:duration=0.019 -c:a pcm_s16le "$work/short.wav"
for name in sound.wav vbr.mp3 short.wav; do
  ffmpeg -v error -i "$work/$name" -map 0:a:0 -vn -dn -sn -c:a aac -b:a 192k -f mp4 "$work/$name.m4a"
  ffmpeg -v error -i "$work/$name.m4a" -map 0:a:0 -c copy -f data "$work/$name.aac"
done

# Detect incorrect termination logic deterministically, regardless of CPU
# scheduling. Only the final still-video command is checked; actual encoding
# is still performed. Optionally inject preparation or final encoding failures.
mkdir "$work/bin"
export REAL_FFMPEG=$(command -v ffmpeg)
cat > "$work/bin/ffmpeg" <<'SH'
#!/usr/bin/env bash
set -eu
final=false
prep=false
trim=false
copy=false
shortest=false
previous=
for arg in "$@"; do
  case "$arg" in
    1:a:0) final=true ;;
    0:a:0) prep=true ;;
    *trim=end_frame=*) trim=true ;;
    -shortest) shortest=true ;;
  esac
  if [ "$previous" = -c:a ] && [ "$arg" = copy ]; then copy=true; fi
  previous=$arg
  output=$arg
done
if [ "$final" = true ]; then
  if [ "$trim" != true ] || [ "$copy" != true ] || [ "$shortest" = true ]; then
    echo 'FAIL: still video must use a finite video filter and copy prepared AAC' >&2
    exit 1
  fi
  if [ "${FAIL_STAGE:-}" = final ]; then
    printf 'incomplete video\n' > "$output"
    exit 1
  fi
elif [ "$prep" = true ] && [ "${FAIL_STAGE:-}" = prep ]; then
  printf 'incomplete audio\n' > "$output"
  exit 1
fi
exec "$REAL_FFMPEG" "$@"
SH
chmod +x "$work/bin/ffmpeg"
export PATH="$work/bin:$PATH"

check_output() {
  local output=$1 reference=$2 video_duration audio_duration reference_duration fps
  [ "$(probe v:0 stream=codec_name "$output")" = h264 ] || fail 'missing H.264 video'
  [ "$(probe a:0 stream=codec_name "$output")" = aac ] || fail 'missing AAC audio'
  video_duration=$(probe v:0 stream=duration "$output")
  audio_duration=$(probe a:0 stream=duration "$output")
  reference_duration=$(probe a:0 stream=duration "$work/$reference.m4a")
  fps=$(probe v:0 stream=r_frame_rate "$output")
  awk -v v="$video_duration" -v a="$audio_duration" -v r="$reference_duration" -v fps="$fps" '
    BEGIN {
      split(fps, f, "/")
      if (v <= 0 || a <= 0 || r <= 0 || f[1] <= 0 || f[2] <= 0) exit 1
      d = v-a
      e = a-r; if (e < 0) e = -e
      exit !(d >= -0.001 && d <= f[2]/f[1]+0.001 && e <= 0.001)
    }
  ' || fail "stream durations: video=$video_duration audio=$audio_duration reference=$reference_duration fps=$fps"
  "$REAL_FFMPEG" -v error -i "$output" -map 0:a:0 -c copy -f data "$output.aac"
  cmp "$output.aac" "$work/$reference.aac" || fail 'AAC packets changed or were truncated'
}

./clipcrank --add-audio "$image" "$work/sound.wav" "$work/wav.mp4"
check_output "$work/wav.mp4" sound.wav
printf 'PASS: WAV duration and complete AAC audio\n'

./clipcrank --add-audio --fps 29.97 --title 'Duration test' "$work/mislabeled.jpg" "$work/vbr.mp3"
check_output "$work/vbr.mp4" vbr.mp3
[ "$(probe v:0 stream=r_frame_rate "$work/vbr.mp4")" = 2997/100 ] || fail 'requested frame rate changed'
[ "$(ffprobe -v error -show_entries format_tags=title -of default=noprint_wrappers=1:nokey=1 "$work/vbr.mp4" | tr -d '\r')" = 'Duration test' ] || fail 'explicit metadata lost'
printf 'PASS: VBR MP3, default naming, fractional frame rate and metadata\n'

./clipcrank --add-audio --cfr "$image" "$work/short.wav" "$work/short.mp4"
check_output "$work/short.mp4" short.wav
[ "$(probe v:0 stream=nb_frames "$work/short.mp4")" = 1 ] || fail 'sub-frame audio must produce exactly one video frame'
printf 'PASS: audio shorter than one video frame\n'

# The old implementation could produce many seconds of extra video under load.
# Run several actual conversions concurrently and check every stream duration.
pids=()
for i in 1 2 3 4; do
  ./clipcrank --add-audio "$work/mislabeled.jpg" "$work/sound.wav" "$work/stress-$i.mp4" > "$work/stress-$i.log" 2>&1 &
  pids+=( "$!" )
done
for i in 0 1 2 3; do
  wait "${pids[$i]}" || { cat "$work/stress-$((i+1)).log" >&2; fail 'parallel encode failed'; }
done
for i in 1 2 3 4; do
  check_output "$work/stress-$i.mp4" sound.wav
done
printf 'PASS: concurrent conversions have bounded video durations and complete audio\n'

cp "$work/wav.mp4" "$work/before.mp4"
FAIL_STAGE=prep reject 'audio preparation failed' --add-audio --force "$image" "$work/sound.wav" "$work/wav.mp4"
cmp "$work/wav.mp4" "$work/before.mp4" || fail 'preparation failure damaged existing output'
FAIL_STAGE=final reject 'audio addition failed' --add-audio --force "$image" "$work/sound.wav" "$work/wav.mp4"
cmp "$work/wav.mp4" "$work/before.mp4" || fail 'video encoding failure damaged existing output'
reject 'audio preparation failed' --add-audio "$image" "$image" "$work/no-audio.mp4"
[ ! -e "$work/no-audio.mp4" ] || fail 'output created without audio'
[ -z "$(find "$work" -name '*.part.*' -print)" ] || fail 'temporary files left behind'
printf 'PASS: failure handling preserves output and removes temporary files\n'
