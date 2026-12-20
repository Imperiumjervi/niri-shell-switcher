# Adaptador iNiR para niri-shell-switcher (solo nivel usuario, systemd --user).
# Nunca modifica ~/.config/quickshell/inir ni ~/.config/systemd/user/inir.service.

set -g INIR_UNIT "inir.service"
set -g INIR_CONFIG_DIR "$HOME/.config/quickshell/inir"
set -g INIR_UNIT_FILE "$HOME/.config/systemd/user/$INIR_UNIT"

function adapter_meta
    echo "NAME=inir"
    echo "DISPLAY_NAME=iNiR"
    echo "DESCRIPTION=Shell Quickshell gestionada por systemd --user"
    echo "ICON=$PROJECT_ROOT/assets/logos/inir.svg"
    echo "RUNTIME=systemd-user"
    echo "EXCLUSIVE_DBUS=1"
    echo "CONFIG_DIR=$INIR_CONFIG_DIR"
    echo "GUARD_FLAG=block-inir"
end

function adapter_check
    set -l missing
    if not command -q systemctl
        set -a missing "falta binario systemctl"
    end
    if not test -d "$INIR_CONFIG_DIR"
        set -a missing "falta directorio $INIR_CONFIG_DIR"
    end
    if not test -f "$INIR_UNIT_FILE"; and not test -L "$INIR_UNIT_FILE"
        if not systemctl --user cat "$INIR_UNIT" >/dev/null 2>&1
            set -a missing "falta unidad $INIR_UNIT"
        end
    end
    if test (count $missing) -gt 0
        string join "; " -- $missing
        return 1
    end
    return 0
end

function adapter_status
    rt_systemd_status "$INIR_UNIT"
end

function adapter_start
    rt_systemd_start "$INIR_UNIT"
end

function adapter_is_ready
    rt_systemd_is_ready "$INIR_UNIT"
end

function adapter_stop
    rt_systemd_stop "$INIR_UNIT"
end

function adapter_action
    set -l action $argv[1]
    switch "$action"
        case "launcher"
            inir overview toggle
        case "lock"
            inir lock activate
        case "settings"
            inir settings
        case "screenshot"
            inir region menu
        case "window-switcher"
            set -l dir "next"
            if test (count $argv) -ge 2; and test "$argv[2]" = "previous"
                set dir "previous"
            end
            inir altSwitcher "$dir"
        case "osd"
            echo "inir: accion 'osd' no tiene equivalente directo (usa inir audio/brightness)." >&2
            return 1
        case "clip" "clipboard" "launcher-clip"
            inir clipboard toggle
        case "gallery" "wallpaper"
            inir wallpaperSelector toggle
        case "power" "session"
            inir session toggle
        case "rec" "record"
            inir region recordWithSound
        case "close-window"
            inir close-window
        case "media"
            set -l sub "playPause"
            if test (count $argv) -ge 2
                switch "$argv[2]"
                    case "play-pause" "playPause" "toggle"
                        set sub "playPause"
                    case "next"
                        set sub "next"
                    case "prev" "previous"
                        set sub "previous"
                end
            end
            inir mpris "$sub"
        case "audio"
            set -l sub "mute"
            if test (count $argv) -ge 2
                set sub "$argv[2]"
            end
            inir audio "$sub"
        case "brightness"
            set -l sub "increment"
            if test (count $argv) -ge 2
                set sub "$argv[2]"
            end
            inir brightness "$sub"
        case "*"
            echo "inir: accion '$action' no soportada." >&2
            return 1
    end
end
