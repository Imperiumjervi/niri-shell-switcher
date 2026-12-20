# Logica de transicion segura (Modo A/B, timeout, rollback, guard flags y boot).

function _guard_dir
    if set -q XDG_STATE_HOME; and test -n "$XDG_STATE_HOME"
        echo "$XDG_STATE_HOME/niri-shell-switcher"
    else
        echo "$HOME/.local/state/niri-shell-switcher"
    end
end

function _stop_other_running_shells
    set -l active $argv[1]
    for name in (_list_adapter_names)
        if test "$name" = "$active"
            continue
        end
        if _load_adapter "$name"; and adapter_status >/dev/null 2>&1
            _set_guard_flag "$name"
            _load_adapter "$name"
            _log WARN "clash-guard: deteniendo shell intrusa '$name' (activa: '$active')"
            adapter_stop >/dev/null 2>&1
        end
    end
    _load_adapter "$active" >/dev/null 2>&1
    return 0
end

function _adapter_guard_flag
    set -l name $argv[1]
    if _load_adapter "$name"
        set -l meta (adapter_meta 2>/dev/null)
        set -l flag (_kv_get GUARD_FLAG $meta)
        if test -n "$flag"; and _valid_name "$flag"
            echo "$flag"
            return 0
        end
    end
    return 1
end

function _clear_guard_flag
    set -l name $argv[1]
    set -l gdir (_guard_dir)
    set -l flag (_adapter_guard_flag "$name")
    if test $status -eq 0
        if test -e "$gdir/$flag"
            rm -f "$gdir/$flag"
            _log INFO "guard: eliminado $gdir/$flag ($name)"
        end
        if test -e "$RUNTIME_DIR/$flag"
            rm -f "$RUNTIME_DIR/$flag"
        end
    end
end

function _set_guard_flag
    set -l name $argv[1]
    set -l gdir (_guard_dir)
    set -l flag (_adapter_guard_flag "$name")
    if test $status -eq 0
        mkdir -p "$gdir"
        touch "$gdir/$flag"
        _log INFO "guard: creado $gdir/$flag ($name)"
    end
end

function _apply_other_guard_flags
    set -l active $argv[1]
    _clear_guard_flag "$active"
    for name in (_list_adapter_names)
        if test "$name" = "$active"
            continue
        end
        if _load_adapter "$name"; and adapter_check >/dev/null 2>&1
            set -l meta (adapter_meta 2>/dev/null)
            set -l flag (_kv_get GUARD_FLAG $meta)
            if test -n "$flag"; and _valid_name "$flag"
                set -l gdir (_guard_dir)
                mkdir -p "$gdir"
                touch "$gdir/$flag"
                _log INFO "guard: creado $gdir/$flag (otro adaptador: $name)"
            end
        end
    end
end

function _wait_ready
    set -l name $argv[1]
    set -l timeout $argv[2]
    set -l deadline (math (date +%s) + $timeout)

    if not _load_adapter "$name"
        return 1
    end

    while true
        if adapter_is_ready >/dev/null 2>&1
            return 0
        end
        if test (date +%s) -ge $deadline
            return 1
        end
        sleep 0.5
    end
end

function _do_switch
    set -l dry_run $argv[1]
    set -l target $argv[2]

    set -l active_lines (_detect_active)
    set -l current ""
    if test $status -eq 0
        set current (_kv_get ACTIVE_SHELL $active_lines)
    end

    if not _load_adapter "$target"
        _log ERROR "switch: adaptador no encontrado: $target"
        echo "Error: adaptador '$target' no existe en $ADAPTERS_DIR." >&2
        return 1
    end

    set -l meta (adapter_meta 2>/dev/null)
    set -l exclusive_dbus (_kv_get EXCLUSIVE_DBUS $meta)
    if test -z "$exclusive_dbus"
        set exclusive_dbus "0"
    end
    set -l mode_label "Modo A (arranque paralelo seguro)"
    if test "$exclusive_dbus" = "1"
        set mode_label "Modo B (EXCLUSIVE_DBUS=1, detener anterior antes de iniciar)"
    end

    set -l check_msg (adapter_check 2>&1)
    if test $status -ne 0
        set -l detail (string join "; " -- $check_msg)
        if test "$dry_run" = "1"
            _log WARN "switch --dry-run $target: pre-flight fallido ($detail)"
            echo "[dry-run] Pre-flight fallido para '$target': $detail"
            echo "[dry-run] No se modificaron procesos ni archivos externos."
            return 1
        end
        _log ERROR "switch $target: pre-flight fallido ($detail)"
        echo "Error: '$target' no paso adapter_check: $detail" >&2
        return 1
    end

    if test -n "$current"; and test "$current" = "$target"
        if test "$dry_run" != "1"
            _apply_other_guard_flags "$target"
            _stop_other_running_shells "$target"
        end
        _log INFO "switch: '$target' ya esta activa (dry_run=$dry_run)"
        echo "La shell '$target' ya esta activa; sin cambios."
        return 0
    end

    if test "$dry_run" = "1"
        set -l origin_label "ninguna"
        if test -n "$current"; set origin_label "$current"; end
        _log INFO "switch --dry-run: origen='$current' destino='$target' modo='$mode_label' timeout=$READY_TIMEOUT"
        echo "[dry-run] Origen actual: $origin_label"
        echo "[dry-run] Destino: $target ($mode_label)"
        echo "[dry-run] 1. Adquirir flock exclusivo en $LOCK_FILE"
        echo "[dry-run] 2. Pre-flight adapter_check($target): OK"
        if test "$exclusive_dbus" = "1"
            if test -n "$current"
                echo "[dry-run] 3. Verificar rollback disponible en '$current'"
                echo "[dry-run] 4. Detener '$current' con adapter_stop (abortar si falla)"
            end
            echo "[dry-run] 5. Iniciar '$target' y esperar adapter_is_ready (timeout "$READY_TIMEOUT"s)"
            echo "[dry-run] 6. Si falla/timeout: detener '$target' y rollback automatico a '$current'"
        else
            echo "[dry-run] 3. Iniciar '$target' y esperar adapter_is_ready (timeout "$READY_TIMEOUT"s)"
            if test -n "$current"
                echo "[dry-run] 4. Si responde: detener '$current' con adapter_stop (WARN si falla)"
            end
            echo "[dry-run] 5. Si falla/timeout: detener '$target' y mantener '$current' intacta"
        end
        echo "[dry-run] 7. Actualizar $ACTIVE_STATE_FILE y $CURRENT_FILE (omitido en --dry-run)"
        echo "[dry-run] 8. Liberar lockfile y registrar en $LOG_FILE"
        return 0
    end

    _log INFO "switch inicio: origen='$current' destino='$target' exclusive_dbus=$exclusive_dbus"

    if test "$exclusive_dbus" = "1"
        if test -n "$current"
            if not _load_adapter "$current"; or not adapter_check >/dev/null 2>&1
                _log ERROR "switch Modo B abortado: origen '$current' no apto para rollback"
                echo "Error: origen '$current' no cumple adapter_check para rollback seguro." >&2
                return 1
            end
            _log INFO "Modo B: deteniendo origen '$current'"
            _set_guard_flag "$current"
            _load_adapter "$current"
            if not adapter_stop >/dev/null 2>&1
                _clear_guard_flag "$current"
                _log ERROR "switch Modo B abortado: fallo adapter_stop en origen '$current'"
                echo "Error: no se pudo detener '$current'; se aborta sin iniciar '$target'." >&2
                return 1
            end
        end

        _clear_guard_flag "$target"
        _load_adapter "$target"
        _log INFO "Modo B: iniciando destino '$target'"
        set -l start_out (adapter_start 2>&1)
        set -l start_rc $status
        if test $start_rc -eq 0; and _wait_ready "$target" $READY_TIMEOUT
            _apply_other_guard_flags "$target"
            _record_running_state "$target" 1
            echo "Cambio completado a '$target' (Modo B)."
            return 0
        end

        _log ERROR "Modo B fallo al iniciar '$target' (rc=$start_rc): "(string join "; " -- $start_out)
        _load_adapter "$target"
        if not adapter_stop >/dev/null 2>&1
            _log WARN "Modo B rollback: fallo adapter_stop al limpiar destino '$target'"
        end
        if test -n "$current"
            _log WARN "Modo B rollback: restaurando '$current'"
            _clear_guard_flag "$current"
            _load_adapter "$current"
            adapter_start >/dev/null 2>&1
            if _wait_ready "$current" $READY_TIMEOUT
                _apply_other_guard_flags "$current"
                _record_running_state "$current" 0
                _log INFO "Modo B rollback exitoso a '$current'"
                echo "Fallo '$target'; rollback automatico exitoso a '$current'." >&2
            else
                _log ERROR "Modo B rollback FALLO al restaurar '$current'"
                echo "Error critico: fallo '$target' y fallo rollback a '$current'." >&2
            end
        end
        return 1
    else
        _clear_guard_flag "$target"
        _load_adapter "$target"
        _log INFO "Modo A: iniciando destino '$target'"
        set -l start_out (adapter_start 2>&1)
        set -l start_rc $status
        if test $start_rc -eq 0; and _wait_ready "$target" $READY_TIMEOUT
            if test -n "$current"
                _log INFO "Modo A: destino listo; deteniendo origen '$current'"
                _set_guard_flag "$current"
                if not _load_adapter "$current"; or not adapter_stop >/dev/null 2>&1
                    _log WARN "Modo A: fallo adapter_stop al detener origen '$current'; revisar proceso residual"
                end
            end
            _apply_other_guard_flags "$target"
            _record_running_state "$target" 1
            echo "Cambio completado a '$target' (Modo A)."
            return 0
        end

        _log ERROR "Modo A fallo al iniciar '$target' (rc=$start_rc): "(string join "; " -- $start_out)
        _load_adapter "$target"
        if not adapter_stop >/dev/null 2>&1
            _log WARN "Modo A rollback: fallo adapter_stop al limpiar destino '$target'"
        end
        _log INFO "Modo A rollback: '$target' detenido; origen '$current' intacto"
        echo "Fallo '$target'; se detuvo el intento y '$current' permanece intacta." >&2
        return 1
    end
end

function _do_boot
    set -l dry_run $argv[1]
    set -l target (_read_current)
    set -l used_fallback 0
    if test $status -ne 0
        set target "$DEFAULT_SHELL"
        set used_fallback 1
    end

    if not _load_adapter "$target"
        _log WARN "boot: adaptador '$target' no existe; usando fallback '$DEFAULT_SHELL'"
        set target "$DEFAULT_SHELL"
        set used_fallback 1
        if not _load_adapter "$target"
            _log ERROR "boot: adaptador fallback '$target' no existe"
            echo "Error: adaptador '$target' no encontrado." >&2
            return 1
        end
    end

    set -l check_msg (adapter_check 2>&1)
    set -l check_rc $status
    set -l active_lines (_detect_active)
    set -l active_shell ""
    if test $status -eq 0
        set active_shell (_kv_get ACTIVE_SHELL $active_lines)
    end

    if test "$dry_run" = "1"
        set -l check_status "OK"
        if test $check_rc -ne 0
            set check_status "FALLO ("(string join "; " -- $check_msg)")"
        end
        set -l active_label "ninguna"
        if test -n "$active_shell"; set active_label "$active_shell"; end
        _log INFO "boot --dry-run: objetivo=$target fallback=$used_fallback activa='$active_shell' check=$check_status"
        echo "[dry-run] Archivo persistente: $CURRENT_FILE"
        echo "[dry-run] Shell objetivo: $target (fallback=$used_fallback)"
        echo "[dry-run] Shell activa actual: $active_label"
        echo "[dry-run] adapter_check($target): $check_status"
        if test $check_rc -ne 0
            echo "[dry-run] No se puede arrancar '$target' hasta corregir la validacion."
            return 1
        end
        if test -n "$active_shell"; and test "$active_shell" != "$target"
            echo "[dry-run] Error: ya esta activa '$active_shell'; usa 'switch $target' para evitar dos shells simultaneas."
            return 1
        end
        if test "$active_shell" = "$target"
            echo "[dry-run] '$target' ya esta activa; no se iniciaria nada."
        else
            echo "[dry-run] Adquiriria flock en $LOCK_FILE, iniciaria '$target', esperaria "$READY_TIMEOUT"s y escribiria $ACTIVE_STATE_FILE."
        end
        echo "[dry-run] Sin cambios en procesos ni en $CURRENT_FILE."
        return 0
    end

    if test $check_rc -ne 0
        _log ERROR "boot: '$target' no paso adapter_check"
        echo "Error: '$target' no paso adapter_check." >&2
        return 1
    end

    if test -n "$active_shell"; and test "$active_shell" != "$target"
        _log ERROR "boot abortado: ya esta activa '$active_shell' (objetivo '$target')"
        echo "Error: ya esta activa '$active_shell'; usa 'switch $target' para evitar dos shells simultaneas." >&2
        return 1
    end

    if test "$active_shell" = "$target"
        _apply_other_guard_flags "$target"
        _stop_other_running_shells "$target"
        _record_running_state "$target" 0
        echo "Boot: '$target' ya esta activa."
        return 0
    end

    _apply_other_guard_flags "$target"
    _stop_other_running_shells "$target"
    _clear_guard_flag "$target"
    _load_adapter "$target"
    _log INFO "boot: iniciando '$target'"
    adapter_start >/dev/null 2>&1
    if test $status -eq 0; and _wait_ready "$target" $READY_TIMEOUT
        _apply_other_guard_flags "$target"
        _record_running_state "$target" 0
        echo "Boot completado: '$target'."
        return 0
    end

    _log ERROR "boot: fallo '$target'"
    adapter_stop >/dev/null 2>&1
    if test "$target" != "$DEFAULT_SHELL"; and _load_adapter "$DEFAULT_SHELL"
        _log WARN "boot: intentando fallback a '$DEFAULT_SHELL'"
        _clear_guard_flag "$DEFAULT_SHELL"
        _load_adapter "$DEFAULT_SHELL"
        adapter_start >/dev/null 2>&1
        if _wait_ready "$DEFAULT_SHELL" $READY_TIMEOUT
            _apply_other_guard_flags "$DEFAULT_SHELL"
            _record_running_state "$DEFAULT_SHELL" 0
            echo "Boot: fallo '$target'; fallback exitoso a '$DEFAULT_SHELL'." >&2
            return 1
        end
    end
    echo "Error: boot fallo al iniciar '$target'." >&2
    return 1
end
