# Dictator

Wayland-native voice dictation for Hyprland (and similar compositors), powered by [whisper.cpp](https://github.com/ggerganov/whisper.cpp). Two modes:

- **Batch** — toggle hotkey: record an utterance, transcribe it on stop, type it into the focused window.
- **Live VAD** — toggle hotkey: continuous stream, split into utterances on 1.5 s of silence, transcribed and typed as you speak.

Built around the `large-v3-turbo-q5_0` model with `-l auto`, so it handles **mixed Russian + English in a single utterance** without language switching. If you've been frustrated by VOSK-based tools that need one model per language, this is the workaround.

## Why another dictation tool

There are several whisper-based dictation projects already (`nerd-dictation`, `whisper-dictation`, `handsfree`, …). This one is narrower on purpose:

- **Wayland-first.** Output via `wtype`, clipboard fallback via `wl-copy`. No X11 path.
- **Live VAD chunking.** Most tools either record-then-transcribe or stream a single long file. Here `sox`-based silence detection cuts the stream into utterances; each is transcribed and typed in order while you keep talking.
- **Bilingual by default.** `-l auto` plus the turbo model means RU+EN code-switching works in one sentence.
- **Three bash scripts.** No Python venv, no daemon framework. Read all 200 lines in five minutes.

If you want a polished general-purpose tool with a GUI, look elsewhere. If you want something small you can fork and bend to your setup, this is it.

## Requirements

| Component       | Why                                          | Arch package                                    |
| --------------- | -------------------------------------------- | ----------------------------------------------- |
| whisper.cpp     | transcription engine                         | `whisper.cpp-vulkan` (AUR) / `whisper.cpp`      |
| whisper model   | `large-v3-turbo-q5_0` recommended            | `whisper.cpp-model-large-v3-turbo-q5_0` (AUR)   |
| `wtype`         | type text into focused Wayland window        | `wtype` (AUR)                                   |
| `wl-clipboard`  | clipboard fallback when wtype fails          | `wl-clipboard`                                  |
| `ffmpeg`        | capture mic                                  | `ffmpeg`                                        |
| `sox`           | silence-based segmenting (live mode)         | `sox`                                           |
| `inotify-tools` | watch chunk directory (live mode)            | `inotify-tools`                                 |
| `libnotify`     | status notifications                         | `libnotify`                                     |
| `pipewire-pulse`| `pactl` source enumeration                   | `pipewire-pulse`                                |

GPU acceleration: the Vulkan build runs on most AMD / Intel / NVIDIA GPUs. CPU fallback works but the turbo model is meaningfully slower without GPU.

### Quick install (Arch)

```sh
yay -S whisper.cpp-vulkan whisper.cpp-model-large-v3-turbo-q5_0 wtype
sudo pacman -S ffmpeg sox inotify-tools wl-clipboard libnotify pipewire-pulse
git clone https://github.com/Art-Thor/Dictator
cd Dictator
./install.sh
```

### Other distros

The scripts themselves are portable; only the install layout differs.

1. Build `whisper.cpp` from source and put the `whisper-cli` binary somewhere on PATH (or set `DICTATE_WHISPER_BIN`).
2. Download a ggml model — `ggml-large-v3-turbo-q5_0.bin` from the whisper.cpp HuggingFace mirror — and point `DICTATE_MODEL` at it.
3. Install `wtype`, `wl-clipboard`, `ffmpeg`, `sox`, `inotify-tools`, `libnotify` from your package manager.
4. Run `./install.sh`.

X11 is **not** supported out of the box — `wtype` is Wayland-only. Patching the scripts to use `xdotool` is a small change but I'm not maintaining it.

## Configuration

All settings are environment variables — no config file. Set them in your shell rc, or per-keybind in your WM config.

| Variable               | Default                                                          | Purpose                                   |
| ---------------------- | ---------------------------------------------------------------- | ----------------------------------------- |
| `DICTATE_WHISPER_BIN`  | `/usr/bin/whisper-cli`                                           | whisper.cpp CLI path                      |
| `DICTATE_MODEL`        | `/usr/share/whisper.cpp-model-large-v3-turbo-q5_0/ggml-...bin`   | ggml model path                           |
| `DICTATE_LANG`         | `auto`                                                           | force a language code (`en`, `ru`, …)     |
| `DICTATE_SOURCE`       | autodetected (`HeadsetMic` if jack plugged, else `BuiltinMic`)   | PipeWire source name                      |
| `DICTATE_VAD_DAEMON`   | `$(command -v dictate-vad-daemon)`                               | path to the live-mode daemon              |

### Hyprland keybinds

```ini
# ~/.config/hypr/bindings.conf
bind = SUPER ALT, D, exec, dictate-toggle
bind = SUPER ALT, L, exec, dictate-vad-toggle
```

See `examples/hyprland-bindings.conf`. For Sway / river / niri, the equivalent keybind syntax works — the scripts don't care.

## How it works

### `dictate-toggle` (batch)

```
press hotkey ──▶ ffmpeg → /tmp/dictate.wav
press hotkey ──▶ SIGINT ffmpeg → whisper-cli → wtype
```

The script detects which mode it's in by checking for a running `ffmpeg` process matching the WAV path. One PID file, one WAV, no state machine.

### `dictate-vad-toggle` + `dictate-vad-daemon` (live)

```
press hotkey ──▶ setsid daemon ──▶ ffmpeg ─┬─▶ sox silence ──▶ chunk_NNN.wav
                                            │                       │
                                            │            inotifywait │
                                            │                       ▼
                                            │              whisper-cli ──▶ wtype
press hotkey ──▶ kill -TERM -<pgid>  (reaps everything)
```

The daemon runs under `setsid` so its PID equals its PGID, stored in `/tmp/dictate-vad.pgid`. The toggle script signals the whole group on stop, which cleanly kills `ffmpeg`, `sox`, `inotifywait`, and any in-flight `whisper-cli`. `sox`'s `silence ... : newfile : restart` is the magic that splits the stream into discrete utterance files; `inotifywait -e close_write` fires exactly once per completed chunk and `read` keeps them in order.

## Troubleshooting

**`wtype` fails with "Failed to deencode input argv".** The scripts force `LC_ALL=en_US.UTF-8`, but if you've overridden it elsewhere with a non-UTF-8 locale, you'll see this. Make sure your locale generates a UTF-8 line — `locale-gen en_US.UTF-8` if it doesn't.

**Empty / silent recordings on a laptop with a headset jack.** Some codecs (notably the Apple T2) always expose a `HeadsetMic` source whether or not anything is plugged in. The scripts check the card's `type: Headset` jack state via `pactl list cards` and fall back to `BuiltinMic`. If your card reports differently, set `DICTATE_SOURCE` to the right `pactl list short sources` name.

**Wrong mic selected.** Same fix — `DICTATE_SOURCE=alsa_input.…` to pin it.

**Live mode produces no output.** Check `/tmp/dictate-vad.log`. The most common cause is `sox` not detecting silence because the noise floor is above 0.5%. Edit the `0.5%` thresholds in `dictate-vad-daemon` upward, or run `sox -t wav … stats` on a recording to see your levels.

**Slow transcription.** Confirm whisper.cpp is using the GPU: run `whisper-cli` manually and check for `using Vulkan` / `using CUDA` in stderr. The CPU build with the turbo model is ~real-time on a recent x86 chip — usable but no margin.

## Contributing

Issues and PRs welcome. Scope I'll accept:

- X11 / `xdotool` output path
- Model-download helper script
- Better mic auto-detection on more codecs
- `systemd --user` unit for the live daemon

Scope I'll probably push back on:

- Config files (env vars are fine for three scripts)
- GUI / tray icon
- Anything that pulls in Python or Node

## License

MIT — see `LICENSE`.
