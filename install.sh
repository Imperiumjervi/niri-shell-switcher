#!/bin/sh
set -eu

if ! command -v fish >/dev/null 2>&1; then
    echo "Error: 'fish' is required to run niri-shell-switcher." >&2
    exit 1
fi

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
exec fish "$SCRIPT_DIR/scripts/install.fish" "$@"
