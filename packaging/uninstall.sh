#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
. "$ROOT/scripts/install-safety.sh"
printf 'Remove MOMMAUR program files? Configuration and history are preserved. [y/N] '
read answer || exit 0
[ "$answer" = y ] || [ "$answer" = Y ] || exit 0
if pacman -Qq mommaur >/dev/null 2>&1; then
 if [ "$(id -u)" -eq 0 ]; then pacman -Rns mommaur; else sudo pacman -Rns mommaur; fi
 printf 'Package removed; user data remains untouched.\n'
 exit 0
fi
[ "$(id -u)" -eq 0 ] || { echo 'Run with sudo to remove a system installation.' >&2; exit 1; }
LINK=/usr/local/bin/mommaur
KNOWN=0
for path in /usr/local/lib/mommaur /usr/local/opt/mommaur; do
 if [ -L "$path" ]; then echo "Refusing symbolic-link install directory: $path" >&2; exit 1; fi
 if [ -e "$path" ]; then
  mommaur_check_dest "$path" || exit 1
  mommaur_verify_manifest "$path" || exit 1
  KNOWN=1
 fi
done
if [ -e "$LINK" ] || [ -L "$LINK" ]; then
 [ -L "$LINK" ] || { echo "Refusing to remove unrelated launcher: $LINK" >&2; exit 1; }
 target=$(readlink "$LINK")
 case "$target" in /usr/local/lib/mommaur/bin/mommaur) [ -d /usr/local/lib/mommaur ];; /usr/local/opt/mommaur/bin/mommaur) [ -d /usr/local/opt/mommaur ];; *) echo "Refusing to remove unrelated launcher: $LINK" >&2; exit 1;; esac
 mommaur_check_launcher "$LINK" "$target" || exit 1
 [ "$KNOWN" -eq 1 ] || { echo 'Launcher has no marked MOMMAUR installation; refusing removal.' >&2; exit 1; }
fi
if [ -L "$LINK" ]; then rm -f -- "$LINK"; fi
for path in /usr/local/lib/mommaur /usr/local/opt/mommaur; do
 if [ -d "$path" ]; then rm -rf -- "$path"; fi
done
printf 'Program files removed; user data remains in ~/.local/share/mommaur.\n'
