# Helpers reutilizables de runtime para niri-shell-switcher.
# Soporta: binary, systemd-user, quickshell y stack (multi-componente).

function _rt_runtime_dir
    if set -q RUNTIME_DIR; and test -n "$RUNTIME_DIR"
        echo "$RUNTIME_DIR"
    else if set -q XDG_RUNTIME_DIR; and test -n "$XDG_RUNTIME_DIR"
        echo "$XDG_RUNTIME_DIR/niri-shell-switcher"
    else
        echo "/tmp/niri-shell-switcher-"(id -u)
    end
end

function _rt_log_dir
    if set -q LOG_DIR; and test -n "$LOG_DIR"
        echo "$LOG_DIR"
    else if set -q PROJECT_ROOT; and test -n "$PROJECT_ROOT"
        echo "$PROJECT_ROOT/logs"
    else
        echo "$HOME/workspace/proyectos/niri-shell-switcher/logs"
    end
end

function _rt_pid_valid
    set -l pid $argv[1]
    set -l regex $argv[2]
    if not string match -qr '^[1-9][0-9]*$' -- "$pid"
        return 1
    end
    if not test -d "/proc/$pid"
        return 1
    end
    if test -z "$regex"
        return 0
    end
    set -l cmdline (string trim -- (ps -p "$pid" -o args= 2>/dev/null))
    string match -qr -- "$regex" "$cmdline"
end

function _rt_stop_pid
    set -l pid $argv[1]
    set -l regex $argv[2]
    set -l grace 5
    if test (count $argv) -ge 3; and test -n "$argv[3]"
        set grace $argv[3]
    end
    if not _rt_pid_valid "$pid" "$regex"
        return 0
    end
    kill -TERM "$pid" 2>/dev/null
    set -l deadline (math (date +%s) + $grace)
    while _rt_pid_valid "$pid" "$regex"
        if test (date +%s) -ge $deadline
            kill -KILL "$pid" 2>/dev/null
            break
        end
        sleep 0.2
    end
    not _rt_pid_valid "$pid" "$regex"
end

function _rt_elapsed_ok
    set -l started_file $argv[1]
    set -l min_sec $argv[2]
    if test -z "$min_sec"; or test "$min_sec" -le 0 2>/dev/null
        return 0
    end
    if not test -f "$started_file"
        return 0
    end
    set -l started (string trim -- (head -n 1 "$started_file" 2>/dev/null))
    if not string match -qr '^[1-9][0-9]*$' -- "$started"
        return 1
    end
    test (math (date +%s) - $started) -ge "$min_sec"
end

function _rt_spawn_detached
    set -l pid_file $argv[1]
    set -l regex $argv[2]
    set -l log_file $argv[3]
    set -e argv[1..3]

    mkdir -p (dirname "$pid_file") (dirname "$log_file")
    rm -f "$pid_file"

    setsid --fork fish --no-config -c 'echo $fish_pid > "$argv[1]"; exec $argv[3..]' "$pid_file" "$regex" $argv </dev/null >> "$log_file" 2>&1

    set -l pid ""
    for _i in (seq 1 20)
        if test -s "$pid_file"
            set -l candidate (string trim -- (head -n 1 "$pid_file" 2>/dev/null))
            if _rt_pid_valid "$candidate" "$regex"
                set pid "$candidate"
                break
            end
        end
        sleep 0.1
    end

    if test -z "$pid"
        rm -f "$pid_file"
        return 1
    end
    echo "$pid"
    return 0
end

# --- Runtime: binary ---

function rt_binary_status
    set -l name $argv[1]
    set -l regex $argv[2]
    set -l pid_file (_rt_runtime_dir)"/$name.pid"
    set -l pid ""
    if test -f "$pid_file"
        set -l candidate (string trim -- (head -n 1 "$pid_file" 2>/dev/null))
        if _rt_pid_valid "$candidate" "$regex"
            set pid "$candidate"
        end
    end
    echo "MODE=pid"
    echo "UNIT="
    echo "PID=$pid"
    test -n "$pid"
end

function rt_binary_start
    set -l name $argv[1]
    set -l regex $argv[2]
    set -l log_file $argv[3]
    set -e argv[1..3]

    set -l existing (rt_binary_status "$name" "$regex")
    if test $status -eq 0
        for line in $existing
            if string match -q -- "PID=*" "$line"
                string replace -- "PID=" "" "$line"
                return 0
            end
        end
    end

    set -l pid_file (_rt_runtime_dir)"/$name.pid"
    set -l started_file (_rt_runtime_dir)"/$name.started_at"
    set -l pid (_rt_spawn_detached "$pid_file" "$regex" "$log_file" $argv)
    if test $status -ne 0; or test -z "$pid"
        return 1
    end
    date +%s > "$started_file"
    echo "$pid"
    return 0
end

function rt_binary_is_ready
    set -l name $argv[1]
    set -l regex $argv[2]
    set -l min_sec 0
    if test (count $argv) -ge 3; and test -n "$argv[3]"
        set min_sec $argv[3]
    end
    rt_binary_status "$name" "$regex" >/dev/null 2>&1
    or return 1
    if test (count $argv) -ge 5; and test "$argv[4]" = "--"
        $argv[5..] >/dev/null 2>&1
        return $status
    end
    _rt_elapsed_ok (_rt_runtime_dir)"/$name.started_at" "$min_sec"
end

function rt_binary_stop
    set -l name $argv[1]
    set -l regex $argv[2]
    set -l grace 5
    if test (count $argv) -ge 3; and test -n "$argv[3]"
        set grace $argv[3]
    end
    set -l pid_file (_rt_runtime_dir)"/$name.pid"
    set -l started_file (_rt_runtime_dir)"/$name.started_at"
    set -l rc 0
    if test -f "$pid_file"
        set -l pid (string trim -- (head -n 1 "$pid_file" 2>/dev/null))
        _rt_stop_pid "$pid" "$regex" "$grace"
        set rc $status
        rm -f "$pid_file"
    end
    rm -f "$started_file"
    return $rc
end

# --- Runtime: systemd-user ---

function rt_systemd_status
    set -l unit $argv[1]
    set -l active (systemctl --user is-active "$unit" 2>/dev/null | string trim)
    set -l pid (systemctl --user show -p MainPID --value "$unit" 2>/dev/null | string trim)
    if not string match -qr '^[1-9][0-9]*$' -- "$pid"
        set pid ""
    end
    echo "MODE=systemd-user"
    echo "UNIT=$unit"
    echo "PID=$pid"
    test "$active" = "active"; and test -n "$pid"
end

function rt_systemd_start
    set -l unit $argv[1]
    systemctl --user start "$unit"
    set -l rc $status
    if test $rc -ne 0
        return $rc
    end
    set -l pid (systemctl --user show -p MainPID --value "$unit" 2>/dev/null | string trim)
    if string match -qr '^[1-9][0-9]*$' -- "$pid"
        echo "$pid"
    end
    return 0
end

function rt_systemd_is_ready
    set -l unit $argv[1]
    set -l active (systemctl --user is-active "$unit" 2>/dev/null | string trim)
    if test "$active" != "active"
        return 1
    end
    set -l pid (systemctl --user show -p MainPID --value "$unit" 2>/dev/null | string trim)
    if not string match -qr '^[1-9][0-9]*$' -- "$pid"
        return 1
    end
    test -d "/proc/$pid"
end

function rt_systemd_stop
    systemctl --user stop "$argv[1]"
end

# --- Runtime: quickshell ---

function rt_quickshell_bin
    if command -q qs
        echo "qs"
        return 0
    end
    if command -q quickshell
        echo "quickshell"
        return 0
    end
    return 1
end

function rt_quickshell_status
    rt_binary_status "$argv[1]" (string escape --style=regex -- "$argv[2]")
end

function rt_quickshell_start
    set -l name $argv[1]
    set -l config_dir $argv[2]
    set -l log_file $argv[3]
    set -l bin (rt_quickshell_bin)
    or return 1
    set -l regex (string escape --style=regex -- "$config_dir")
    rt_binary_start "$name" "$regex" "$log_file" "$bin" -p "$config_dir"
end

function rt_quickshell_is_ready
    set -l name $argv[1]
    set -l config_dir $argv[2]
    set -l min_sec 2
    if test (count $argv) -ge 3; and test -n "$argv[3]"
        set min_sec $argv[3]
    end
    rt_binary_is_ready "$name" (string escape --style=regex -- "$config_dir") "$min_sec"
end

function rt_quickshell_stop
    set -l name $argv[1]
    set -l config_dir $argv[2]
    set -l grace 5
    if test (count $argv) -ge 3; and test -n "$argv[3]"
        set grace $argv[3]
    end
    rt_binary_stop "$name" (string escape --style=regex -- "$config_dir") "$grace"
end

# --- Runtime: stack (multi-componente) ---

function rt_stack_dir
    echo (_rt_runtime_dir)"/stacks/$argv[1]"
end

function rt_stack_init
    set -l dir (rt_stack_dir "$argv[1]")
    mkdir -p "$dir"
    rm -f "$dir/order" "$dir/started_at"
    date +%s > "$dir/started_at"
end

function rt_stack_add_pid
    set -l stack $argv[1]
    set -l comp $argv[2]
    set -l regex $argv[3]
    set -l log_file $argv[4]
    set -e argv[1..4]

    set -l dir (rt_stack_dir "$stack")
    mkdir -p "$dir"
    set -l pid_file "$dir/$comp.pid"
    set -l pid (_rt_spawn_detached "$pid_file" "$regex" "$log_file" $argv)
    if test $status -ne 0; or test -z "$pid"
        return 1
    end
    printf "pid|%s|%s\n" "$comp" "$regex" >> "$dir/order"
    echo "$pid"
    return 0
end

function rt_stack_add_unit
    set -l stack $argv[1]
    set -l comp $argv[2]
    set -l unit $argv[3]
    set -l dir (rt_stack_dir "$stack")
    mkdir -p "$dir"
    systemctl --user start "$unit"
    or return 1
    printf "unit|%s|%s\n" "$comp" "$unit" >> "$dir/order"
    return 0
end

function rt_stack_status
    set -l dir (rt_stack_dir "$argv[1]")
    set -l first_pid ""
    set -l alive 0
    if test -f "$dir/order"
        for line in (cat "$dir/order")
            set -l parts (string split -m 2 "|" -- "$line")
            set -l kind $parts[1]
            set -l comp $parts[2]
            set -l spec $parts[3]
            if test "$kind" = "pid"; and test -f "$dir/$comp.pid"
                set -l p (string trim -- (head -n 1 "$dir/$comp.pid" 2>/dev/null))
                if _rt_pid_valid "$p" "$spec"
                    set alive (math $alive + 1)
                    if test -z "$first_pid"; set first_pid "$p"; end
                end
            else if test "$kind" = "unit"
                if systemctl --user is-active --quiet "$spec" 2>/dev/null
                    set alive (math $alive + 1)
                end
            end
        end
    end
    echo "MODE=pid"
    echo "UNIT="
    echo "PID=$first_pid"
    test $alive -gt 0
end

function rt_stack_is_ready
    set -l stack $argv[1]
    set -l min_sec 1
    if test (count $argv) -ge 2; and test -n "$argv[2]"
        set min_sec $argv[2]
    end
    set -l dir (rt_stack_dir "$stack")
    if not test -s "$dir/order"
        return 1
    end
    for line in (cat "$dir/order")
        set -l parts (string split -m 2 "|" -- "$line")
        if test "$parts[1]" = "pid"
            if not test -f "$dir/$parts[2].pid"
                return 1
            end
            set -l p (string trim -- (head -n 1 "$dir/$parts[2].pid" 2>/dev/null))
            if not _rt_pid_valid "$p" "$parts[3]"
                return 1
            end
        else if test "$parts[1]" = "unit"
            if not systemctl --user is-active --quiet "$parts[3]" 2>/dev/null
                return 1
            end
        end
    end
    _rt_elapsed_ok "$dir/started_at" "$min_sec"
end

function rt_stack_stop
    set -l stack $argv[1]
    set -l grace 5
    if test (count $argv) -ge 2; and test -n "$argv[2]"
        set grace $argv[2]
    end
    set -l dir (rt_stack_dir "$stack")
    set -l rc 0
    if test -f "$dir/order"
        set -l lines (cat "$dir/order")
        set -l n (count $lines)
        for idx in (seq $n -1 1)
            set -l parts (string split -m 2 "|" -- "$lines[$idx]")
            if test "$parts[1]" = "pid"
                if test -f "$dir/$parts[2].pid"
                    set -l p (string trim -- (head -n 1 "$dir/$parts[2].pid" 2>/dev/null))
                    if not _rt_stop_pid "$p" "$parts[3]" "$grace"
                        set rc 1
                    end
                    rm -f "$dir/$parts[2].pid"
                end
            else if test "$parts[1]" = "unit"
                if not systemctl --user stop "$parts[3]" 2>/dev/null
                    set rc 1
                end
            end
        end
    end
    rm -f "$dir/order" "$dir/started_at"
    return $rc
end
