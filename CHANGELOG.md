# Changelog

## Unreleased — UI Redesign

- **Original "the app is the backdrop" identity**: replaced the Blanket-like icon-tile grid and floating bottom transport pill with a full-window GPU-batched **Living Scene** (`src/LivingScene.qml`) driven by active sound volumes, a quiet header, a collapsible categorized **Library** (Weather, Water, Fire & Warmth, Nature, Places, Machines, Noise, Yours), a centered **Now** transport hero, horizontal **Scenes** cards with live miniature scene previews, and `56 px` fill-bar **Layer Lanes** (`src/LayerLane.qml`) with Mute/Solo/Remove, hidden-by-default Pan & Distance shelves, micro-visualizations, keyboard stepping (`Arrows`/`H`/`L`/`Home`/`End`), and full RTL mirroring.
- **Command Palette & Updated Shortcuts**: added fuzzy-searchable `CommandPalette` (`Ctrl+K` / `/`) covering sounds, scenes, timers, focus sessions, `backdrop://` import/share, and settings; bound `M` to Master Mute, `Shift+M` to Mini mode, `1`–`9` to toggle active layer `N`, and `Ctrl+1`–`9` to switch scenes.
- **Custom Duotone Glyph Set**: replaced `MultiEffect`-tinted outline icons with lightweight compact `24 px` geometric duotone glyphs (`src/DuotoneGlyph.qml`).
- **System Motion Preference**: honored Qt `QAccessibilityHints::motionPreference()` (`ReducedMotion`) alongside Backdrop's `Reduce motion` setting.

## v0.3.0 — 2026-12-13

### Phase 5: Omarchy & Hyprland Integration
- Added **Window-aware presets**: listens to Hyprland's `.socket2.sock` `activewindow>>` events (and queries `hyprctl -j activewindow` when enabled) to switch presets automatically per focused window class, with a dedicated configuration popup in the menu.
- Added **Pause on screen lock**: event-driven `org.freedesktop.login1` D-Bus listener (`Lock`, `Unlock`, `PrepareForSleep`, and `LockedHint`) that pauses playback on lock/sleep and resumes on unlock (off by default, toggleable in the menu).
- Added `--preset-next` and `--preset-prev` CLI/IPC commands and upgraded the `sumit.backdrop` Omarchy bar widget with **middle-click** to stop all sounds and **Shift+scroll** to cycle presets.
- Shipped a ready-to-use Omarchy menu extension snippet at `share/omarchy-menu.jsonc` and documented setup and Hyprland keybindings in `README.md`.

### Phase 4: Focus and Sleep
- Added configurable **Focus sessions** (Pomodoro work/break/long-break cycles, per-stage presets, optional synthesized transition chime, optional desktop notifications, `--focus start|stop|status` CLI, and live stage/countdown in the window and Omarchy bar widget).
- Added **Gentle sleep fade** option (30 / 45 / 60 min gradual attenuation before the final 5-second pause fade).
- Added dark minimal **Sleep mode** (`N`) with large timer/clock readout and optional **Wake me** scheduled fade-in alarm.
- Added **Breathing guide** (`B`) supporting 4-7-8 and Box breathing patterns while respecting **Reduce motion**.

### Phase 3: Audio Controls
- Added collapsible per-tile **Pan** (`-1..1` constant-power stereo panning) and **Distance** (`0..1` low-pass filter) controls, hidden by default.
- Added global **Warmth** high-frequency roll-off control in the Master volume popover.
- Added optional **Duck when media plays** (event-driven MPRIS2 D-Bus monitor that smoothly ducks Backdrop while another media player plays).
- Added 4 new CC0 / Public Domain sounds (`Train`, `Keyboard Typing`, `Rain on Window`, `Shore Waves`) with matching Tabler outline icons and ambient tile animations.

### Phase 2: Living Sound
- Added **Drift mode** to slowly and smoothly vary active channel volumes within ±10% of their set level while playing.
- Added **Random one-shots** (`sounds/oneshots/`: distant thunder, bird call, cricket burst — all Public Domain) with randomized timing, volume, stereo pan, intensity slider, and per-event toggles.
- Added **Surprise me** (`R` shortcut, top-bar pill, and `--random` CLI option) to build balanced 2–4 sound mixes from curated compatible groups.
- Added **Share mixes** (`backdrop://id:percent` clipboard export, paste-to-import field, and `--import <string>` CLI option).

### Phase 1: Look and Feel
- Added per-sound accent-colored ambient animations on active tiles (scaled by volume, driven by a single shared timer only while playing, visible, and **Reduce motion** is off).
- Added a global **Reduce motion** setting persisted in `state.json`.
- Added **Mini mode** (`M` shortcut, top-bar toggle, and `--mini` CLI flag) with a compact transport bar and clickable active sound chips.
- Added preset favorites (star to pin to the top) and a recent mixes list in the presets popover.
- Added ~1 second smooth channel crossfades when switching presets or recent mixes.

### Phase 0 Fixes
- Replaced `softClip` threshold discontinuity with a continuous soft knee at `0.8` and added continuity tests.
- Added a ~200 ms equal-power loop crossfade at the wrap point during decoding and added wrap-point continuity tests.
- Re-encoded `rain.ogg`, `ocean.ogg`, and `thunderstorm.ogg` from 192 kHz to 44.1 kHz stereo Vorbis and updated `sounds/LICENSES.md` after re-verifying all 9 sources (all CC0 1.0 or Public Domain).
- Fixed `ensureSinkStarted()` to reset the previous `QAudioSink` before replacing `MixerDevice`.
- Moved audio file decoding to a background worker thread and added a subtle tile loading indicator.
- Added `install.sh` (`--system`, `--uninstall`, `--purge`, icon/desktop cache refresh, Omarchy bar plugin install, interactive `pacman` dependency check).
- Added AppStream metadata (`share/io.omarchy.backdrop.metainfo.xml`), fixed `.desktop` categories and added localized keywords, added `THIRD_PARTY_NOTICES.md`, documented minimum Qt 6.10 requirement, and simplified CI dependencies.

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
