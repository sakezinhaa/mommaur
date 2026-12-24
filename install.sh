#!/bin/sh
# MOMMAUR bootstrap. This file is safe to run through curl | sh: every release
# artifact is authenticated and structurally validated before a destination is touched.
set -u
REPO=${MOMMAUR_REPO:-sakezinhaa/mommaur}
OS_RELEASE=${MOMMAUR_OS_RELEASE:-/etc/os-release}
MODE=${MOMMAUR_INSTALL_MODE:-user}
STYLE=${MOMMAUR_BOOTSTRAP_STYLE:-ULTRA}
TTY=0; COLOR=0; TRUECOLOR=0
if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; then TTY=1; fi
if [ "$TTY" -eq 1 ] && [ "${NO_COLOR+x}" != x ]; then COLOR=1; fi
case "$STYLE" in ULTRA|BALANCED|ACCESSIBLE) ;; *) STYLE=ULTRA;; esac
if [ "${MOMMAUR_ACCESSIBLE:-0}" = 1 ] || [ "${MOMMAUR_REDUCE_MOTION:-0}" = 1 ]; then STYLE=ACCESSIBLE; fi
case "${COLORTERM:-}" in truecolor|24bit) TRUECOLOR=1;; esac
case "${TERM:-}" in *direct*|*kitty*|*wezterm*|*ghostty*) TRUECOLOR=1;; esac
# Accessible mode must disable color as well as motion, even on a truecolor TTY.
if [ "$STYLE" = ACCESSIBLE ]; then COLOR=0; fi
if [ "$COLOR" -eq 1 ] && [ "$TRUECOLOR" -eq 1 ] && [ "$STYLE" = ULTRA ]; then COLOR_MODE=rgb
elif [ "$COLOR" -eq 1 ]; then COLOR_MODE=ansi
else COLOR_MODE=none; fi
ANIM=0
if [ "$TTY" -eq 1 ] && [ "$STYLE" != ACCESSIBLE ] && [ "$COLOR_MODE" != none ]; then ANIM=1; fi
ERASE=; [ "$COLOR_MODE" = none ] || ERASE='\033[K'
if [ "$COLOR_MODE" = rgb ]; then
  VIOLET='\033[38;2;36;24;47m'; PLUM='\033[38;2;51;33;63m'; MUTED='\033[38;2;84;58;106m'; LAVENDER='\033[38;2;128;100;162m'; LILAC='\033[38;2;185;154;217m'; LIGHT='\033[38;2;216;196;236m'; PINK='\033[38;2;231;183;216m'; BLUSH='\033[38;2;243;217;234m'; MIST='\033[38;2;190;179;201m'; RED='\033[38;2;231;183;216m'; DIM='\033[38;2;190;179;201m'; BG0='\033[48;2;23;18;31m'; BG1='\033[48;2;36;24;47m'; BG2='\033[48;2;51;33;63m'; RESET='\033[0m'; BOLD='\033[1m'
  G1=$LAVENDER; G2=$LILAC; G3=$LIGHT; G4=$PINK; G5=$BLUSH
elif [ "$COLOR_MODE" = ansi ]; then
  VIOLET='\033[40m'; PLUM='\033[40m'; MUTED='\033[35m'; LAVENDER='\033[35;1m'; LILAC='\033[95;1m'; LIGHT='\033[97;1m'; PINK='\033[95m'; BLUSH='\033[97;1m'; MIST='\033[90m'; RED='\033[91;1m'; DIM='\033[90m'; BG0='\033[40m'; BG1='\033[40m'; BG2='\033[40m'; RESET='\033[0m'; BOLD='\033[1m'
  G1=$LAVENDER; G2=$LILAC; G3=$LIGHT; G4=$PINK; G5=$BLUSH
else
  VIOLET= PLUM= MUTED= LAVENDER= LILAC= LIGHT= PINK= BLUSH= MIST= RED= DIM= BG0= BG1= BG2= RESET= BOLD= G1= G2= G3= G4= G5=
fi
CYAN=$LILAC; GOLD=$BLUSH; GREEN=$LIGHT
esc() { printf '%b' "$1"; }
gradient_color() {
  # Restrained lavender lighting; never cycle through unrelated hues.
  case "${1:-0}" in
    0) esc "$G1";;
    1) esc "$G2";;
    2) esc "$G3";;
    3) esc "$G4";;
    *) esc "$G5";;
  esac
}
logo() {
  [ "$TTY" -eq 1 ] || return 0
  printf '\n'
  esc "$BG0"
  printf '  ╭──────────────────────────────────────────────────────────────╮\n'
  printf '  │'
  gradient_color 1
  printf '  |\\_/|   |\\_/|   |\\_/|     |\\_/|   |\\_/|   |\\_/|  '
  esc "$G4$BOLD"
  printf '✦          '
  esc "$BG0$G2"
  printf '│\n  │'
  gradient_color 0
  printf '  |  |    |  |    |  |     |  |    |  |    |  |               '
  esc "$G4$BOLD"
  printf '│'
  esc "$BG0$G2"
  printf '\n  │'
  gradient_color 2
  printf '             MOMMAUR · MOMMY AUR BOOTSTRAP                    '
  esc "$G4$BOLD"
  printf '│\n  ╰──────────────────────────────────────────────────────────────╯\n'
  esc "$RESET"
  gradient_color 3
  printf '    Fufu~ a Mommy vai preparar tudo para você...\n'
  esc "$DIM"
  printf '    Secure release installer · HTTPS · SHA-256 verified\n\n'
  esc "$RESET"
}
banner() {
  [ "$TTY" -eq 1 ] || return 0
  if [ "$ANIM" -eq 0 ]; then
    printf '\n'
    printf '%s\n' '  /\_/\    ✦' ' ( o.o )   MOMMAUR' '  > ^ <    MOMMY AUR BOOTSTRAP'
    printf '    Fufu~ a Mommy está preparando tudo para você...\n    Secure release installer · HTTPS · SHA-256 verified\n\n'
    return
  fi
  FRAME=0
  FRAME_MAX=8
  [ "$STYLE" = BALANCED ] && FRAME_MAX=4
  while [ "$FRAME" -lt "$FRAME_MAX" ]; do
    printf '\033[H\033[2J'
    logo
    # A quiet constellation, kept outside the wordmark and the text.
    case $((FRAME % 4)) in
      0) SPECKS='·    ✧       ˚        ✦';;
      1) SPECKS='  ✧    ·        ✦       ˚';;
      2) SPECKS='    ˚       ✦       ·    ✧';;
      *) SPECKS='✦       ˚       ✧       ·';;
    esac
    gradient_color 3
    printf '    %s\n' "$SPECKS"
    esc "$DIM"
    printf '    lavender atmosphere · secure by design\n'
    esc "$RESET"
    if [ "$STYLE" = BALANCED ]; then sleep 0.1; else sleep 0.065; fi
    FRAME=$((FRAME + 1))
  done
}
STEP=0
mommy_step_message() {
  case "$1" in
    1) printf 'Fufu~ preparando um cantinho seguro...';;
    2) printf 'Deixa a Mommy conhecer o seu sistema...';;
    3) printf 'Procurando a arquitetura perfeita...';;
    4) printf 'Reunindo os ingredientes com carinho...';;
    5) printf 'Consultando a nuvem do GitHub...';;
    6) printf 'Escolhendo o pacote certo para você...';;
    7) printf 'Trago tudo com amor e bytes medidos...';;
    8) printf 'Conferindo cada byte com cuidado...';;
    9) printf 'Abrindo o presente com segurança...';;
    10) printf 'Montando tudo no seu lugar...';;
    11) printf 'Testando se a Mommy está prontinha...';;
    12) printf 'Quase lá, fufu~ finalizando...';;
  esac
}
step_start() {
  STEP=$1; STEP_TEXT=$2
  if [ "$ANIM" -eq 1 ]; then
    ENTRY=0; ENTRY_MAX=2; [ "$STYLE" = BALANCED ] && ENTRY_MAX=1
    while [ "$ENTRY" -lt "$ENTRY_MAX" ]; do
      case $((ENTRY % 4)) in 0) SPIN=◌;; 1) SPIN=◍;; 2) SPIN=◉;; *) SPIN=◎;; esac
      printf '\r'; esc "$CYAN$BOLD"; printf '  %s  %02d  %s' "$SPIN" "$STEP" "$STEP_TEXT"; esc "$RESET\033[K"
      sleep 0.035; ENTRY=$((ENTRY + 1))
    done
    printf '\r'; esc "$LILAC"; printf '  ✦ %02d  %s  ' "$STEP" "$STEP_TEXT"; mommy_step_message "$STEP"; esc "$RESET\033[K"; printf '\n'
  else printf 'RUN  %02d  %s\n' "$STEP" "$STEP_TEXT"; fi
}
step_done() {
  if [ "$ANIM" -eq 1 ]; then printf '\r'; esc "$GREEN$BOLD"; printf '  ✓  %02d  %s  ✧\033[K\n' "$STEP" "$STEP_TEXT"; esc "$RESET"; else printf 'PASS %02d  %s\n' "$STEP" "$STEP_TEXT"; fi
}
step_fail() {
  if [ "$ANIM" -eq 1 ]; then printf '\r'; esc "$RED$BOLD"; printf '  ×  %02d  %s  ·\033[K\n' "$STEP" "$STEP_TEXT"; esc "$RESET"; else printf 'FAIL %02d  %s\n' "$STEP" "$STEP_TEXT"; fi
}
fail() {
  code=${2:-1}; step_fail
  if [ "$ANIM" -eq 1 ]; then esc "$RED$BOLD"; printf '  Mommy diz: vamos revisar isso com carinho...\n'; esc "$RESET"; fi
  printf 'MOMMAUR bootstrap: %s\n' "$1" >&2; exit "$code"
}
celebrate() {
  [ "$ANIM" -eq 1 ] || return 0
  FRAME=0
  while [ "$FRAME" -lt 8 ]; do
    case $((FRAME % 4)) in
      0) FRAME_COLOR=$PINK; SPECKS='✦  ·  ✧  ˚';;
      1) FRAME_COLOR=$LILAC; SPECKS='·  ✦  ˚  ✧';;
      2) FRAME_COLOR=$CYAN; SPECKS='✧  ˚  ✦  ·';;
      *) FRAME_COLOR=$GOLD; SPECKS='˚  ✧  ·  ✦';;
    esac
    printf '\r'; esc "$FRAME_COLOR$BOLD"; printf '  %s  MOMMAUR %s INSTALLED  ✦\033[K' "$SPECKS" "${TAG#v}"; esc "$RESET"
    if [ "$STYLE" = BALANCED ]; then sleep 0.1; else sleep 0.06; fi
    FRAME=$((FRAME + 1))
  done
  printf '\r\033[K'
}
banner
step_start 1 'Initializing secure bootstrap'
command -v mktemp >/dev/null 2>&1 || fail 'mktemp is required.'
TMP=$(mktemp -d "${TMPDIR:-/tmp}/mommaur-install.XXXXXXXX") || fail 'Could not create a private temporary directory.'
chmod 700 "$TMP" || fail 'Could not secure the temporary directory.'
DL_PID=; DEST_MOVED=0; NEW_INSTALLED=0; OLD_LINK_MOVED=0; NEW_LINK_INSTALLED=0; COMMITTED=0
DEST=; OLD=; NEW=; LINK=; OLDLINK=; LINKTMP=
rollback() {
  [ "$COMMITTED" -eq 0 ] || return 0
  if [ "$NEW_INSTALLED" -eq 1 ] && [ -n "$DEST" ] && [ -d "$DEST" ] && [ ! -L "$DEST" ] && [ -f "$DEST/.mommaur-managed" ] && [ ! -L "$DEST/.mommaur-managed" ]; then rm -rf -- "$DEST"; fi
  if [ "$NEW_LINK_INSTALLED" -eq 1 ] && [ -L "$LINK" ] && [ "$(readlink "$LINK" 2>/dev/null || true)" = "$DEST/bin/mommaur" ]; then rm -f -- "$LINK"; fi
  if [ "$OLD_LINK_MOVED" -eq 1 ] && [ -n "$OLDLINK" ] && { [ -e "$OLDLINK" ] || [ -L "$OLDLINK" ]; }; then [ ! -e "$LINK" ] && [ ! -L "$LINK" ] && mv -- "$OLDLINK" "$LINK" || :; fi
  if [ "$DEST_MOVED" -eq 1 ] && [ -n "$OLD" ] && [ -d "$OLD" ] && [ ! -e "$DEST" ] && [ ! -L "$DEST" ]; then mv -- "$OLD" "$DEST" || :; fi
  [ -z "$NEW" ] || { [ ! -e "$NEW" ] && [ ! -L "$NEW" ] || rm -rf -- "$NEW"; }
  [ -z "$LINKTMP" ] || { [ ! -e "$LINKTMP" ] && [ ! -L "$LINKTMP" ] || rm -f -- "$LINKTMP"; }
}
cleanup() {
  rc=$?
  if [ -n "$DL_PID" ]; then kill "$DL_PID" 2>/dev/null || :; wait "$DL_PID" 2>/dev/null || :; fi
  if [ "$rc" -ne 0 ]; then rollback; fi
  [ -z "${TMP:-}" ] || { [ ! -d "$TMP" ] || rm -rf -- "$TMP"; }
}
trap cleanup 0
trap 'exit 130' INT
trap 'exit 129' HUP
trap 'exit 143' TERM
step_done

step_start 2 'Detecting Linux distribution'
case "$(uname -s 2>/dev/null || true)" in Linux) ;; *) fail 'Linux is required.';; esac
[ -r "$OS_RELEASE" ] || fail "Cannot identify distribution: $OS_RELEASE is missing."
. "$OS_RELEASE"
case "${ID:-} ${ID_LIKE:-}" in *arch*|*manjaro*|*endeavouros*|*garuda*) ;; *) fail "Arch Linux or an Arch derivative is required (detected: ${PRETTY_NAME:-unknown}).";; esac
step_done

step_start 3 'Detecting supported architecture'
case "$(uname -m)" in x86_64|amd64) ARCH=x86_64;; aarch64|arm64) fail 'No aarch64 release artifact has been built and validated.';; *) fail "Unsupported architecture: $(uname -m).";; esac
step_done

step_start 4 'Checking required dependencies'
MISSING=; for tool in curl tar sha256sum awk uname mktemp chmod id readlink mkdir cp mv rm ln wc stat grep find dirname lua; do command -v "$tool" >/dev/null 2>&1 || MISSING="$MISSING $tool"; done
[ -z "$MISSING" ] || fail "Install these dependencies, then retry:$MISSING"
lua -e 'assert(_VERSION == "Lua 5.4" or _VERSION == "Lua 5.5")' >/dev/null 2>&1 || fail 'Install Lua 5.4 (or compatible Lua 5.5) and retry.'
step_done

step_start 5 'Querying the latest stable GitHub Release'
case "$REPO" in */*) OWNER=${REPO%%/*}; NAME=${REPO#*/};; *) fail 'MOMMAUR_REPO must use owner/repository format (official default: sakezinhaa/mommaur).';; esac
case "$OWNER/$NAME" in *[!A-Za-z0-9_.-]*/*|*/*[!A-Za-z0-9_.-]*|'/'|*/'') fail 'MOMMAUR_REPO must use owner/repository format (official default: sakezinhaa/mommaur).';; esac
[ -n "$OWNER" ] && [ -n "$NAME" ] || fail 'MOMMAUR_REPO must use owner/repository format (official default: sakezinhaa/mommaur).'
API="https://api.github.com/repos/$OWNER/$NAME/releases/latest"
curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 --connect-timeout 10 --max-time 30 "$API" -o "$TMP/release.json" || fail 'GitHub Releases API unavailable; check network, repository, and rate limits.'
TAG=$(awk -F '"' '/"tag_name"[[:space:]]*:/ {print $4; exit}' "$TMP/release.json")
case "$TAG" in v[0-9]*.[0-9]*.[0-9]*) ;; *) fail 'GitHub returned no valid stable semantic-version release.';; esac
case "$TAG" in *[!A-Za-z0-9._+-]*) fail 'Release tag contains unsupported characters.';; esac
case "$TAG" in *-*) fail 'Prerelease tags are not accepted as latest stable releases.';; esac
step_done

step_start 6 'Selecting the verified platform artifact'
ASSET="mommaur-linux-$ARCH.tar.gz"
grep -F '"name": "'"$ASSET"'"' "$TMP/release.json" >/dev/null || fail "Release $TAG does not contain $ASSET."
grep -F '"name": "'"$ASSET"'.sha256"' "$TMP/release.json" >/dev/null || fail "Release $TAG has no SHA-256 manifest for $ASSET."
URL="https://github.com/$OWNER/$NAME/releases/download/$TAG/$ASSET"
SUMURL="$URL.sha256"
step_done

step_start 7 'Downloading MOMMAUR release bundle'
TOTAL=$(curl --fail --silent --show-error --location --head --proto '=https' --tlsv1.2 --connect-timeout 10 --max-time 30 "$URL" 2>/dev/null | awk 'tolower($1)=="content-length:" {gsub(/\r/,"",$2); n=$2} END {if(n ~ /^[0-9]+$/ && n>0) print n}') || TOTAL=
[ -n "$TOTAL" ] || TOTAL=unknown
: > "$TMP/$ASSET"
(
  CURL_PID=
  stop_curl() { [ -z "$CURL_PID" ] || kill "$CURL_PID" 2>/dev/null || :; [ -z "$CURL_PID" ] || wait "$CURL_PID" 2>/dev/null || :; exit 143; }
  trap stop_curl HUP INT TERM
  curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 --connect-timeout 10 --max-time 300 "$URL" -o "$TMP/$ASSET" 2>"$TMP/curl.err" &
  CURL_PID=$!; wait "$CURL_PID"; CURL_STATUS=$?
  printf '%s\n' "$CURL_STATUS" >"$TMP/download.status"
) &
DL_PID=$!; TICK=1
while [ ! -f "$TMP/download.status" ] && kill -0 "$DL_PID" 2>/dev/null; do
  GOT=$(wc -c 2>/dev/null < "$TMP/$ASSET" | awk '{print $1+0}')
  if [ "$TTY" -eq 1 ] && [ "$ANIM" -eq 0 ]; then
    if [ "$TOTAL" != unknown ]; then PCT=$(awk -v got="$GOT" -v total="$TOTAL" 'BEGIN {p=got*100/total; if(p>100)p=100; printf "%07.3f%%",p}'); printf '  Download bytes: %s / %s · %s\n' "$GOT" "$TOTAL" "$PCT"
    else printf '  Download bytes received: %s · total unknown (indeterminate)\n' "$GOT"; fi
    sleep 0.5
  elif [ "$ANIM" -eq 1 ]; then
    case $((TICK % 6)) in
      0) RING=◜; FRAME_COLOR=$PINK;;
      1) RING=◠; FRAME_COLOR=$LILAC;;
      2) RING=◝; FRAME_COLOR=$CYAN;;
      3) RING=◞; FRAME_COLOR=$GOLD;;
      4) RING=◡; FRAME_COLOR=$GREEN;;
      *) RING=◟; FRAME_COLOR=$PINK;;
    esac
    case "$TICK" in 1) TICKCHAR=✦;; 2) TICKCHAR=✧;; 3) TICKCHAR=˚;; *) TICKCHAR=·;; esac
    if [ "$TOTAL" != unknown ]; then
      RATE=$(awk -v got="$GOT" -v total="$TOTAL" 'BEGIN {p=got*100/total; if(p>100)p=100; printf "%07.3f",p}')
      PCT="${RATE}%"; BAR=$(awk -v rate="$RATE" 'BEGIN {n=int(rate*24/100); if(n>24)n=24; for(i=0;i<24;i++) printf "%s", i<n ? "━" : "─"}')
      printf '\r'; esc "$FRAME_COLOR$BOLD"; printf '  %s  07  %s  %s / %s bytes  %s  %s' "$RING" "$BAR" "$GOT" "$TOTAL" "$PCT" "$TICKCHAR"; esc "$RESET\033[K"
    else
      printf '\r'; esc "$FRAME_COLOR$BOLD"; printf '  %s  07  Downloading  %s bytes  indeterminate  %s' "$RING" "$GOT" "$TICKCHAR"; esc "$RESET\033[K"
    fi
    TICK=$((TICK % 6 + 1)); if [ "$STYLE" = BALANCED ]; then sleep 0.16; else sleep 0.06; fi
  else sleep 0.1
  fi
done
wait "$DL_PID" 2>/dev/null || :; DL_PID=
DL_STATUS=$(cat "$TMP/download.status" 2>/dev/null || printf 1)
[ "$DL_STATUS" = 0 ] || { cat "$TMP/curl.err" >&2; fail 'Release download failed or was interrupted.'; }
[ -s "$TMP/$ASSET" ] || fail 'Downloaded release is empty; refusing installation.'
if [ "$ANIM" -eq 1 ]; then printf '\r\033[K'; fi
step_done

step_start 8 'Verifying release SHA-256'
curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 --connect-timeout 10 --max-time 30 "$SUMURL" -o "$TMP/checksum" || fail 'Could not download the SHA-256 manifest.'
# A manifest may contain several artifacts, but the requested artifact must
# have exactly one well-formed entry.  In particular, never take the first
# matching hash when a duplicate or an ambiguous line is present.
EXPECTED=$(awk -v asset="$ASSET" '
  {
    sub(/\r$/, "", $0)
    if ($0 ~ /^[[:space:]]*$/) next
    if (NF != 2 || length($1) != 64 || $1 !~ /^[0-9a-fA-F]+$/) { bad=1; next }
    name=$2; sub(/^\*/, "", name)
    if (name == asset) { count++; sum=tolower($1) }
  }
  END {
    if (bad || count != 1) exit 1
    print sum
  }
' "$TMP/checksum") || fail 'Invalid, missing, duplicate, or ambiguous SHA-256 manifest.'
case "$EXPECTED" in *[!0-9a-f]*|'') fail 'Invalid SHA-256 manifest.';; esac
[ "${#EXPECTED}" -eq 64 ] || fail 'Invalid SHA-256 length.'
ACTUAL=$(sha256sum "$TMP/$ASSET" | awk '{print $1}')
[ "$EXPECTED" = "$ACTUAL" ] || fail 'SHA-256 mismatch; artifact was not installed.'
step_done

step_start 9 'Validating and preparing verified bundle contents'
ARCHIVE_SIZE=$(stat -c %s -- "$TMP/$ASSET" 2>/dev/null || printf 0)
[ "$ARCHIVE_SIZE" -gt 0 ] 2>/dev/null && [ "$ARCHIVE_SIZE" -le 104857600 ] 2>/dev/null || fail 'Release archive has an invalid or excessive compressed size.'
tar -tzf "$TMP/$ASSET" >"$TMP/archive-list" 2>"$TMP/tar.err" || fail 'Release archive is incomplete or corrupt.'
awk 'substr($0,1,1)=="/" || /(^|\/)\.\.($|\/)/ || ($0!="mommaur" && $0!~/^mommaur\//) {bad=1} END{exit bad}' "$TMP/archive-list" || fail 'Unsafe or unexpected archive paths detected.'
tar -tvzf "$TMP/$ASSET" >"$TMP/archive-details" 2>"$TMP/tar.err" || fail 'Could not inspect release archive entries.'
awk '{type=substr($1,1,1); if(type!="-" && type!="d") bad=1; if(type=="-"){if($3!~/^[0-9]+$/)bad=1; else total+=$3} if(total>104857600)bad=1} END{exit bad}' "$TMP/archive-details" || fail 'Release archive contains links, special files, or excessive uncompressed data.'
mkdir "$TMP/unpack" || fail 'Could not create extraction directory.'
tar -xzf "$TMP/$ASSET" -C "$TMP/unpack" --no-same-owner || fail 'Could not extract the verified release.'
[ -x "$TMP/unpack/mommaur/bin/mommaur" ] && [ -f "$TMP/unpack/mommaur/main.lua" ] && [ ! -L "$TMP/unpack/mommaur/.mommaur-managed" ] && [ -f "$TMP/unpack/mommaur/.mommaur-managed" ] || fail 'Verified archive is missing MOMMAUR bundle files.'
step_done

# The bootstrap is standalone (curl | sh), so keep the manifest helpers here
# rather than sourcing a repository file.
mommaur_write_manifest() {
  mw_dir=$1; mw_label=$2
  [ -d "$mw_dir" ] && [ ! -L "$mw_dir" ] || return 1
  {
    printf 'MOMMAUR %s\n' "$mw_label"
    (CDPATH= cd -- "$mw_dir" && find . -mindepth 1 ! -path './.mommaur-managed' -printf '%y %P\n' | awk '{printf "%s%s\n", toupper(substr($0, 1, 1)), substr($0, 2)}' | LC_ALL=C sort)
  } >"$mw_dir/.mommaur-managed"
}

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

case "$MODE" in
  user) PREFIX=${MOMMAUR_PREFIX:-"${HOME:?HOME is not set}/.local"}; DEST="$PREFIX/opt/mommaur"; BINDIR="$PREFIX/bin";;
  system) [ "$(id -u)" -eq 0 ] || fail 'System mode requires root for file placement. Run the installer through sudo; MOMMAUR itself runs as your normal user.'; PREFIX=/usr/local; DEST=/usr/local/lib/mommaur; BINDIR=/usr/local/bin;;
  *) fail 'MOMMAUR_INSTALL_MODE must be user or system.';;
esac
case "$PREFIX" in /*) ;; *) fail 'Installation prefix must be an absolute path.';; esac
[ ! -L "$PREFIX" ] || fail "Installation prefix is an unexpected symbolic link: $PREFIX."
mkdir -p "$(dirname "$DEST")" "$BINDIR" || fail 'Could not create installation directories.'
[ ! -L "$(dirname "$DEST")" ] && [ ! -L "$BINDIR" ] || fail 'Installation parent or bin path is an unexpected symbolic link.'
if [ -L "$DEST" ]; then fail "Refusing to replace symbolic-link destination: $DEST."; fi
if [ -e "$DEST" ]; then
  [ -d "$DEST" ] && [ ! -L "$DEST/.mommaur-managed" ] && [ -f "$DEST/.mommaur-managed" ] && grep -q '^MOMMAUR ' "$DEST/.mommaur-managed" || fail "Destination exists and is not marked as MOMMAUR-owned: $DEST. Move or inspect it manually."
  DEST_UID=$(stat -c %u -- "$DEST" 2>/dev/null) || fail "Cannot verify destination ownership: $DEST."
  MARKER_UID=$(stat -c %u -- "$DEST/.mommaur-managed" 2>/dev/null) || fail "Cannot verify marker ownership: $DEST."
  [ "$DEST_UID" = "$(id -u)" ] && [ "$MARKER_UID" = "$(id -u)" ] || fail "Refusing to replace a MOMMAUR directory owned by another UID: $DEST."
fi
for path in "$(dirname "$DEST")" "$BINDIR"; do
  [ ! -L "$path" ] || fail "Installation parent is an unexpected symbolic link: $path."
  PARENT_UID=$(stat -c %u -- "$path" 2>/dev/null) || fail "Cannot verify installation parent ownership: $path."
  [ "$PARENT_UID" = "$(id -u)" ] || fail "Refusing to install through a directory owned by another UID: $path."
done
LINK="$BINDIR/mommaur"; NEW="$DEST.new.$$"; OLD="$DEST.old.$$"; LINKTMP="$BINDIR/.mommaur.new.$$"; OLDLINK="$BINDIR/.mommaur.old.$$"
if [ -L "$LINK" ]; then
  [ "$(readlink "$LINK")" = "$DEST/bin/mommaur" ] || fail "Launcher symlink is not owned by this installation: $LINK."
  LINK_UID=$(stat -c %u -- "$LINK" 2>/dev/null) || fail "Cannot verify launcher ownership: $LINK."
  [ "$LINK_UID" = "$(id -u)" ] || fail "Refusing to replace a launcher owned by another UID: $LINK."
elif [ -e "$LINK" ]; then fail "Launcher path is an unrelated file: $LINK."; fi
for path in "$NEW" "$OLD" "$LINKTMP" "$OLDLINK"; do [ ! -e "$path" ] && [ ! -L "$path" ] || fail "Unexpected pre-existing transaction path; nothing was changed: $path"; done
step_start 10 'Installing launcher and verified files'
cp -R "$TMP/unpack/mommaur" "$NEW" || fail 'Could not stage verified release files.'
chmod 755 "$NEW/bin/mommaur" || fail 'Could not mark the launcher executable.'
mommaur_write_manifest "$NEW" 'release bundle' || fail 'Could not write the MOMMAUR file manifest.'
mommaur_check_preserve_tree "$NEW" "$NEW" || fail 'Staged MOMMAUR files contain an unsafe entry.'
if [ -e "$DEST" ]; then
  mommaur_check_preserve_tree "$DEST" "$NEW" || fail 'Unrecognized files would be removed; previous installation is untouched.'
  mv "$DEST" "$OLD" || fail 'Could not create a rollback backup of the managed installation.'
  DEST_MOVED=1
fi
mv "$NEW" "$DEST" || fail 'Could not place the new MOMMAUR directory.'
NEW_INSTALLED=1
if [ -L "$LINK" ]; then mv "$LINK" "$OLDLINK" || fail 'Could not back up the existing managed launcher.'; OLD_LINK_MOVED=1; fi
ln -s "$DEST/bin/mommaur" "$LINKTMP" || fail 'Could not create launcher symlink.'
mv "$LINKTMP" "$LINK" || fail 'Could not activate launcher symlink.'
NEW_LINK_INSTALLED=1
step_done

step_start 11 'Validating installed executable'
"$LINK" --version >"$TMP/version.out" 2>"$TMP/version.err" || { cat "$TMP/version.err" >&2; fail 'Installed launcher validation failed; rollback is in progress.'; }
grep -F "mommaur ${TAG#v}" "$TMP/version.out" >/dev/null || fail 'Installed version does not match the verified Release tag.'
step_done

step_start 12 'Finalizing installation'
COMMITTED=1
if [ "$DEST_MOVED" -eq 1 ]; then rm -rf -- "$OLD" || fail 'New install works, but old managed backup could not be removed.'; DEST_MOVED=0; fi
if [ "$OLD_LINK_MOVED" -eq 1 ]; then rm -f -- "$OLDLINK" || fail 'New launcher works, but old managed launcher backup could not be removed.'; OLD_LINK_MOVED=0; fi
step_done
celebrate
if [ "$TTY" -eq 1 ]; then
  if [ "$ANIM" -eq 1 ]; then
    printf '\n'; esc "$PINK$BOLD"; printf '  ╭────────────────────────────────────────────────────────────╮\n'; printf '  │'; esc "$RESET$GREEN$BOLD"; printf '        ✦  MOMMAUR %s INSTALLED  ✦                         ' "${TAG#v}"; esc "$PINK$BOLD"; printf '│\n'; printf '  ╰────────────────────────────────────────────────────────────╯\n'; esc "$RESET"
  else
    printf '  ✦ MOMMAUR %s INSTALLED ✦\n' "${TAG#v}"
  fi
fi
printf 'MOMMAUR %s installed successfully.\nArchitecture: %s\nLocation: %s\nIntegrity: SHA-256 verified\nRun: mommaur\nUpdate: mommaur --update\nUninstall: mommaur --uninstall\n' "${TAG#v}" "$ARCH" "$DEST"
if [ "$MODE" = user ]; then case ":${PATH:-}:" in *":$BINDIR:"*) ;; *) printf 'Add %s to PATH.\n' "$BINDIR";; esac; fi
