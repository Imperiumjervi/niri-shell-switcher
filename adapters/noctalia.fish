# Adaptador Noctalia v5 para niri-shell-switcher (binario nativo, nivel usuario).
# Usa helpers de lib/runtime.fish; sin referencias a otras shells ni pkill amplios.

set -g NOCTALIA_CONFIG_DIR "$HOME/.config/noctalia"
set -g NOCTALIA_REGEX '(^|/)noctalia([[:space:]]*$|[[:space:]]+-d|[[:space:]]+--daemon)'

function adapter_meta
    echo "NAME=noctalia"
    echo "DISPLAY_NAME=Noctalia"
    echo "DESCRIPTION=Shell nativa ligera (v5)"
    echo "ICON=/usr/share/noctalia/assets/noctalia.svg"
    echo "RUNTIME=binary"
    echo "EXCLUSIVE_DBUS=1"
    echo "CONFIG_DIR=$NOCTALIA_CONFIG_DIR"
end

function adapter_check
    set -l missing
    if not command -q noctalia
        set -a missing "falta binario noctalia"
    end
    if not command -q setsid
        set -a missing "falta binario setsid"
    end
    if test (count $missing) -gt 0
        string join "; " -- $missing
        return 1
    end
    return 0
end

function adapter_status
    rt_binary_status noctalia "$NOCTALIA_REGEX"
end

function adapter_start
    adapter_check >/dev/null
    or return 1
    set -l bin (command -v noctalia 2>/dev/null)
    rt_binary_start noctalia "$NOCTALIA_REGEX" (_rt_log_dir)"/noctalia.log" "$bin"
end

function adapter_is_ready
    rt_binary_is_ready noctalia "$NOCTALIA_REGEX" 0 -- noctalia msg status
end

function adapter_stop
    rt_binary_stop noctalia "$NOCTALIA_REGEX"
end

function adapter_action
    set -l action $argv[1]
    switch "$action"
        case "launcher"
            noctalia msg panel-toggle launcher
        case "lock"
            noctalia msg session lock
        case "settings"
            noctalia msg settings-toggle
        case "screenshot"
            noctalia msg screenshot-region
        case "osd"
            noctalia msg osd-toggle
        case "window-switcher"
            noctalia msg window-switcher
        case "*"
            echo "noctalia: accion '$action' no soportada." >&2
            return 1
    end
end
