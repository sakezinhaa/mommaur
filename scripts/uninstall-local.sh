#!/bin/sh
set -eu
PREFIX=${PREFIX:-/usr/local}; DEST="$PREFIX/opt/mommaur"; LINK="$PREFIX/bin/mommaur"
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
. "$ROOT/scripts/install-safety.sh"
for tool in stat id readlink rm grep; do command -v "$tool" >/dev/null 2>&1 || { echo "Missing dependency: $tool" >&2; exit 1; }; done
case "$PREFIX" in /*) ;; *) echo 'PREFIX must be an absolute path.' >&2; exit 1;; esac
[ ! -L "$PREFIX" ] && [ ! -L "$PREFIX/opt" ] && [ ! -L "$PREFIX/bin" ] || { echo 'Refusing symbolic-link installation path.' >&2; exit 1; }
printf 'Remove only MOMMAUR program files at %s? User data will be preserved. [y/N] ' "$DEST"
read answer || exit 0
[ "$answer" = y ] || [ "$answer" = Y ] || exit 0
mommaur_check_dest "$DEST"
if [ -d "$DEST" ]; then mommaur_verify_manifest "$DEST" || exit 1; fi
if [ -L "$LINK" ]; then
  [ "$(readlink "$LINK")" = "$DEST/bin/mommaur" ] || { echo "Refusing to remove unrelated launcher: $LINK" >&2; exit 1; }
  rm -f "$LINK"
elif [ -e "$LINK" ]; then echo "Refusing to remove non-symlink launcher: $LINK" >&2; exit 1
fi
if [ -d "$DEST" ]; then rm -rf -- "$DEST"; fi
printf 'Program removed; MOMMAUR user data was preserved.\n'
