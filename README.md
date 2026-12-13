# Backdrop

A calm, lightweight ambient sound mixer built for [Omarchy](https://omarchy.org/).

![Backdrop](docs/screenshot.png)

## Features

- **16 ambient sounds** categorized into **Weather** (Rain, Rain on Window, Thunderstorm, Wind), **Water** (Ocean Waves, Flowing River, Shore Waves), **Fire & Warmth** (Campfire), **Nature** (Forest Birds, Night Crickets), **Places** (Cafe Chatter), **Machines** (Train, Keyboard Typing), **Noise** (real-time White, Pink, and Brown noise), and **Yours** (custom user audio files).
- **Custom float PCM mixer** over a single PipeWire/ALSA stream (`QAudioSink` + `libsndfile`) with sample-accurate gapless looping and smooth click-free fade in/out. The audio sink is opened lazily and closed when paused for 0% idle CPU.
- **Live Omarchy theming**: follows `~/.local/state/omarchy/current/theme/colors.toml` (light and dark palettes, readable accent foregrounds) and Hyprland's `decoration:rounding` via its event socket, with no restart.
- **Live Omarchy language**: follows `~/.config/omarchy/language` with English (`en`), Danish (`da`), and Arabic (`ar`, full RTL mirroring).
- **Sleep & focus**: sleep timer (15–60 min + custom minutes) with optional **Gentle fade** (30–60 min gradual attenuation), dark **Sleep mode** (`N`) with optional **Wake me** fade-in alarm, configurable **Focus sessions** (`O` / `--focus start|stop|status`) with preset switching, chime, and desktop notifications, and a **Breathing guide** (`B`) for 4-7-8 and Box breathing.
- **MPRIS2 integration**: exposes `org.mpris.MediaPlayer2.backdrop` so media keys and the Omarchy bar can pause/resume and display the active mix.
- **CLI control**: `backdrop --toggle`, `--play`, `--pause`, `--stop`, `--preset NAME`, `--preset-next`, `--preset-prev`, `--random`, `--import STR`, `--timer MIN`, `--focus start|stop|status`, `--volume VAL`, `--mini`, `--raise`, `--quit`, `--status [--json]`, `--version`.
- **Omarchy & Hyprland integration**: optional **Window-aware presets** (listens to Hyprland's `.socket2.sock` `activewindow>>` events to switch presets automatically per focused window class), optional **Pause on screen lock** (event-driven `org.freedesktop.login1` D-Bus listener that pauses on lock/sleep and resumes on unlock), an Omarchy bar widget plugin, and a ready-to-use Omarchy menu extension snippet (`share/omarchy-menu.jsonc`).
- **Look and feel ("the app is the backdrop")**: full-window generative living scene driven by active sound layers (capped at ~26–30 fps while playing and visible, 0% idle CPU when paused/hidden, static gradient when **Reduce motion** or OS reduced-motion preference is active), quiet header + split Library/Mix workspace (collapsing to Mix/Library tabs down to 380 px), centered **Now** transport hero, horizontal **Scenes** strip with live miniature previews and ~1 s crossfades, `56 px` interactive fill-bar **Layers** with Mute/Solo/Remove and collapsible **Shape** (Pan & Distance) drawers, fuzzy **Command Palette** (`Ctrl+K` / `/`), and slim **Mini mode** (`Shift+M` / `--mini`).
- **Living sound**: optional **Drift mode** (gently wanders active volumes within ±10%), optional **Random one-shots** (distant thunder, bird call, cricket burst with intensity & per-event toggles), **Surprise me** (`R` / `--random`), and clipboard mix sharing (`backdrop://...` export/import & `--import`).
- **Audio controls**: hidden-by-default per-lane **Shape** shelf for **Pan** (`L`/`R`) and **Distance** (low-pass) controls, global **Warmth** tone filter in the overflow menu, and optional **MPRIS2 ducking** (smoothly lowers Backdrop while another media player plays over D-Bus).
- **State persistence**: atomically saves your mix, volumes, autoplay preference, and window size to `$XDG_CONFIG_HOME/backdrop/state.json`. Restores paused by default unless Autoplay is enabled.

## Keyboard Shortcuts

| Key | Action |
|---|---|
| `Space` | Play or pause |
| `Ctrl+K` / `/` | Open Command Palette (add sound, switch scenes, run actions) |
| `1`–`9` | Toggle active layer `1`–`9` |
| `Ctrl+1`–`9` / `P` | Switch scene presets |
| `M` | Mute or unmute master |
| `Shift+M` | Toggle mini mode |
| `Left` / `Right` / `H` / `L` | Adjust focused layer volume (±5%) |
| `Home` / `End` | Set focused layer volume to 0% / 100% |
| `+` / `-` | Adjust master volume |
| `R` | Surprise me (random compatible mix) |
| `A` | Add custom sound |
| `X` | Stop and clear all active sounds |
| `T` | Open or close sleep timer |
| `O` | Open or close focus session |
| `N` | Toggle dark Sleep mode |
| `B` | Open or close breathing guide |
| `?` | Show or hide shortcuts |
| `Q` | Quit |

## Build & Install

Requires **Qt 6.10 or newer** (for `QSortFilterProxyModel::beginFilterChange`/`endFilterChange`) and `libsndfile`.

Dependencies on Arch / Omarchy (all pre-installed on Omarchy):
`base-devel`, `cmake`, `qt6-base`, `qt6-declarative`, `qt6-multimedia`, `qt6-svg`, `qt6-wayland`, `libsndfile`.

```bash
# Build
./bin/build

# Run offscreen tests
./bin/test

# Install per-user to ~/.local (adds Backdrop to the launcher and installs the Omarchy bar plugin if Omarchy is present)
./install.sh

# Or install system-wide to /usr/local
./install.sh --system
```

### Uninstall

```bash
# Remove Backdrop and the Omarchy bar plugin (pass --system for a system-wide install)
./install.sh --uninstall

# Remove Backdrop and delete saved state (~/.config/backdrop) and custom sounds (~/.local/share/backdrop)
./install.sh --purge
```

### Omarchy Bar Plugin

`./install.sh` automatically installs the `sumit.backdrop` bar widget plugin to `~/.config/omarchy/plugins/sumit.backdrop` when Omarchy is detected. Enable it on your bar with:

```bash
omarchy plugin enable sumit.backdrop
```

The bar widget shows live playback status, sleep timer countdown, and focus-session stage:
- **Left-click**: Play / pause
- **Middle-click**: Stop and clear all active sounds (`--stop`)
- **Right-click**: Show and focus Backdrop (`--raise`)
- **Scroll**: Adjust master volume (`--volume +5` / `-5`)
- **Shift + Scroll**: Cycle saved presets (`--preset-next` / `--preset-prev`)

### Omarchy Menu Extension

A ready-to-use menu extension snippet is included at [`share/omarchy-menu.jsonc`](share/omarchy-menu.jsonc). Merge its entries into `~/.config/omarchy/extensions/omarchy-menu.jsonc` (it hot-reloads on save) to control Backdrop directly from the Omarchy menu (`Super+Alt+Space`).

### Run from Source

```bash
./build/backdrop
```

## Hyprland Keybinding & Window Rules

Bind a key in `~/.config/hypr/bindings.lua` to toggle Backdrop playback from anywhere:

```lua
o.bind("SUPER ALT, B", "Toggle Backdrop", "exec", "backdrop --toggle")
```

To float Backdrop neatly (recommended if you use Mini mode with `backdrop --mini` or `Shift+M`), add a window rule in `~/.config/hypr/windows.conf`:

```ini
windowrulev2 = float, class:^(backdrop)$
windowrulev2 = center, class:^(backdrop)$
```

## Contributing Translations

Translations live in `src/i18n/<code>.json`, keyed by the canonical English strings in `src/i18n/en.json`. To add a language:

1. Copy `src/i18n/en.json` to `src/i18n/<code>.json` and translate the values (keeping `%1`, `%Ln`, and CLDR plural categories for counted strings).
2. Register the file in `src/resources.qrc`.
3. Add `Name[<code>]` and `Comment[<code>]` to `share/backdrop.desktop`.
4. Run `./bin/test` — the catalog tests automatically verify every key, placeholder, and plural form.

## Sound Credits

All bundled audio files are strictly **CC0 1.0 Universal** or **Public Domain**. See [`sounds/LICENSES.md`](sounds/LICENSES.md) for the full source URL, author, license, and verification date of every sound.

## License

GPL-3.0-or-later. See [`LICENSE`](LICENSE) and [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
