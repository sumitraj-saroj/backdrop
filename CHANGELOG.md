# Changelog

## v0.2.0 — 2026-12-12

- Redesigned UI into a calm, responsive 4×3 icon-tile grid with uniform Tabler outline SVGs, circular active halos, and a centered bottom transport bar.
- Upgraded all 9 nature sounds to authentic CC0 / Public Domain field recordings normalized to -12 LUFS with smooth output makeup gain.
- Added **Saved Mix Presets** (`Deep Focus`, `Rainy Cafe`, `Campfire Night`, `Sleep` + save/delete custom presets, `1`–`9` shortcuts, `--preset <name>` CLI).
- Added **Background Playback** (`Keep playing when closed`, single-instance window raise on relaunch, `--volume`, `--raise`, `--quit` CLI).
- Added **Custom Sleep Timer & Focus Presets** (15 / 25 / 30 / 45 / 50 / 60 min + custom minutes spinbox + `--timer <min>` CLI).
- Added **Per-Sound Solo** (`S` / right-click) and **Active-Only Filter** (`F`).
- Added **Custom User Sounds** via `xdg-desktop-portal` native file picker (`+` / `A` shortcut, stored in `~/.local/share/backdrop/custom/`).
- Added **`sumit.backdrop` Omarchy Bar Widget** (Quickshell plugin) with live playback/countdown indicator, click to toggle, right-click to open, and scroll to adjust master volume.

## v0.1.0 — 2026-12-12

- Initial release of Backdrop, a calm ambient sound mixer for Omarchy.
- 12 ambient sounds: 9 CC0/Public Domain Ogg Vorbis seamless loops + 3 real-time noise generators (White, Pink, Brown).
- Custom C++ float PCM mixer (`QAudioSink` + `libsndfile`) with gapless looping and smooth click-free fade in/out.
- Live Omarchy theme (`colors.toml`), Hyprland rounding, and language (`en`, `da`, `ar` RTL) integration.
- Sleep timer with 5-second fade-out, MPRIS2 D-Bus controls, CLI IPC (`--toggle`, `--play`, `--pause`, `--stop`, `--status`, `--version`), and atomic JSON state persistence.
- Offscreen unit, mixer, IPC, i18n catalog, and QML UI test suite.
