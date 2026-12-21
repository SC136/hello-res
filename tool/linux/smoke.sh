#!/usr/bin/env bash
# Run in a private D-Bus session with a display and PulseAudio-compatible sink.
set -euo pipefail
export APPIMAGE_EXTRACT_AND_RUN=1
work=$(mktemp -d)
export XDG_DATA_HOME="$work/data" XDG_CACHE_HOME="$work/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CACHE_HOME"
"$@" &
app=$!
cleanup() {
  if kill -0 "$app" 2>/dev/null; then kill "$app" || true; fi
  rm -rf -- "$work"
}
trap cleanup EXIT
player() { playerctl -p hello_res "$@"; }

for i in {1..100}; do
  kill -0 "$app"
  if [[ -n $(player metadata title 2>/dev/null) ]]; then break; fi
  sleep .2
done
player metadata title
player play
for i in {1..50}; do
  if player position | awk '$1 > 0.5 {ok=1} END {exit !ok}'; then break; fi
  sleep .2
done
[[ $(player status) == Playing ]]
player position | awk '$1 > 0.5 {ok=1} END {exit !ok}'
pactl list sink-inputs short | grep .
# Quit during playback to catch races between native callbacks and engine teardown.
gdbus call --session --dest org.mpris.MediaPlayer2.hello_res \
  --object-path /org/mpris/MediaPlayer2 --method org.mpris.MediaPlayer2.Quit
wait "$app"
