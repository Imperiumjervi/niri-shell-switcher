# Helpers de estado, bloqueo, logging y carga de adaptadores para niri-shell-switcher.

function _now_iso
    date -u "+%Y-%m-%dT%H:%M:%SZ"
end

function _log
    set -l level $argv[1]
    set -e argv[1]
    set -l msg (string join " " -- $argv)
    mkdir -p "$LOG_DIR" 2>/dev/null
    printf "%s [%s] [pid=%s] %s\n" (_now_iso) "$level" "$fish_pid" "$msg" >> "$LOG_FILE" 2>/dev/null
end

function _kv_get
    set -l key $argv[1]
    set -e argv[1]
    for line in $argv
        if string match -q -- "$key=*" "$line"
            string replace -- "$key=" "" "$line"
            return 0
        end
    end
    return 1
end

function _valid_name
    string match -qr '^[a-zA-Z0-9_-]+$' -- "$argv[1]"
end

function _list_adapter_names
    for file in "$ADAPTERS_DIR"/*.fish
        if test -f "$file"
            set -l base (basename "$file" .fish)
            if test "$base" != "_template"
                echo "$base"
            end
        end
    end | sort
end

function _load_adapter
    set -l name $argv[1]
    if not _valid_name "$name"
        return 1
    end
    set -l file "$ADAPTERS_DIR/$name.fish"
    if not test -f "$file"
        return 1
    end
    for fn in adapter_meta adapter_check adapter_status adapter_start adapter_is_ready adapter_stop adapter_action
        functions -e $fn
    end
    source "$file"
end

function _read_current
    if test -f "$CURRENT_FILE"
        set -l val (string trim -- (head -n 1 "$CURRENT_FILE" 2>/dev/null))
        if test -n "$val"; and _valid_name "$val"
            echo "$val"
            return 0
        end
    end
    return 1
end

function _write_current
    set -l shell_name $argv[1]
    mkdir -p "$STATE_DIR"
    printf "%s\n" "$shell_name" > "$CURRENT_FILE"
end

function _read_active_state
    if test -f "$ACTIVE_STATE_FILE"
        cat "$ACTIVE_STATE_FILE" 2>/dev/null
        return 0
    end
    return 1
end

function _write_active_state
    set -l shell_name $argv[1]
    set -l mode $argv[2]
    set -l pid $argv[3]
    set -l unit $argv[4]
    mkdir -p "$RUNTIME_DIR"
    printf "ACTIVE_SHELL=%s\nMODE=%s\nPID=%s\nUNIT=%s\nUPDATED_AT=%s\n" \
        "$shell_name" "$mode" "$pid" "$unit" (_now_iso) > "$ACTIVE_STATE_FILE"
end

function _detect_active
    set -l hint ""
    set -l state_lines (_read_active_state)
    if test $status -eq 0
        set hint (_kv_get ACTIVE_SHELL $state_lines)
    end

    set -l candidates
    if test -n "$hint"
        set candidates $hint
    end
    for name in (_list_adapter_names)
        if not contains -- "$name" $candidates
            set -a candidates $name
        end
    end

    for name in $candidates
        if _load_adapter "$name"
            set -l out (adapter_status 2>/dev/null)
            if test $status -eq 0
                set -l mode (_kv_get MODE $out)
                set -l unit (_kv_get UNIT $out)
                set -l pid (_kv_get PID $out)
                echo "ACTIVE_SHELL=$name"
                echo "MODE=$mode"
                echo "UNIT=$unit"
                echo "PID=$pid"
                return 0
            end
        end
    end
    return 1
end

function _with_lock
    set -l target_fn $argv[1]
    set -e argv[1]

    if set -q NSS_LOCK_HELD
        printf "PID=%s\nTIMESTAMP=%s\n" "$fish_pid" (_now_iso) > "$LOCK_FILE"
        $target_fn $argv
        return $status
    end

    if not command -q flock
        _log ERROR "flock no esta disponible en PATH"
        echo "Error: flock no esta disponible en PATH." >&2
        return 1
    end

    if not mkdir -p "$RUNTIME_DIR"
        _log ERROR "No se pudo crear directorio runtime: $RUNTIME_DIR"
        echo "Error: no se pudo crear $RUNTIME_DIR." >&2
        return 1
    end

    set -lx NSS_LOCK_HELD 1
    flock -o -n -E 73 "$LOCK_FILE" "$SCRIPT_PATH" $ORIG_ARGV
    set -l rc $status
    if test $rc -eq 73
        _log WARN "Bloqueo activo en $LOCK_FILE; otra ejecucion en curso"
        echo "Error: otra instancia tiene el bloqueo ($LOCK_FILE)." >&2
    end
    return $rc
end

function _record_running_state
    set -l name $argv[1]
    set -l persist $argv[2]
    set -l mode ""
    set -l unit ""
    set -l pid ""
    if _load_adapter "$name"
        set -l st (adapter_status 2>/dev/null)
        set mode (_kv_get MODE $st)
        set unit (_kv_get UNIT $st)
        set pid (_kv_get PID $st)
    end
    _write_active_state "$name" "$mode" "$pid" "$unit"
    if test "$persist" = "1"
        _write_current "$name"
    end
    _log INFO "Estado actualizado: shell=$name mode=$mode unit=$unit pid=$pid persist=$persist"
end
