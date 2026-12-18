#!/usr/bin/env fish
set -l dry 0
set -l name ""
for arg in $argv
    if test "$arg" = "--dry-run"
        set dry 1
    else if test -z "$name"
        set name "$arg"
    end
end
set -l base "$HOME/workspace/backups/niri-shell-switcher"
if test -z "$name"
    echo "Uso: restore.fish [--dry-run] <nombre-backup>"
    if test -d "$base"
        echo "Backups disponibles:"
        ls -1 "$base"
    end
    exit 1
end
set -l src "$base/$name"
if not test -f "$src/MANIFEST.txt"
    echo "ERROR: backup invalido o sin MANIFEST.txt en $src"
    exit 1
end
for abs in (cat "$src/MANIFEST.txt")
    set -l rel (string trim -l -c / "$abs")
    set -l item "$src/$rel"
    if not test -e "$item"
        echo "OMITIDO (falta en backup): $item"
        continue
    end
    if test $dry -eq 1
        echo "[DRY-RUN] $item -> $abs"
    else
        if test -e "$abs"
            cp -a "$abs" "$abs.pre-restore.bak"
            echo "Respaldo previo: $abs.pre-restore.bak"
        end
        mkdir -p (dirname "$abs")
        cp -a "$item" "$abs"
        echo "Restaurado: $abs"
    end
end
