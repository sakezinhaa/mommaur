#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
. "$ROOT/scripts/install-safety.sh"
TMP=$(mktemp -d -p "${TMPDIR:-/tmp}" "mommaur-safety.XXXXXXXX")
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
unknown="$TMP/unknown"; mkdir "$unknown"; printf 'keep\n' >"$unknown/sentinel"
if mommaur_check_dest "$unknown" 2>/dev/null; then echo 'accepted an unmarked directory' >&2; exit 1; fi
test "$(cat "$unknown/sentinel")" = keep
managed="$TMP/managed"; mkdir "$managed"; printf 'MOMMAUR local install\n' >"$managed/.mommaur-managed"
mommaur_check_dest "$managed"
target="$TMP/target"; mkdir "$target"; ln -s "$target" "$TMP/dest-link"
if mommaur_check_dest "$TMP/dest-link" 2>/dev/null; then echo 'accepted a destination symlink' >&2; exit 1; fi
mkdir "$TMP/bin"; printf 'foreign launcher\n' >"$TMP/bin/mommaur"
if mommaur_check_launcher "$TMP/bin/mommaur" "$managed/bin/mommaur" 2>/dev/null; then echo 'accepted a regular unrelated launcher' >&2; exit 1; fi
test "$(cat "$TMP/bin/mommaur")" = 'foreign launcher'
ln -s "$managed/bin/mommaur" "$TMP/bin/managed"
mommaur_check_launcher "$TMP/bin/managed" "$managed/bin/mommaur"
ln -s "$target" "$TMP/bin/unexpected"
if mommaur_check_launcher "$TMP/bin/unexpected" "$managed/bin/mommaur" 2>/dev/null; then echo 'accepted an unexpected launcher symlink' >&2; exit 1; fi
printf 'reserved\n' >"$TMP/reserved"
if mommaur_require_absent "$TMP/reserved" 2>/dev/null; then echo 'accepted an occupied transaction path' >&2; exit 1; fi
test "$(cat "$TMP/reserved")" = reserved
preserve_old="$TMP/old tree"; preserve_new="$TMP/new tree"; mkdir -p "$preserve_old/src" "$preserve_new/src"
printf 'common\n' >"$preserve_old/src/common.lua"; printf 'common\n' >"$preserve_new/src/common.lua"
printf 'user setting\n' >"$preserve_old/src/user.conf"
if mommaur_check_preserve_tree "$preserve_old" "$preserve_new" 2>/dev/null; then echo 'accepted an unknown managed file' >&2; exit 1; fi
test "$(cat "$preserve_old/src/user.conf")" = 'user setting'
rm "$preserve_old/src/user.conf"; printf 'new file\n' >"$preserve_new/src/new.lua"
mommaur_check_preserve_tree "$preserve_old" "$preserve_new"
ln -s "$preserve_old/src/common.lua" "$preserve_old/src/link"
if mommaur_check_preserve_tree "$preserve_old" "$preserve_new" 2>/dev/null; then echo 'accepted a symlink in managed data' >&2; exit 1; fi
manifest_dir="$TMP/manifest"; mkdir "$manifest_dir"; printf 'program\n' >"$manifest_dir/main.lua"; mommaur_write_manifest "$manifest_dir" 'test'; mommaur_verify_manifest "$manifest_dir"
printf 'do not delete\n' >"$manifest_dir/user.conf"
if mommaur_verify_manifest "$manifest_dir" 2>/dev/null; then echo 'accepted an unlisted file during uninstall validation' >&2; exit 1; fi
test "$(cat "$manifest_dir/user.conf")" = 'do not delete'
newline_dir="$TMP/newline"; mkdir "$newline_dir"; printf 'program\n' >"$newline_dir/main.lua"
printf 'unexpected\n' >"$newline_dir/$(printf 'bad\nname.lua')"
if mommaur_write_manifest "$newline_dir" 'test' 2>/dev/null; then echo 'accepted newline-containing paths in a manifest tree' >&2; exit 1; fi
test ! -e "$newline_dir/.mommaur-files"
if [ "$(id -u)" -eq 0 ]; then
  foreign="$TMP/foreign-uid"; mkdir "$foreign"; printf 'MOMMAUR test\n' >"$foreign/.mommaur-managed"; chown 1 "$foreign" "$foreign/.mommaur-managed"
  if mommaur_check_dest "$foreign" 2>/dev/null; then echo 'accepted a directory owned by another UID' >&2; exit 1; fi
  ln -s "$managed/bin/mommaur" "$TMP/bin/foreign-link"; chown -h 1 "$TMP/bin/foreign-link"
  if mommaur_check_launcher "$TMP/bin/foreign-link" "$managed/bin/mommaur" 2>/dev/null; then echo 'accepted a launcher owned by another UID' >&2; exit 1; fi
fi
echo 'Install ownership and symlink safety tests passed'
