#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
LUA=${LUA:-lua}
export LUA
for f in "$ROOT"/main.lua "$ROOT"/src/*.lua "$ROOT"/tests/*.lua; do "$LUA" -e "assert(loadfile('$f'))"; done
(cd "$ROOT" && for t in tests/*.lua; do echo "[test] $t"; "$LUA" "$t"; done)
for script in "$ROOT/install.sh" "$ROOT/scripts/package.sh" "$ROOT/scripts/install-local.sh" "$ROOT/scripts/uninstall-local.sh" "$ROOT/scripts/install-safety.sh" "$ROOT/tests/install_safety.sh" "$ROOT/packaging/uninstall.sh"; do sh -n "$script"; done
"$ROOT/tests/install_safety.sh"
if "$LUA" -e 'assert(_VERSION == "Lua 5.4" or _VERSION == "Lua 5.5")' >/dev/null 2>&1; then
  LUA_BIN=$(CDPATH= cd -- "$(dirname -- "$(command -v "$LUA" 2>/dev/null || printf '%s' "$LUA")")" && pwd)
  PATH="$LUA_BIN:$PATH"; export PATH
  TEST_PREFIX=$(mktemp -d -p "${TMPDIR:-/tmp}" "mommaur-install-verify.XXXXXXXX")
  trap 'rm -rf "$TEST_PREFIX"' EXIT HUP INT TERM
  PREFIX="$TEST_PREFIX" "$ROOT/scripts/install-local.sh" >/dev/null
  PREFIX="$TEST_PREFIX" "$ROOT/scripts/install-local.sh" >/dev/null
  "$TEST_PREFIX/bin/mommaur" --version | grep -F 'mommaur ' >/dev/null
  REAL_LUA=$(command -v "$LUA")
  FAKEBIN="$TEST_PREFIX/fakebin"; mkdir "$FAKEBIN"
  cat > "$FAKEBIN/lua" <<EOF
#!/bin/sh
case " \${*} " in *" --version "*) exit 77;; esac
exec "$REAL_LUA" "\$@"
EOF
  chmod +x "$FAKEBIN/lua"
  if PATH="$FAKEBIN:$PATH" PREFIX="$TEST_PREFIX" "$ROOT/scripts/install-local.sh" >/dev/null 2>&1; then echo 'installer accepted a failing launcher smoke test' >&2; exit 1; fi
  test -x "$TEST_PREFIX/opt/mommaur/bin/mommaur" && test -L "$TEST_PREFIX/bin/mommaur"
  "$TEST_PREFIX/bin/mommaur" --version | grep -F 'mommaur ' >/dev/null
  if find "$TEST_PREFIX/opt" "$TEST_PREFIX/bin" \( -name '*.new.*' -o -name '*.old.*' -o -name '.mommaur.*' \) -print | grep -q .; then echo 'installer left transaction files after rollback' >&2; exit 1; fi
  printf 'keep config\n' > "$TEST_PREFIX/opt/mommaur/user.conf"
  if printf 'y\n' | PREFIX="$TEST_PREFIX" "$ROOT/scripts/uninstall-local.sh" >/dev/null 2>&1; then echo 'uninstaller removed an unlisted file' >&2; exit 1; fi
  test "$(cat "$TEST_PREFIX/opt/mommaur/user.conf")" = 'keep config' && test -L "$TEST_PREFIX/bin/mommaur"
  rm "$TEST_PREFIX/opt/mommaur/user.conf"
  printf 'y\n' | PREFIX="$TEST_PREFIX" "$ROOT/scripts/uninstall-local.sh" >/dev/null
  test ! -e "$TEST_PREFIX/opt/mommaur" && test ! -e "$TEST_PREFIX/bin/mommaur"
  OTHER_PREFIX="$TEST_PREFIX/unrelated"; mkdir -p "$OTHER_PREFIX/bin"; printf 'keep me\n' > "$OTHER_PREFIX/bin/mommaur"
  if PREFIX="$OTHER_PREFIX" "$ROOT/scripts/install-local.sh" >/dev/null 2>&1; then echo 'installer replaced an unrelated launcher' >&2; exit 1; fi
  test "$(cat "$OTHER_PREFIX/bin/mommaur")" = 'keep me'
  rm -rf "$TEST_PREFIX"
  trap - EXIT HUP INT TERM
  echo '[test] local install/uninstall integration passed'
fi
if command -v python3 >/dev/null 2>&1; then python3 "$ROOT/tests/tty_integration.py"; python3 "$ROOT/tests/install_flow.py"; python3 "$ROOT/tests/bootstrap_install.py"; python3 "$ROOT/tests/updater_uninstall.py"; fi
if command -v actionlint >/dev/null 2>&1; then actionlint "$ROOT"/.github/workflows/*.yml; else echo '[skip] actionlint not installed'; fi
if command -v shellcheck >/dev/null 2>&1; then shellcheck --severity=error -s sh "$ROOT/install.sh" "$ROOT"/scripts/*.sh "$ROOT/packaging/uninstall.sh" "$ROOT/tests/install_safety.sh"; else echo '[skip] shellcheck not installed'; fi
