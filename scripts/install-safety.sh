#!/bin/sh
# Shared ownership checks for repository-backed install/remove scripts.
mommaur_managed_dir() {
  [ ! -L "$1" ] && [ -d "$1" ] && [ ! -L "$1/.mommaur-managed" ] && [ -f "$1/.mommaur-managed" ] && grep -q '^MOMMAUR ' "$1/.mommaur-managed"
}
mommaur_check_dest() {
  md_path=$1
  if [ -L "$md_path" ]; then echo "Refusing to replace symbolic-link directory: $md_path" >&2; return 1; fi
  if [ -e "$md_path" ]; then
    mommaur_managed_dir "$md_path" || { echo "Refusing to replace unowned directory or file: $md_path" >&2; return 1; }
    md_owner=$(stat -c %u -- "$md_path" 2>/dev/null) || { echo "Cannot verify destination ownership: $md_path" >&2; return 1; }
    md_marker_owner=$(stat -c %u -- "$md_path/.mommaur-managed" 2>/dev/null) || { echo "Cannot verify marker ownership: $md_path" >&2; return 1; }
    md_uid=$(id -u) || return 1
    [ "$md_owner" = "$md_uid" ] && [ "$md_marker_owner" = "$md_uid" ] || { echo "Refusing to replace a directory owned by another UID: $md_path" >&2; return 1; }
  fi
}
mommaur_check_launcher() {
  ml_path=$1; ml_target=$2
  if [ -L "$ml_path" ]; then
    [ "$(readlink "$ml_path")" = "$ml_target" ] || { echo "Refusing to replace unexpected launcher symlink: $ml_path" >&2; return 1; }
    ml_owner=$(stat -c %u -- "$ml_path" 2>/dev/null) || { echo "Cannot verify launcher ownership: $ml_path" >&2; return 1; }
    [ "$ml_owner" = "$(id -u)" ] || { echo "Refusing to replace a launcher owned by another UID: $ml_path" >&2; return 1; }
  elif [ -e "$ml_path" ]; then
    echo "Refusing to replace unrelated launcher file: $ml_path" >&2; return 1
  fi
}
mommaur_require_absent() {
  for ma_path do
    if [ -e "$ma_path" ] || [ -L "$ma_path" ]; then echo "Refusing to overwrite pre-existing temporary path: $ma_path" >&2; return 1; fi
  done
}
# Newline-delimited manifests cannot represent every Linux filename safely.
mommaur_reject_newlines() {
  mr_dir=$1; MR_NL='
'
  export MR_NL
  find "$mr_dir" -mindepth 1 -exec sh -c '
    for mr_path do
      case $mr_path in *"$MR_NL"*) exit 1;; esac
    done
  ' sh {} +
}
# Refuse to discard files which are not represented in the staged release.
# The comparison is type-aware and never follows a symbolic link.
mommaur_check_preserve_tree() {
  mp_old=$1; mp_new=$2
  [ ! -L "$mp_old" ] && [ ! -L "$mp_new" ] || { echo 'Refusing a symbolic-link tree root' >&2; return 1; }
  [ -d "$mp_old" ] || return 0
  find "$mp_old" -mindepth 1 -exec sh -c '
    mp_old=$1; mp_new=$2; shift 2
    for mp_path do
      mp_rel=${mp_path#"$mp_old"/}
      [ ! -L "$mp_path" ] || { echo "Refusing to replace a symbolic link in managed data: $mp_path" >&2; exit 1; }
      [ ! -L "$mp_new/$mp_rel" ] || { echo "Refusing to replace a staged symbolic link: $mp_new/$mp_rel" >&2; exit 1; }
      if [ -d "$mp_path" ]; then
        [ -d "$mp_new/$mp_rel" ] || { echo "Refusing to remove unrecognized directory: $mp_path" >&2; exit 1; }
      elif [ -f "$mp_path" ]; then
        [ -f "$mp_new/$mp_rel" ] || { echo "Refusing to remove unrecognized file: $mp_path" >&2; exit 1; }
      else
        echo "Refusing to remove a special file: $mp_path" >&2; exit 1
      fi
    done
  ' sh "$mp_old" "$mp_new" {} +
}

# Write a deterministic allowlist into the ownership marker.  The marker
# itself is excluded; every other file and directory must be listed before
# the directory can be removed.
mommaur_write_manifest() {
  mw_dir=$1; mw_label=$2
  [ -d "$mw_dir" ] && [ ! -L "$mw_dir" ] || return 1
  mommaur_reject_newlines "$mw_dir" || return 1
  {
    printf 'MOMMAUR %s\n' "$mw_label"
    (CDPATH= cd -- "$mw_dir" && find . -mindepth 1 ! -path './.mommaur-managed' -printf '%y %P\n' | awk '{printf "%s%s\n", toupper(substr($0, 1, 1)), substr($0, 2)}' | LC_ALL=C sort)
  } >"$mw_dir/.mommaur-managed"
}

mommaur_verify_manifest() {
  mv_dir=$1
  [ -d "$mv_dir" ] || return 0
  [ ! -L "$mv_dir" ] && [ -f "$mv_dir/.mommaur-managed" ] && [ ! -L "$mv_dir/.mommaur-managed" ] || return 1
  mommaur_reject_newlines "$mv_dir" || { echo "Refusing a tree with newline-containing paths: $mv_dir" >&2; return 1; }
  awk '
    NR == 1 { if ($0 !~ /^MOMMAUR /) exit 1; next }
    $0 == "" { next }
    {
      if (substr($0, 1, 1) != "F" && substr($0, 1, 1) != "D") exit 1
      if (substr($0, 2, 1) != " ") exit 1
      path = substr($0, 3)
      if (path == "" || path ~ /^\//) exit 1
      n = split(path, parts, "/")
      for (i = 1; i <= n; i++) if (parts[i] == "." || parts[i] == "..") exit 1
      if (seen[path]++) exit 1
      count++
    }
    END { if (count == 0) exit 1 }
  ' "$mv_dir/.mommaur-managed" || { echo "Refusing to remove a legacy or malformed MOMMAUR manifest: $mv_dir" >&2; return 1; }
  (
    CDPATH= cd -- "$mv_dir" && find . -mindepth 1 ! -path './.mommaur-managed' -exec sh -c '
      mv_marker=$1; shift
      for mv_path do
        mv_rel=${mv_path#./}
        if [ -L "$mv_path" ]; then echo "Refusing to remove a symbolic link in managed data: $mv_path" >&2; exit 1; fi
        if [ -f "$mv_path" ]; then mv_type=F
        elif [ -d "$mv_path" ]; then mv_type=D
        else echo "Refusing to remove a special file: $mv_path" >&2; exit 1; fi
        if ! grep -F -x -- "$mv_type $mv_rel" "$mv_marker" >/dev/null 2>&1; then
          echo "Refusing to remove unrecognized managed path: $mv_path" >&2; exit 1
        fi
      done
    ' sh "$mv_dir/.mommaur-managed" {} +
  ) || { echo "Refusing to remove unrecognized MOMMAUR files: $mv_dir" >&2; return 1; }
}
