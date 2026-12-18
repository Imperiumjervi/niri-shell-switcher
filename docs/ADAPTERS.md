# Adapter Guide (`adapters/<name>.fish`)

Each desktop shell integrates as a standalone `fish` file in `adapters/<name>.fish` (user-level only: no `sudo`, no broad `pkill`, and no bash heredocs). Use `adapters/_template.fish` as a starting point.

## Metadata (`adapter_meta`)

Print `KEY=VALUE` pairs:

| Key | Required | Description |
| --- | --- | --- |
| `NAME` | Yes | Unique identifier (matches the filename without `.fish`). |
| `DISPLAY_NAME` | Yes | Human-readable name displayed in `list` and `menu`. |
| `DESCRIPTION` | No | Short summary shown in the visual picker. |
| `ICON` | No | Absolute path to an `.svg`/`.png` logo (fallback: `assets/logos/default.svg`). |
| `RUNTIME` | Yes | `binary`, `systemd-user`, `quickshell`, or `stack`. |
| `EXCLUSIVE_DBUS` | Yes | `1` (Mode B: stop previous shell before starting) or `0` (Mode A: parallel start). |
| `CONFIG_DIR` | No | Shell-specific user configuration directory. |
| `GUARD_FLAG` | No | Filename inside `$RUNTIME_DIR` managed centrally by `lib/transition.fish` to prevent external reactivation while another shell is active (e.g. `block-inir`). |

## Required Functions

- `adapter_meta`: prints the metadata keys above.
- `adapter_check`: validates required binaries and paths (100% read-only; returns `0` if installed).
- `adapter_status`: prints `MODE=`, `UNIT=`, `PID=` and returns `0` if currently running.
- `adapter_start`: launches the shell detached and prints its exact PID (when applicable).
- `adapter_is_ready`: returns `0` once the shell responds (polled up to a 10 s timeout).
- `adapter_stop`: stops the shell cleanly via `systemd --user` or exact validated PID.
- `adapter_action <action>`: delegates `launcher`, `lock`, `settings`, `screenshot`, `osd`, and `window-switcher`.

## Reusable Runtime Helpers (`lib/runtime.fish`)

- **binary**: `rt_binary_status`, `rt_binary_start`, `rt_binary_is_ready`, `rt_binary_stop`.
- **systemd-user**: `rt_systemd_status`, `rt_systemd_start`, `rt_systemd_is_ready`, `rt_systemd_stop`.
- **quickshell**: `rt_quickshell_bin`, `rt_quickshell_status`, `rt_quickshell_start`, `rt_quickshell_is_ready`, `rt_quickshell_stop`.
- **stack**: `rt_stack_init`, `rt_stack_add_pid`, `rt_stack_add_unit`, `rt_stack_status`, `rt_stack_is_ready`, `rt_stack_stop` (stops components in reverse startup order).
