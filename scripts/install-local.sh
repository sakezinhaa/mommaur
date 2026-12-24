#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
. "$ROOT/scripts/install-safety.sh"
PREFIX=${PREFIX:-/usr/local}
DEST="$PREFIX/opt/mommaur"
BINDIR="$PREFIX/bin"
if [ "$PREFIX" = /usr/local ] || [ "$PREFIX" = /usr ]; then
  [ "$(id -u)" -eq 0 ] || { echo 'System installation needs root; use sudo make install or set PREFIX=$HOME/.local.' >&2; exit 1; }
fi
for tool in lua cp mv mkdir rm ln chmod readlink stat id grep sed head find; do command -v "$tool" >/dev/null 2>&1 || { echo "Missing dependency: $tool" >&2; exit 1; }; done
lua -e 'assert(_VERSION == "Lua 5.4" or _VERSION == "Lua 5.5", "Lua 5.4 or compatible Lua 5.5 is required")' >/dev/null 2>&1 || { echo 'Lua 5.4 or compatible Lua 5.5 is required.' >&2; exit 1; }
case "$PREFIX" in /*) ;; *) echo 'PREFIX must be an absolute path.' >&2; exit 1;; esac
[ ! -L "$PREFIX" ] || { echo "Refusing symbolic-link prefix: $PREFIX" >&2; exit 1; }
mkdir -p "$PREFIX/opt" "$BINDIR"
[ ! -L "$PREFIX/opt" ] && [ ! -L "$BINDIR" ] || { echo 'Refusing symbolic-link installation parent.' >&2; exit 1; }
NEW="$DEST.new.$$"; OLD="$DEST.old.$$"; LINK="$BINDIR/mommaur"; LINKTMP="$BINDIR/.mommaur.$$"; OLDLINK="$BINDIR/.mommaur.old.$$"
STAGED=0
cleanup() { [ "$STAGED" -eq 1 ] || return 0; rm -rf "$NEW" "$LINKTMP"; }
trap cleanup EXIT
mommaur_check_dest "$DEST"
mommaur_check_launcher "$LINK" "$DEST/bin/mommaur"
mommaur_require_absent "$NEW" "$OLD" "$LINKTMP" "$OLDLINK"
STAGED=1
mkdir -p "$NEW/bin"
cp "$ROOT/main.lua" "$ROOT/bin-mommaur" "$NEW/"
cp -R "$ROOT/src" "$ROOT/LICENSE" "$ROOT/README.md" "$NEW/"
cp "$NEW/bin-mommaur" "$NEW/bin/mommaur"; chmod 755 "$NEW/bin/mommaur"
mommaur_write_manifest "$NEW" 'local install' || { echo 'Could not write the MOMMAUR file manifest.' >&2; exit 1; }
mommaur_verify_manifest "$NEW" || { echo 'Staged MOMMAUR files failed manifest validation.' >&2; exit 1; }
if [ -e "$DEST" ]; then
  if ! mommaur_check_preserve_tree "$DEST" "$NEW"; then echo 'Local installation refused: unrecognized files would be removed; previous files are untouched.' >&2; exit 1; fi
  mv "$DEST" "$OLD"
fi
if ! mv "$NEW" "$DEST"; then [ ! -e "$OLD" ] || mv "$OLD" "$DEST"; exit 1; fi
if [ -e "$LINK" ] || [ -L "$LINK" ]; then
  if ! mv "$LINK" "$OLDLINK"; then
    rm -rf "$DEST"; [ ! -e "$OLD" ] || mv "$OLD" "$DEST"; echo 'Local installation failed; previous files restored.' >&2; exit 1
  fi
fi
if ! ln -s "$DEST/bin/mommaur" "$LINKTMP" || ! mv -f "$LINKTMP" "$LINK" || ! "$LINK" --version >/dev/null 2>&1; then
  rm -f "$LINKTMP" "$LINK"; [ ! -e "$OLDLINK" ] || mv "$OLDLINK" "$LINK"; rm -rf "$DEST"; [ ! -e "$OLD" ] || mv "$OLD" "$DEST"
  echo 'Local installation failed; previous files restored.' >&2; exit 1
fi
rm -rf "$OLD" "$OLDLINK"
trap - EXIT
printf 'Installed MOMMAUR %s at %s\nRun: %s\n' "$(sed -n 's/.*version="\([^"]*\)".*/\1/p' "$ROOT/src/config.lua" | head -n1)" "$DEST" "$LINK"
