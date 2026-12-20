#!/usr/bin/env fish
# Instalador a nivel usuario para niri-shell-switcher (sin sudo, sin tocar configs de niri).
# Uso: scripts/install.fish [--dry-run] [--non-interactive] [--theme default|p3r] [--no-systemd]

set -l dry_run 0
set -l interactive 1
set -l with_systemd 1
set -l chosen_theme ""
set -l bg_path ""

set -l idx 1
set -l argc (count $argv)
while test $idx -le $argc
    set -l arg $argv[$idx]
    switch "$arg"
        case "--dry-run"
            set dry_run 1
        case "--non-interactive"
            set interactive 0
        case "--no-systemd"
            set with_systemd 0
        case "--theme"
            set idx (math $idx + 1)
            if test $idx -gt $argc
                echo "Error: --theme requiere un valor (default|p3r)." >&2
                exit 2
            end
            set chosen_theme $argv[$idx]
        case "-h" "--help"
            echo "Uso: scripts/install.fish [opciones]"
            echo ""
            echo "  --dry-run           Muestra las acciones sin modificar archivos."
            echo "  --non-interactive   Evita preguntas interactivas (usa defaults o --theme)."
            echo "  --theme <nombre>    Tema inicial para ui.json (default | p3r)."
            echo "  --no-systemd        Omite la instalacion de niri-shell-switcher-boot.service."
            exit 0
        case "*"
            echo "Error: opcion desconocida '$arg'." >&2
            exit 2
    end
    set idx (math $idx + 1)
end

if test -n "$chosen_theme"; and not contains -- "$chosen_theme" default p3r
    echo "Error: tema invalido '$chosen_theme' (usa default o p3r)." >&2
    exit 2
end

set -l script_path (realpath (status filename))
set -l project_root (dirname (dirname "$script_path"))
set -l cli_src "$project_root/bin/niri-shell-switcher.fish"
set -l cli_dst "$HOME/.local/bin/niri-shell-switcher"
set -l unit_src "$project_root/systemd/niri-shell-switcher-boot.service"
set -l unit_dir "$HOME/.config/systemd/user"
set -l unit_dst "$unit_dir/niri-shell-switcher-boot.service"
set -l ui_dir "$HOME/.config/niri-shell-switcher"
set -l ui_json "$ui_dir/ui.json"

if not test -f "$cli_src"
    echo "Error: no se encontro $cli_src" >&2
    exit 1
end

# 1. Configuracion visual inicial (ui.json)
set -l write_ui 1
if test $interactive -eq 1; and isatty stdin
    if test -z "$chosen_theme"
        echo "Elige el tema inicial del selector visual:"
        echo "  1) default (estilo GRUB limpio, fondo negro o imagen/video custom)"
        echo "  2) p3r (extra inspirado en Persona 3 Reload, degradado azul o imagen/video custom)"
        read -P "Tema [1/2, Enter=1]: " choice
        switch (string trim -- "$choice")
            case "2" "p3r"
                set chosen_theme "p3r"
            case "*"
                set chosen_theme "default"
        end
    end

    read -P "Ruta local opcional de imagen o video (.mp4/.webm) de fondo [Enter=por defecto]: " raw_bg
    set bg_path (string trim -- "$raw_bg")

    if test -f "$ui_json"
        read -P "$ui_json ya existe. Sobrescribir (se creara backup en /tmp)? [y/N]: " ow
        if not string match -qri '^y(es)?$' -- (string trim -- "$ow")
            set write_ui 0
        end
    end
else
    if test -z "$chosen_theme"
        set chosen_theme "default"
    end
    if test -f "$ui_json"; and test $dry_run -eq 0
        set write_ui 0
        echo "INFO: $ui_json ya existe; se conserva sin cambios (--non-interactive)."
    end
end

set -l bg_mode "solid"
set -l bg_color "#000000"
if test "$chosen_theme" = "p3r"
    set bg_color "#03102B"
end
if test -n "$bg_path"
    if string match -qri '\.(mp4|webm|mkv)$' -- "$bg_path"
        set bg_mode "video"
    else
        set bg_mode "image"
    end
end

# 2. Symlink CLI
if test $dry_run -eq 1
    echo "[dry-run] chmod +x $cli_src"
    echo "[dry-run] mkdir -p $HOME/.local/bin"
    echo "[dry-run] ln -sfn $cli_src $cli_dst"
else
    chmod +x "$cli_src"
    mkdir -p "$HOME/.local/bin"
    ln -sfn "$cli_src" "$cli_dst"
    echo "OK: CLI enlazada en $cli_dst"
end

# 3. Escribir ui.json
if test $write_ui -eq 1
    if test $dry_run -eq 1
        echo "[dry-run] mkdir -p $ui_dir"
        if test -f "$ui_json"
            echo "[dry-run] cp -a $ui_json /tmp/ui.json.bak.<timestamp>"
        end
        echo "[dry-run] escribir $ui_json (theme=$chosen_theme, backgroundMode=$bg_mode, backgroundPath='$bg_path')"
    else
        mkdir -p "$ui_dir"
        if test -f "$ui_json"
            set -l ts (date "+%Y%m%d-%H%M%S")
            cp -a "$ui_json" "/tmp/ui.json.bak.$ts"
            echo "Backup creado: /tmp/ui.json.bak.$ts"
        end
        set -l esc_bg (string replace -a '\\' '\\\\' -- "$bg_path" | string replace -a '"' '\\"')
        printf "{\n  \"theme\": \"%s\",\n  \"backgroundMode\": \"%s\",\n  \"backgroundColor\": \"%s\",\n  \"backgroundPath\": \"%s\"\n}\n" \
            "$chosen_theme" "$bg_mode" "$bg_color" "$esc_bg" > "$ui_json"
        echo "OK: configuracion visual guardada en $ui_json (tema: $chosen_theme)"
    end
end

# 4. Unidad systemd --user
if test $with_systemd -eq 1
    if not test -f "$unit_src"
        echo "Error: no se encontro $unit_src" >&2
        exit 1
    end
    if test $dry_run -eq 1
        echo "[dry-run] mkdir -p $unit_dir"
        echo "[dry-run] cp -a $unit_src $unit_dst"
        echo "[dry-run] systemctl --user daemon-reload"
        echo "[dry-run] systemd-analyze --user verify $unit_dst"
    else
        mkdir -p "$unit_dir"
        cp -a "$unit_src" "$unit_dst"
        systemctl --user daemon-reload
        systemd-analyze --user verify "$unit_dst"
        echo "OK: unidad instalada en $unit_dst"
    end
end

echo ""
echo "Siguientes pasos manuales opcionales (no se tocan configs de niri ni shells):"
echo "  1. Activar persistencia solo en niri.service:"
echo "     mkdir -p ~/.config/systemd/user/niri.service.wants"
echo "     ln -sfn ~/.config/systemd/user/niri-shell-switcher-boot.service ~/.config/systemd/user/niri.service.wants/niri-shell-switcher-boot.service"
echo "     # Si usabas inir.service en niri.service.wants/, quita solo ese symlink (sin 'disable')."
echo "  2. Drop-in opcional para bloquear reactivacion accidental de iNiR (GUARD_FLAG=block-inir):"
echo "     Crear ~/.config/systemd/user/inir.service.d/99-switcher-guard.conf con:"
echo "     [Unit]"
echo "     ConditionPathExists=!%h/.local/state/niri-shell-switcher/block-inir"
echo "  3. Keybinds en niri: revisa docs/niri-keybinds.kdl.example."
