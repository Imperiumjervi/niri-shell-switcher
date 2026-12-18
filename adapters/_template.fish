# Plantilla de adaptador para niri-shell-switcher.
# Copia este archivo a adapters/<nombre>.fish y descomenta el bloque deseado.
# Este archivo (_template.fish) se ignora automaticamente en list/status/menu.

# --- EJEMPLO 1: Shell de binario unico (runtime=binary) ---
#
# set -g MY_BIN "mi-shell"
# set -g MY_REGEX '(^|/)mi-shell([[:space:]]|$)'
#
# function adapter_meta
#     echo "NAME=mi-shell"
#     echo "DISPLAY_NAME=Mi Shell"
#     echo "DESCRIPTION=Shell nativa ligera"
#     echo "ICON=$PROJECT_ROOT/assets/logos/default.svg"
#     echo "RUNTIME=binary"
#     echo "EXCLUSIVE_DBUS=1"
#     echo "CONFIG_DIR=$HOME/.config/mi-shell"
#     # Opcional: archivo flag en $RUNTIME_DIR para bloquear reactivacion externa.
#     # echo "GUARD_FLAG=block-mi-shell"
# end
#
# function adapter_check
#     command -q "$MY_BIN"; or begin; echo "falta binario $MY_BIN"; return 1; end
#     command -q setsid; or begin; echo "falta binario setsid"; return 1; end
# end
#
# function adapter_status; rt_binary_status mi-shell "$MY_REGEX"; end
# function adapter_start; rt_binary_start mi-shell "$MY_REGEX" (_rt_log_dir)"/mi-shell.log" "$MY_BIN"; end
# function adapter_is_ready; rt_binary_is_ready mi-shell "$MY_REGEX" 2; end
# function adapter_stop; rt_binary_stop mi-shell "$MY_REGEX"; end
# function adapter_action; echo "mi-shell: accion '$argv[1]' no soportada." >&2; return 1; end

# --- EJEMPLO 2: Shell compuesta (runtime=stack, ej. Waybar + SwayNC) ---
#
# function adapter_meta
#     echo "NAME=waybar-stack"
#     echo "DISPLAY_NAME=Waybar + SwayNC"
#     echo "DESCRIPTION=Barra modular Waybar con notificaciones SwayNC"
#     echo "ICON=$PROJECT_ROOT/assets/logos/default.svg"
#     echo "RUNTIME=stack"
#     echo "EXCLUSIVE_DBUS=1"
#     echo "CONFIG_DIR=$HOME/.config/waybar"
# end
#
# function adapter_check
#     command -q waybar; or begin; echo "falta waybar"; return 1; end
#     command -q swaync; or begin; echo "falta swaync"; return 1; end
# end
#
# function adapter_status; rt_stack_status waybar-stack; end
# function adapter_start
#     set -l ld (_rt_log_dir)
#     rt_stack_init waybar-stack
#     rt_stack_add_pid waybar-stack swaync '(^|/)swaync' "$ld/swaync.log" swaync; or begin; rt_stack_stop waybar-stack; return 1; end
#     rt_stack_add_pid waybar-stack waybar '(^|/)waybar' "$ld/waybar.log" waybar; or begin; rt_stack_stop waybar-stack; return 1; end
# end
# function adapter_is_ready; rt_stack_is_ready waybar-stack 2; end
# function adapter_stop; rt_stack_stop waybar-stack; end
# function adapter_action
#     switch "$argv[1]"
#         case "launcher"; fuzzel
#         case "*"; echo "waybar-stack: accion '$argv[1]' no soportada." >&2; return 1
#     end
# end
