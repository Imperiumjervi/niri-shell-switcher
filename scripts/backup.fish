#!/usr/bin/env fish
set -l dry 0
set -l files
for arg in $argv
    if test "$arg" = "--dry-run"
        set dry 1
    else
        set -a files $arg
    end
end
if test (count $files) -eq 0
    echo "Uso: backup.fish [--dry-run] <archivo1> [archivo2 ...]"
    exit 1
end
set -l stamp (date "+%Y%m%d-%H%M%S")
set -l dest "$HOME/workspace/backups/niri-shell-switcher/$stamp"
if test $dry -eq 1
    echo "[DRY-RUN] Destino: $dest"
else
    if not mkdir -p "$dest"
        echo "ERROR: no se pudo crear $dest" >&2
        exit 1
    end
end
for f in $files
    if not test -e "$f"
        echo "ERROR: no existe $f"
        exit 1
    end
    set -l abs (realpath "$f")
    set -l rel (string trim -l -c / "$abs")
    set -l target "$dest/$rel"
    if test $dry -eq 1
        echo "[DRY-RUN] $abs -> $target"
    else
        if not mkdir -p (dirname "$target")
            echo "ERROR: no se pudo crear directorio "(dirname "$target") >&2
            exit 1
        end
        if not cp -a "$abs" "$target"
            echo "ERROR: no se pudo copiar $abs -> $target" >&2
            exit 1
        end
        echo "$abs" >> "$dest/MANIFEST.txt"
        echo "OK: $abs -> $target"
    end
end
if test $dry -eq 0
    echo "Backup creado: $stamp ($dest)"
end
