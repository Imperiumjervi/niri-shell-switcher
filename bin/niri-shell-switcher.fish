#!/usr/bin/env fish
# niri-shell-switcher: CLI agnostica del runtime para alternar shells en niri.
# Referencia: docs/SPEC.md

set -g ORIG_ARGV $argv
set -g SCRIPT_PATH (realpath (status filename))
set -g PROJECT_ROOT (dirname (dirname "$SCRIPT_PATH"))
set -g LIB_DIR "$PROJECT_ROOT/lib"
set -g ADAPTERS_DIR "$PROJECT_ROOT/adapters"
set -g LOG_DIR "$PROJECT_ROOT/logs"
set -g LOG_FILE "$LOG_DIR/switcher.log"

set -g STATE_DIR "$HOME/.local/state/niri-shell-switcher"
set -g CURRENT_FILE "$STATE_DIR/current"
set -g DEFAULT_SHELL "inir"
set -g READY_TIMEOUT 10

if set -q XDG_RUNTIME_DIR; and test -n "$XDG_RUNTIME_DIR"
    set -g RUNTIME_DIR "$XDG_RUNTIME_DIR/niri-shell-switcher"
else
    set -g RUNTIME_DIR "/tmp/niri-shell-switcher-"(id -u)
end
set -g LOCK_FILE "$RUNTIME_DIR/switch.lock"
set -g ACTIVE_STATE_FILE "$RUNTIME_DIR/active.state"

source "$LIB_DIR/state.fish"
source "$LIB_DIR/runtime.fish"
source "$LIB_DIR/transition.fish"
source "$LIB_DIR/menu.fish"

function _usage
    echo "Uso: niri-shell-switcher.fish <subcomando> [opciones]"
    echo ""
    echo "Subcomandos:"
    echo "  list                         Lista adaptadores disponibles y estado de instalacion."
    echo "  status                       Muestra shell activa, PID/unidad y estado persistente."
    echo "  switch [--dry-run] <shell>   Cambia a la shell indicada con transicion segura."
    echo "  boot [--dry-run]             Arranca la shell persistente (fallback: $DEFAULT_SHELL)."
    echo "  menu [opciones]              Abre selector visual (--all, --backend auto|qs|rofi|fuzzel|fzf, --theme <nombre>)."
    echo "  action <accion>              Delega una accion al adaptador activo."
end

function cmd_list
    set -l names (_list_adapter_names)
    if test (count $names) -eq 0
        echo "No se encontraron adaptadores en $ADAPTERS_DIR."
        return 0
    end

    for name in $names
        if _load_adapter "$name"
            set -l meta (adapter_meta 2>/dev/null)
            set -l display (_kv_get DISPLAY_NAME $meta)
            set -l runtime (_kv_get RUNTIME $meta)
            set -l dbus (_kv_get EXCLUSIVE_DBUS $meta)
            set -l label "$name"
            if test -n "$display"; and test "$display" != "$name"
                set label "$name ($display)"
            end
            set -l check_msg (adapter_check 2>&1)
            if test $status -eq 0
                printf "%s | runtime=%s | exclusive_dbus=%s | instalado\n" "$label" "$runtime" "$dbus"
            else
                set -l detail (string join "; " -- $check_msg)
                if test -n "$detail"
                    printf "%s | runtime=%s | exclusive_dbus=%s | no instalado (%s)\n" "$label" "$runtime" "$dbus" "$detail"
                else
                    printf "%s | runtime=%s | exclusive_dbus=%s | no instalado\n" "$label" "$runtime" "$dbus"
                end
            end
        end
    end
end

function cmd_status
    set -l active_lines (_detect_active)
    set -l active_rc $status
    set -l active_shell "ninguna"
    set -l mode "-"
    set -l unit "-"
    set -l pid "-"
    if test $active_rc -eq 0
        set active_shell (_kv_get ACTIVE_SHELL $active_lines)
        set -l m (_kv_get MODE $active_lines)
        set -l u (_kv_get UNIT $active_lines)
        set -l p (_kv_get PID $active_lines)
        if test -n "$m"; set mode "$m"; end
        if test -n "$u"; set unit "$u"; end
        if test -n "$p"; set pid "$p"; end
    end

    set -l persisted (_read_current)
    if test $status -ne 0
        set persisted "no definido (fallback: $DEFAULT_SHELL)"
    end

    set -l runtime_info "ausente"
    if test -f "$ACTIVE_STATE_FILE"
        set runtime_info "$ACTIVE_STATE_FILE"
    end

    echo "ACTIVE_SHELL=$active_shell"
    echo "MODE=$mode"
    echo "UNIT=$unit"
    echo "PID=$pid"
    echo "PERSISTENT=$persisted"
    echo "RUNTIME_STATE=$runtime_info"
end

function cmd_switch
    set -l dry_run 0
    set -l target ""

    for arg in $argv
        switch "$arg"
            case "--dry-run"
                set dry_run 1
            case "-*"
                echo "Error: opcion desconocida '$arg'." >&2
                return 2
            case "*"
                if test -n "$target"
                    echo "Error: se esperaba un solo nombre de shell." >&2
                    return 2
                end
                set target "$arg"
        end
    end

    if test -z "$target"
        echo "Error: falta el nombre de la shell destino." >&2
        _usage >&2
        return 2
    end

    if not _valid_name "$target"
        echo "Error: nombre de shell invalido '$target'." >&2
        return 2
    end

    if test "$dry_run" = "1"
        _do_switch 1 "$target"
    else
        _with_lock _do_switch 0 "$target"
    end
end

function cmd_boot
    set -l dry_run 0
    for arg in $argv
        switch "$arg"
            case "--dry-run"
                set dry_run 1
            case "*"
                echo "Error: opcion desconocida '$arg'." >&2
                return 2
        end
    end

    if test "$dry_run" = "1"
        _do_boot 1
    else
        _with_lock _do_boot 0
    end
end

function cmd_action
    set -l action $argv[1]
    if test -z "$action"
        echo "Error: falta la accion (launcher, lock, clipboard, settings, osd)." >&2
        return 2
    end
    set -e argv[1]

    set -l active_lines (_detect_active)
    if test $status -ne 0
        echo "Error: no hay ninguna shell activa." >&2
        return 1
    end
    set -l active_shell (_kv_get ACTIVE_SHELL $active_lines)
    if not _load_adapter "$active_shell"
        echo "Error: no se pudo cargar el adaptador activo '$active_shell'." >&2
        return 1
    end
    adapter_action "$action" $argv
end

function main
    if test (count $argv) -eq 0
        _usage
        return 0
    end

    set -l sub $argv[1]
    set -e argv[1]

    switch "$sub"
        case "list"
            cmd_list $argv
        case "status"
            cmd_status $argv
        case "switch"
            cmd_switch $argv
        case "boot"
            cmd_boot $argv
        case "menu"
            cmd_menu $argv
        case "action"
            cmd_action $argv
        case "-h" "--help" "help"
            _usage
        case "*"
            echo "Error: subcomando desconocido '$sub'." >&2
            _usage >&2
            return 2
    end
end

main $argv
