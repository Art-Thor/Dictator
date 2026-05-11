#!/usr/bin/env bash
# Install Dictator scripts into ~/.local/bin and verify dependencies.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="${PREFIX:-$HOME/.local/bin}"

echo ">> Installing scripts to $TARGET"
mkdir -p "$TARGET"
install -m 755 "$SCRIPT_DIR/bin/dictate-toggle"     "$TARGET/dictate-toggle"
install -m 755 "$SCRIPT_DIR/bin/dictate-vad-toggle" "$TARGET/dictate-vad-toggle"
install -m 755 "$SCRIPT_DIR/bin/dictate-vad-daemon" "$TARGET/dictate-vad-daemon"

case ":$PATH:" in
    *":$TARGET:"*) ;;
    *) echo "!! $TARGET is not on your PATH. Add it to your shell rc." ;;
esac

echo
echo ">> Checking runtime dependencies"
missing=0
for cmd in ffmpeg sox inotifywait wtype wl-copy pactl notify-send; do
    if command -v "$cmd" >/dev/null 2>&1; then
        printf "   ok    %s\n" "$cmd"
    else
        printf "   MISS  %s\n" "$cmd"
        missing=$((missing + 1))
    fi
done

WHISPER_BIN="${DICTATE_WHISPER_BIN:-/usr/bin/whisper-cli}"
MODEL="${DICTATE_MODEL:-/usr/share/whisper.cpp-model-large-v3-turbo-q5_0/ggml-large-v3-turbo-q5_0.bin}"

echo
echo ">> Checking whisper.cpp"
if [[ -x "$WHISPER_BIN" ]]; then
    printf "   ok    %s\n" "$WHISPER_BIN"
else
    printf "   MISS  %s (override with DICTATE_WHISPER_BIN)\n" "$WHISPER_BIN"
    missing=$((missing + 1))
fi
if [[ -f "$MODEL" ]]; then
    printf "   ok    %s\n" "$MODEL"
else
    printf "   MISS  %s (override with DICTATE_MODEL)\n" "$MODEL"
    missing=$((missing + 1))
fi

echo
if (( missing > 0 )); then
    echo "!! $missing item(s) missing. See README for install commands."
    exit 1
fi
echo ">> Done. Bind dictate-toggle / dictate-vad-toggle to a hotkey."
echo "   See examples/hyprland-bindings.conf for a Hyprland snippet."
