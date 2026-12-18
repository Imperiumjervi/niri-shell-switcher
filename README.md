# niri-shell-switcher

Runtime-agnostic desktop shell switcher for [Niri](https://github.com/YaLTeR/niri) written in clean `fish`, with a pluggable [Quickshell](https://quickshell.outfoxxed.me/) visual picker, automatic launcher fallbacks, IPC health-checks with rollback, and user-level `systemd` persistence.

## Preview

### Default Theme (`default` — GRUB-inspired / Minimal)

![Default Theme Preview](assets/preview/default.gif)

> Full MP4 clip: [assets/preview/default.mp4](assets/preview/default.mp4)  
> Live round-trip (`iNiR ↔ Noctalia`) triggered via `Mod+Alt+S` using the default minimal theme.

### Custom Extra Theme (`p3r` — Persona 3 Reload inspired)

![Custom P3R Theme Preview](assets/preview/p3r.gif)

> Full MP4 clip: [assets/preview/p3r.mp4](assets/preview/p3r.mp4)  
> Live round-trip (`iNiR ↔ Noctalia`) using the optional `p3r` extra selectable during `./install.sh`. Ships with a deep blue gradient by default (no copyrighted media in the repo) and supports any local image or `.mp4`/`.webm` video background via `~/.config/niri-shell-switcher/ui.json`.

## Features

- **Runtime-agnostic multishell architecture:** Not tied to Quickshell. Reusable runtime helpers in `lib/runtime.fish` support:
  - `binary` — native standalone shells (e.g. Noctalia v5, Rust shells) managed by exact validated PID and `setsid --fork`.
  - `systemd-user` — user services (e.g. iNiR via `inir.service`).
  - `stack` — multi-component shells (e.g. Waybar + SwayNC) with ordered teardown.
  - `quickshell` — Quickshell configs as just another runtime.
- **Safe transitions & automatic rollback:**
  - Atomic `flock -o` lockfile (`$XDG_RUNTIME_DIR/niri-shell-switcher/switch.lock`) preventing concurrent switches and fd leaks.
  - **Mode A** (parallel start → readiness check → stop previous) and **Mode B** (`EXCLUSIVE_DBUS=1`: stop previous → start target → 10 s IPC/process readiness check → automatic rollback on failure).
  - Never touches Niri, SDDM, or internal shell configs; never uses broad `pkill`.
- **Decoupled `GUARD_FLAG` protection:** Adapters can declare an optional `GUARD_FLAG` (e.g. `block-inir`) managed centrally by `lib/transition.fish` to prevent external shortcuts from accidentally reactivating an inactive shell.
- **Pluggable Quickshell picker + built-in themes + fallbacks:**
  - Full-screen `WlrLayer.Overlay` picker (`ui/picker/shell.qml`) with two built-in themes selectable during first install:
    - `default` — neutral GRUB-style dark panel (pure `#000000` or custom image/video).
    - `p3r` *(optional extra)* — Persona 3 Reload-inspired angled crimson/cyan UI (deep submerged blue gradient by default, or bring your own local image/video background).
  - Supports custom external themes in `~/.config/niri-shell-switcher/themes/<theme>/Theme.qml` without modifying the repository.
  - Automatic fallback chain: `qs` → `rofi` (with icons) → `fuzzel` (with icons) → `fzf`.
- **Clean session persistence:** `systemd/niri-shell-switcher-boot.service` (`Type=oneshot`, `RemainAfterExit=yes`) wired only under `niri.service.wants/` without affecting `umbriel` or `hyprland`.

## Project Structure

```text
niri-shell-switcher/
├── install.sh                        # Portable POSIX sh wrapper -> scripts/install.fish
├── bin/
│   └── niri-shell-switcher.fish      # Main CLI entrypoint
├── lib/
│   ├── state.fish                    # Lockfile, runtime/persistent state, adapter loader
│   ├── runtime.fish                  # Reusable helpers (binary, systemd-user, stack, quickshell)
│   ├── transition.fish               # Mode A/B switching, timeout, rollback, GUARD_FLAG, boot
│   └── menu.fish                     # Visual picker launcher (qs, rofi, fuzzel, fzf)
├── adapters/
│   ├── inir.fish                     # iNiR adapter (systemd --user)
│   ├── noctalia.fish                 # Noctalia v5 adapter (native binary + IPC)
│   ├── dummy.fish                    # Minimal QML test adapter
│   └── _template.fish                # Starter template for binary and stack shells
├── ui/
│   ├── picker/shell.qml              # Pluggable Quickshell picker host
│   └── themes/
│       ├── default/                  # Default neutral GRUB-style theme (+ conditional VideoBg)
│       └── p3r/                      # Optional Persona 3 Reload-inspired theme (no copyrighted media)
├── assets/
│   ├── logos/                        # Minimalist SVG shell logos
│   └── preview/                      # Demo GIF and MP4
├── systemd/
│   └── niri-shell-switcher-boot.service
├── scripts/
│   ├── install.fish                  # Interactive user-level installer (--dry-run, --non-interactive, --theme)
│   ├── backup.fish                   # Timestamped backup helper
│   └── restore.fish                  # Restore helper
└── docs/
    ├── ADAPTERS.md                   # Adapter contract and runtime helpers guide
    ├── SPEC.md                       # Architecture and safety specification
    ├── ui.json.example               # Visual picker & theme configuration example
    └── niri-keybinds.kdl.example     # Agnostic Niri keybind snippets
```

## Quick Install

Requirements: `fish`, `util-linux` (`flock`, `setsid`), `systemd` (`--user`), and optionally `quickshell` (`qs`), `rofi`, `fuzzel`, `fzf`, or `notify-send`.

```sh
git clone https://github.com/Imperiumjervi/niri-shell-switcher.git
cd niri-shell-switcher

# Interactive first-time install (lets you pick default or p3r theme + optional background)
./install.sh

# Non-interactive or preview examples
./install.sh --dry-run --non-interactive --theme p3r
./scripts/install.fish --non-interactive --theme default
```

The installer never modifies `~/.config/niri/` or existing shell units automatically. Optional manual steps (enabling `niri.service.wants/`, adding a `99-switcher-guard.conf` drop-in, and pasting keybinds) are printed at the end of the install.

## CLI Usage

```fish
# Open visual picker (Quickshell default, auto-fallback to rofi/fuzzel/fzf)
niri-shell-switcher menu
niri-shell-switcher menu --theme p3r
niri-shell-switcher menu --backend fuzzel
niri-shell-switcher menu --theme default --all

# Inspect shells and current state
niri-shell-switcher list
niri-shell-switcher status

# Switch shells safely (supports --dry-run)
niri-shell-switcher switch --dry-run noctalia
niri-shell-switcher switch noctalia
niri-shell-switcher switch inir

# Delegate agnostic actions to the active shell (for Niri keybinds)
niri-shell-switcher action launcher
niri-shell-switcher action lock
niri-shell-switcher action settings
niri-shell-switcher action screenshot
niri-shell-switcher action window-switcher

# Session boot (used by niri-shell-switcher-boot.service)
niri-shell-switcher boot --dry-run
```

## Customization & Documentation

- **Picker theme & custom background:** Edit `~/.config/niri-shell-switcher/ui.json` (see [docs/ui.json.example](docs/ui.json.example)). You can pick `"default"`, `"p3r"`, or your own theme in `~/.config/niri-shell-switcher/themes/<name>/Theme.qml`, and set `"backgroundMode"` to `"solid"`, `"image"`, or `"video"` with `"backgroundPath"` pointing to any local image or `.mp4`/`.webm` file.
- **Niri keybinds:** Copy the agnostic snippets from [docs/niri-keybinds.kdl.example](docs/niri-keybinds.kdl.example) into your Niri binds file (e.g. `~/.config/niri/config.d/70-binds.kdl`).
- **Adding new shells:** See [docs/ADAPTERS.md](docs/ADAPTERS.md) and [adapters/_template.fish](adapters/_template.fish) for `binary`, `systemd-user`, `quickshell`, and `stack` (e.g. Waybar + SwayNC) examples.

## Credits & Inspiration

- **Conceptual inspiration:** [`0xatrilla/shell-switcher`](https://github.com/0xatrilla/shell-switcher) — TUI manager for switching Quickshell configurations on Hyprland and Niri.
- **Ecosystem & tools:** [Niri](https://github.com/YaLTeR/niri), [Quickshell](https://quickshell.outfoxxed.me/), [iNiR](https://github.com/snowarch/iNiR), Noctalia, `fuzzel`, `rofi`, and `fish`.

## License

[MIT](LICENSE)
