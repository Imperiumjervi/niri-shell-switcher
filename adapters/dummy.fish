# Adaptador dummy QML para pruebas seguras de niri-shell-switcher.

set -g DUMMY_CONFIG_DIR "$PROJECT_ROOT/tests/dummy-shell"

function adapter_meta
    echo "NAME=dummy"
    echo "DISPLAY_NAME=Dummy"
    echo "DESCRIPTION=Shell QML minima para pruebas"
    echo "ICON=$PROJECT_ROOT/assets/logos/dummy.svg"
    echo "RUNTIME=quickshell"
    echo "EXCLUSIVE_DBUS=0"
    echo "CONFIG_DIR=$DUMMY_CONFIG_DIR"
end

function adapter_check
    set -l missing
    if not test -d "$DUMMY_CONFIG_DIR"
        set -a missing "falta $DUMMY_CONFIG_DIR"
    else if not test -f "$DUMMY_CONFIG_DIR/shell.qml"
        set -a missing "falta $DUMMY_CONFIG_DIR/shell.qml"
    end
    if not rt_quickshell_bin >/dev/null
        set -a missing "falta binario qs o quickshell"
    end
    if test (count $missing) -gt 0
        string join "; " -- $missing
        return 1
    end
    return 0
end

function adapter_status
    rt_quickshell_status dummy "$DUMMY_CONFIG_DIR"
end

function adapter_start
    adapter_check >/dev/null
    or return 1
    rt_quickshell_start dummy "$DUMMY_CONFIG_DIR" (_rt_log_dir)"/dummy.log"
end

function adapter_is_ready
    rt_quickshell_is_ready dummy "$DUMMY_CONFIG_DIR" 2
end

function adapter_stop
    rt_quickshell_stop dummy "$DUMMY_CONFIG_DIR"
end

function adapter_action
    set -l action $argv[1]
    echo "dummy: accion $action no soportada." >&2
    return 1
end
