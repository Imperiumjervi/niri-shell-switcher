# Selector visual/TUI para niri-shell-switcher.
# Uso: menu [--all] [--backend auto|qs|rofi|fuzzel|fzf] [--theme <nombre>]

function _menu_notify
    set -l title $argv[1]
    set -l body $argv[2]
    if command -q notify-send
        notify-send -a "niri-shell-switcher" "$title" "$body" 2>/dev/null
    end
end

function _menu_json_escape
    string replace -a '\\' '\\\\' -- "$argv[1]" | string replace -a '"' '\\"' | string replace -a \t '\\t'
end

function _menu_write_json
    set -l json_file $argv[1]
    set -l active_shell $argv[2]
    set -e argv[1..2]

    mkdir -p (dirname "$json_file")
    if command -q python3
        set -l tsv_file "$json_file.tsv"
        printf "%s\n" $argv > "$tsv_file"
        python3 -c 'import json, sys; rows = [l.rstrip("\n").split("\t") for l in open(sys.argv[1], encoding="utf-8") if l.strip()]; shells = [{"id": r[0], "displayName": r[1], "description": r[2], "icon": r[3], "runtime": r[4], "active": r[5] == "1"} for r in rows if len(r) >= 6]; open(sys.argv[2], "w", encoding="utf-8").write(json.dumps({"activeShell": sys.argv[3], "shells": shells}, ensure_ascii=False, indent=2) + "\n")' "$tsv_file" "$json_file" "$active_shell"
        set -l rc $status
        rm -f "$tsv_file"
        if test $rc -eq 0
            return 0
        end
    end

    set -l out '{"activeShell":"'(_menu_json_escape "$active_shell")'","shells":['
    set -l first 1
    for rec in $argv
        set -l p (string split \t -- "$rec")
        set -l act "false"
        if test "$p[6]" = "1"; set act "true"; end
        if test $first -eq 0; set out "$out,"; end
        set first 0
        set out "$out"'{'"\"id\":\""(_menu_json_escape "$p[1]")"\",\"displayName\":\""(_menu_json_escape "$p[2]")"\",\"description\":\""(_menu_json_escape "$p[3]")"\",\"icon\":\""(_menu_json_escape "$p[4]")"\",\"runtime\":\""(_menu_json_escape "$p[5]")"\",\"active\":$act}"
    end
    printf "%s]}\n" "$out" > "$json_file"
end

function _menu_resolve_icon
    set -l icon $argv[1]
    if test -n "$icon"; and test -f "$icon"
        echo "$icon"
        return 0
    end
    echo "$PROJECT_ROOT/assets/logos/default.svg"
end

function _menu_pick_qs
    set -l json_file $argv[1]
    set -l result_file $argv[2]
    set -l theme $argv[3]
    set -l qs_bin (rt_quickshell_bin)
    or return 127
    if not test -f "$PROJECT_ROOT/ui/picker/shell.qml"
        return 127
    end

    rm -f "$result_file"
    mkdir -p "$LOG_DIR" 2>/dev/null
    set -lx SWITCHER_MENU_JSON "$json_file"
    set -lx SWITCHER_RESULT_FILE "$result_file"
    set -lx SWITCHER_THEME "$theme"
    set -lx PROJECT_ROOT "$PROJECT_ROOT"

    if command -q timeout
        timeout 300 "$qs_bin" -p "$PROJECT_ROOT/ui/picker" >> "$LOG_DIR/picker.log" 2>&1
    else
        "$qs_bin" -p "$PROJECT_ROOT/ui/picker" >> "$LOG_DIR/picker.log" 2>&1
    end
    set -l rc $status
    if test $rc -ne 0; and not test -s "$result_file"
        return 126
    end
    if test -s "$result_file"
        string trim -- (head -n 1 "$result_file" 2>/dev/null)
        rm -f "$result_file"
        return 0
    end
    return 0
end

function _menu_format_label
    set -l display $argv[1]
    set -l active $argv[2]
    if test "$active" = "1"
        echo "$display (ACTIVA)"
    else
        echo "$display"
    end
end

function _menu_pick_dmenu
    set -l tool $argv[1]
    set -e argv[1]
    if not command -q "$tool"
        return 127
    end

    set -l cmd
    switch "$tool"
        case "rofi"
            set cmd rofi -dmenu -i -show-icons -p "Shell"
            if test -f "$PROJECT_ROOT/themes/switcher.rasi"
                set -a cmd -theme "$PROJECT_ROOT/themes/switcher.rasi"
            end
        case "fuzzel"
            set cmd fuzzel --dmenu -p "Shell: "
        case "fzf"
            set cmd fzf --prompt "Shell> "
        case "*"
            return 127
    end

    set -l picked (begin
        for rec in $argv
            set -l p (string split \t -- "$rec")
            set -l label (_menu_format_label "$p[2]" "$p[6]")
            if test "$tool" = "fzf"
                printf "%s\n" "$label"
            else
                printf "%s\0icon\x1f%s\n" "$label" "$p[4]"
            end
        end
    end | $cmd)
    set -l rc $status
    if test $rc -ne 0; or test (count $picked) -eq 0
        return 0
    end
    set -l clean (string trim -- "$picked[1]")
    for rec in $argv
        set -l p (string split \t -- "$rec")
        set -l label (_menu_format_label "$p[2]" "$p[6]")
        if test "$clean" = "$label"; or test "$clean" = "$p[1]"
            echo "$p[1]"
            return 0
        end
    end
    return 0
end

function cmd_menu
    set -l show_all 0
    set -l backend "auto"
    set -l theme ""
    set -l idx 1
    set -l argc (count $argv)

    while test $idx -le $argc
        set -l arg $argv[$idx]
        switch "$arg"
            case "--all"
                set show_all 1
            case "--backend"
                set idx (math $idx + 1)
                if test $idx -gt $argc
                    echo "Error: --backend requiere un valor (auto|qs|rofi|fuzzel|fzf)." >&2
                    return 2
                end
                set backend $argv[$idx]
            case "--theme"
                set idx (math $idx + 1)
                if test $idx -gt $argc
                    echo "Error: --theme requiere un nombre." >&2
                    return 2
                end
                set theme $argv[$idx]
            case "*"
                echo "Error: opcion desconocida '$arg'." >&2
                return 2
        end
        set idx (math $idx + 1)
    end

    if not contains -- "$backend" auto qs rofi fuzzel fzf
        echo "Error: backend invalido '$backend' (usa auto|qs|rofi|fuzzel|fzf)." >&2
        return 2
    end
    if test -n "$theme"; and not _valid_name "$theme"
        echo "Error: nombre de tema invalido '$theme'." >&2
        return 2
    end

    set -l active_shell ""
    set -l active_lines (_detect_active)
    if test $status -eq 0
        set active_shell (_kv_get ACTIVE_SHELL $active_lines)
    end

    set -l records
    for name in (_list_adapter_names)
        if test $show_all -eq 0
            if test "$name" = "dummy"; or string match -q -- "_*" "$name"
                continue
            end
        end
        if _load_adapter "$name"; and adapter_check >/dev/null 2>&1
            set -l meta (adapter_meta 2>/dev/null)
            set -l display (_kv_get DISPLAY_NAME $meta)
            if test -z "$display"; set display "$name"; end
            set -l desc (_kv_get DESCRIPTION $meta)
            set -l icon (_menu_resolve_icon (_kv_get ICON $meta))
            set -l runtime (_kv_get RUNTIME $meta)
            set -l is_act "0"
            if test "$name" = "$active_shell"; set is_act "1"; end
            set -a records (printf "%s\t%s\t%s\t%s\t%s\t%s" "$name" "$display" "$desc" "$icon" "$runtime" "$is_act")
        end
    end

    if test (count $records) -eq 0
        echo "Error: no hay shells instaladas disponibles." >&2
        return 1
    end

    set -l json_file "$RUNTIME_DIR/menu.json"
    set -l result_file "$RUNTIME_DIR/menu.result"
    _menu_write_json "$json_file" "$active_shell" $records

    set -l order
    if test "$backend" = "auto"
        set order qs rofi fuzzel fzf
    else
        set order $backend
    end

    set -l chosen ""
    set -l ran 0
    for b in $order
        set -l out
        set -l rc 0
        if test "$b" = "qs"
            set out (_menu_pick_qs "$json_file" "$result_file" "$theme")
            set rc $status
        else
            set out (_menu_pick_dmenu "$b" $records)
            set rc $status
        end
        if test $rc -eq 127; or test $rc -eq 126
            if test $rc -eq 126
                _log WARN "menu: backend '$b' fallo al iniciar; intentando fallback"
            end
            continue
        end
        set ran 1
        if test (count $out) -gt 0
            set chosen (string trim -- "$out[1]")
        end
        break
    end

    if test $ran -eq 0
        echo "Error: no se pudo ejecutar ningun backend del menu ($backend)." >&2
        return 1
    end
    if test -z "$chosen"; or test "$chosen" = "$active_shell"
        return 0
    end
    if not _valid_name "$chosen"
        echo "Error: seleccion invalida '$chosen'." >&2
        return 1
    end

    "$SCRIPT_PATH" switch "$chosen"
    set -l sw_rc $status
    if test $sw_rc -eq 0
        _menu_notify "Shell cambiada" "Activa: $chosen"
    else
        _menu_notify "Error al cambiar shell" "Fallo el cambio a $chosen (revisa logs/switcher.log)"
    end
    return $sw_rc
end
