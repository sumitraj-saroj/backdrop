# Changelog

## v0.1.0 — 2026-12-12

- Initial release of Backdrop, a calm ambient sound mixer for Omarchy.
- 12 ambient sounds: 9 CC0/Public Domain Ogg Vorbis seamless loops + 3 real-time noise generators (White, Pink, Brown).
- Custom C++ float PCM mixer (`QAudioSink` + `libsndfile`) with gapless looping and smooth click-free fade in/out.
- Live Omarchy theme (`colors.toml`), Hyprland rounding, and language (`en`, `da`, `ar` RTL) integration.
- Sleep timer with 5-second fade-out, MPRIS2 D-Bus controls, CLI IPC (`--toggle`, `--play`, `--pause`, `--stop`, `--status`, `--version`), and atomic JSON state persistence.
- Offscreen unit, mixer, IPC, i18n catalog, and QML UI test suite.
