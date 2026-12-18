# Technical Specification: niri-shell-switcher

## 1. Architecture Principles
- **User-level only:** no `sudo`, never modifies SDDM, never alters internal shell configs, and never edits `~/.config/niri/config.kdl` or `config.d/*` automatically.
- **Runtime-agnostic core:** manages atomic locking, runtime/persistent state, logs, 10 s readiness timeout, `GUARD_FLAG` isolation, and automatic rollback without depending on Quickshell.
- **Self-contained shells:** each shell integrates via an adapter in `adapters/<name>.fish` (`binary`, `systemd-user`, `quickshell`, or multi-component `stack`).
- **Extensibility:** designed to support local manifest-based auto-discovery without modifying the core transition engine.

## 2. State, Locking, and Logs
- **Persistent state (across sessions):** `~/.local/state/niri-shell-switcher/current` (selected adapter name; fallback: `inir`).
- **Runtime directory (per session):** `$XDG_RUNTIME_DIR/niri-shell-switcher/`
  - `switch.lock`: exclusive lockfile acquired via `flock -o -n` (stores switcher PID and timestamp; prevents concurrent runs and fd inheritance).
  - `active.state`: `KEY=VALUE` file with `ACTIVE_SHELL`, `MODE` (`systemd-user` or `pid`), `PID`, `UNIT`, and `UPDATED_AT`.
  - Optional `<GUARD_FLAG>` files (e.g. `block-inir`) managed by `lib/transition.fish`.
- **Project logs:** `<project_root>/logs/switcher.log` (and per-adapter logs such as `noctalia.log` or `picker.log`).

## 3. CLI Interface (`fish`)
- `niri-shell-switcher list`: lists available adapters, display names, runtimes, and installation status.
- `niri-shell-switcher status`: shows active shell, PID/unit, runtime state, and persistent selection.
- `niri-shell-switcher switch [--dry-run] <shell>`: switches to the target shell using the safe transition protocol.
- `niri-shell-switcher boot [--dry-run]`: reads persistent state and starts only that shell (fallback: `inir`).
- `niri-shell-switcher menu [--all] [--backend auto|qs|rofi|fuzzel|fzf] [--theme <name>]`: opens the pluggable visual picker with automatic launcher fallbacks.
- `niri-shell-switcher action <action>`: delegates an agnostic action (`launcher`, `lock`, `settings`, `screenshot`, `osd`, `window-switcher`) to the active adapter.

## 4. Adapter Contract (`adapters/<name>.fish`)
Each adapter exposes seven functions without global side effects outside its own config:
- `adapter_meta`: declares `NAME`, `DISPLAY_NAME`, `DESCRIPTION`, `ICON`, `RUNTIME`, `EXCLUSIVE_DBUS` (`0|1`), `CONFIG_DIR`, and optional `GUARD_FLAG`.
- `adapter_check`: validates binaries and paths (100% read-only).
- `adapter_status`: returns `0` if running and prints `MODE`, `UNIT`, and exact `PID`.
- `adapter_start`: launches the shell detached and prints its exact PID or confirms the `systemd --user` unit.
- `adapter_is_ready`: verifies health (live validated process + expected IPC/service response) within the 10 s timeout.
- `adapter_stop`: stops cleanly (`systemctl --user stop` or `SIGTERM`/`SIGKILL` to the exact validated PID; broad `pkill` is forbidden).
- `adapter_action <action>`: optional mapping for agnostic Niri keybinds.

## 5. Safe Transition Protocol & D-Bus Isolation
0. **Pre-flight:** acquire `switch.lock`, validate `adapter_check` for the target, and verify that target differs from the active shell.
1. **Mode A (default, parallel start):**
   - Clear target `GUARD_FLAG` (if any) and start target with `adapter_start`.
   - Wait for `adapter_is_ready` (10 s max timeout).
   - On success: set origin `GUARD_FLAG`, stop previous shell with `adapter_stop`, apply other adapters' `GUARD_FLAG`s, and save `current` and `active.state`.
   - On failure/timeout: stop only the new target (immediate rollback) and leave the previous shell intact.
2. **Mode B (when `EXCLUSIVE_DBUS=1` because the target cannot share `org.freedesktop.Notifications` or `org.kde.StatusNotifierWatcher`):**
   - Confirm target `adapter_check` and rollback availability for the origin shell.
   - Set origin `GUARD_FLAG` and stop the previous shell cleanly (abort without starting target if stop fails).
   - Clear target `GUARD_FLAG`, start target, and wait for `adapter_is_ready` (10 s timeout).
   - On failure/timeout: clean up target, clear origin `GUARD_FLAG`, immediately roll back to the previous adapter, and verify readiness.
3. **Teardown:** log the outcome to `logs/switcher.log` and release `switch.lock`.

## 6. Shared Services & Isolation
- **Audited shared services:** `org.freedesktop.Notifications`, `org.kde.StatusNotifierWatcher`, Polkit agent, wallpaper, lock/idle, OSD, clipboard (`wl-paste` / `ext_data_control_manager_v1`), and Alt+Tab window switching.
- **iNiR adapter:** controlled via `systemctl --user start/stop inir.service` with `GUARD_FLAG=block-inir`; never edits `~/.config/quickshell/inir` or `~/.config/systemd/user/inir.service`.
- **Noctalia adapter:** native user binary (`noctalia`) with its own config in `~/.config/noctalia`, detached via `setsid --fork`, verified via `noctalia msg status`, and stopped by exact validated PID.
- **Niri keybinds:** `docs/niri-keybinds.kdl.example` provides ready-to-paste agnostic snippets for manual inclusion.

## 7. Session Persistence
- User service `systemd/niri-shell-switcher-boot.service` (`Type=oneshot`, `RemainAfterExit=yes`, `PartOf=niri.service`, `After=niri.service`).
- Executes `%h/.local/bin/niri-shell-switcher boot` to launch only the persisted shell from `~/.local/state/niri-shell-switcher/current`.
- Wired exclusively via `~/.config/systemd/user/niri.service.wants/niri-shell-switcher-boot.service` so other compositors (`umbriel`, `hyprland`) remain unaffected.
