#!/usr/bin/env python3
"""Offline release-bootstrap integration with a fake GitHub/curl transport."""
import hashlib
import json
import os
import pathlib
import fcntl
import pty
import re
import select
import signal
import shlex
import shutil
import struct
import subprocess
import tarfile
import tempfile
import termios
import time

ROOT = pathlib.Path(__file__).resolve().parents[1]


def make_fixture(base: pathlib.Path):
    stage = base / "fixture" / "mommaur"
    (stage / "bin").mkdir(parents=True)
    (stage / "src").mkdir()
    shutil.copy2(ROOT / "main.lua", stage / "main.lua")
    shutil.copy2(ROOT / "bin-mommaur", stage / "bin" / "mommaur")
    for item in (ROOT / "src").iterdir():
        if item.is_file():
            shutil.copy2(item, stage / "src" / item.name)
    (stage / ".mommaur-managed").write_text("MOMMAUR release bundle\n")
    archive = base / "release.tar.gz"
    with tarfile.open(archive, "w:gz") as tar:
        tar.add(stage, arcname="mommaur", recursive=True)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    (base / "release.sha256").write_text(f"{digest}  mommaur-linux-x86_64.tar.gz\n")
    (base / "release.json").write_text(json.dumps({"tag_name": "v1.1.1", "assets": [
        {"name": "mommaur-linux-x86_64.tar.gz"},
        {"name": "mommaur-linux-x86_64.tar.gz.sha256"},
    ]}))
    return archive


def main():
    with tempfile.TemporaryDirectory(prefix="mommaur-bootstrap-test-") as raw:
        base = pathlib.Path(raw)
        archive = make_fixture(base)
        os_release = base / "os-release"
        os_release.write_text("ID=arch\nPRETTY_NAME='Arch Linux test'\n")
        fakebin = base / "fakebin"
        fakebin.mkdir()
        curl = fakebin / "curl"
        curl.write_text("""#!/bin/sh
set -eu
head=0; out=; url=
while [ "$#" -gt 0 ]; do
  case "$1" in
    --head) head=1; shift;;
    -o) out=$2; shift 2;;
    https://*) url=$1; shift;;
    *) shift;;
  esac
done
case "$url" in
  */releases/latest) [ -z "$out" ] || cp "$FIXTURE_JSON" "$out";;
  *.tar.gz.sha256) if [ "${FIXTURE_MODE:-}" = bad-checksum ]; then printf '%064d  mommaur-linux-x86_64.tar.gz\\n' 0 >"$out"; else cp "$FIXTURE_SUM" "$out"; fi;;
  *.tar.gz)
    if [ "$head" -eq 1 ]; then printf 'HTTP/2 200\\r\\nContent-Length: %s\\r\\n\\r\\n' "$(wc -c < "$FIXTURE_ARCHIVE" | awk '{print $1}')"
    elif [ "${FIXTURE_MODE:-}" = interrupted ]; then : >"${FIXTURE_MARKER:?}"; exec sleep 10
    elif [ "${FIXTURE_MODE:-}" = failed-download ]; then printf partial >"$out"; exit 22
    elif [ "${FIXTURE_MODE:-}" = slow ]; then size=$(wc -c < "$FIXTURE_ARCHIVE" | awk '{print $1}'); blocks=$(((size+1023)/1024)); : >"$out"; i=0; while [ "$i" -lt "$blocks" ]; do dd if="$FIXTURE_ARCHIVE" bs=1024 skip="$i" count=1 2>/dev/null >>"$out"; i=$((i+1)); sleep 0.08; done
    else cp "$FIXTURE_ARCHIVE" "$out"; fi;;
  *) echo "unexpected URL: $url" >&2; exit 22;;
esac
""")
        curl.chmod(0o755)
        env = os.environ.copy()
        env.update({"PATH": str(fakebin) + os.pathsep + env["PATH"],
                    "MOMMAUR_REPO": "test-owner/test-repo",
                    "MOMMAUR_OS_RELEASE": str(os_release),
                    "FIXTURE_JSON": str(base / "release.json"),
                    "FIXTURE_SUM": str(base / "release.sha256"),
                    "FIXTURE_ARCHIVE": str(archive)})

        def run(prefix, success=True, extra=None, default_repo=False):
            child = env.copy()
            if default_repo:
                child.pop("MOMMAUR_REPO", None)
            child["MOMMAUR_PREFIX"] = str(prefix)
            if extra:
                child.update(extra)
            p = subprocess.run(["sh", str(ROOT / "install.sh")], env=child,
                               capture_output=True, text=True, timeout=20)
            assert (p.returncode == 0) == success, (p.returncode, p.stdout, p.stderr)
            return p

        owned = base / "owned"
        result = run(owned)
        assert "SHA-256 verified" in result.stdout and "MOMMAUR 1.1.1 installed successfully" in result.stdout
        assert "\x1b" not in result.stdout, "non-TTY bootstrap must not emit ANSI control bytes"
        assert (owned / "opt/mommaur/.mommaur-managed").is_file()
        launcher = owned / "bin/mommaur"
        assert launcher.is_symlink() and os.readlink(launcher) == str(owned / "opt/mommaur/bin/mommaur")
        before = (owned / "opt/mommaur/main.lua").read_bytes()
        run(owned)
        assert (owned / "opt/mommaur/main.lua").read_bytes() == before

        default_prefix = base / "default-official-repo"
        result = run(default_prefix, default_repo=True)
        assert result.returncode == 0 and (default_prefix / "bin/mommaur").is_symlink()

        preserved = base / "preserved"
        run(preserved)
        preserved_file = preserved / "opt/mommaur/user-settings.conf"
        preserved_file.write_text("keep this setting")
        old_main = (preserved / "opt/mommaur/main.lua").read_bytes()
        failed = run(preserved, success=False)
        assert "Unrecognized files would be removed" in failed.stderr
        assert preserved_file.read_text() == "keep this setting"
        assert (preserved / "opt/mommaur/main.lua").read_bytes() == old_main

        unknown = base / "unknown"
        dest = unknown / "opt/mommaur"
        dest.mkdir(parents=True)
        sentinel = dest / "keep.txt"
        sentinel.write_text("unrelated data")
        failed = run(unknown, success=False)
        assert "not marked as MOMMAUR-owned" in failed.stderr
        assert sentinel.read_text() == "unrelated data"

        unrelated_launcher = base / "launcher-file"
        bindir = unrelated_launcher / "bin"
        bindir.mkdir(parents=True)
        (bindir / "mommaur").write_text("keep launcher")
        failed = run(unrelated_launcher, success=False)
        assert "Launcher path is an unrelated file" in failed.stderr
        assert (bindir / "mommaur").read_text() == "keep launcher"

        linked = base / "linked"
        (linked / "opt").mkdir(parents=True)
        target = base / "unknown-target"
        target.mkdir()
        (target / "owned-by-someone-else").write_text("stay")
        (linked / "opt/mommaur").symlink_to(target, target_is_directory=True)
        failed = run(linked, success=False)
        assert "symbolic-link destination" in failed.stderr
        assert (target / "owned-by-someone-else").read_text() == "stay"

        badsum = base / "bad-checksum"
        failed = run(badsum, success=False, extra={"FIXTURE_MODE": "bad-checksum"})
        assert "SHA-256 mismatch" in failed.stderr
        assert not (badsum / "opt/mommaur").exists()

        # The manifest parser must not silently choose one of several hashes.
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        asset_name = "mommaur-linux-x86_64.tar.gz"
        valid_line = f"{digest}  {asset_name}\n"
        manifest_cases = {
            "duplicate-checksum": valid_line + valid_line,
            "ambiguous-checksum": valid_line + f"{'0' * 64}  {asset_name}\n",
            "missing-checksum": f"{digest}  another-artifact.tar.gz\n",
            "malformed-checksum": f"{digest}  {asset_name} unexpected\n",
        }
        for name, contents in manifest_cases.items():
            manifest = base / f"{name}.sha256"
            manifest.write_text(contents)
            prefix = base / name
            failed = run(prefix, success=False, extra={"FIXTURE_SUM": str(manifest)})
            assert "SHA-256 manifest" in failed.stderr, (name, failed.stderr)
            assert not (prefix / "opt/mommaur").exists(), name

        # Both sha256sum text and binary markers are unambiguous when the
        # artifact name matches exactly; unrelated valid entries are harmless.
        binary_manifest = base / "binary-checksum.sha256"
        binary_manifest.write_text(f"{'0' * 64}  another-artifact.tar.gz\n{digest} *{asset_name}\n")
        binary_prefix = base / "binary-checksum"
        result = run(binary_prefix, extra={"FIXTURE_SUM": str(binary_manifest)})
        assert result.returncode == 0 and (binary_prefix / "bin/mommaur").is_symlink()

        # Exercise the Lua updater's real apply path with the same fake
        # transport: download, unique checksum, extraction, and atomic swap.
        update_root = base / "updater-root"
        lua_code = (
            "package.path='./src/?.lua;'..package.path\n"
            "local ok,err=require('updater').apply(os.getenv('UPDATE_ROOT'),"
            "'https://github.com/test-owner/test-repo/releases/download/v1.1.1/mommaur-linux-x86_64.tar.gz',"
            "'https://github.com/test-owner/test-repo/releases/download/v1.1.1/mommaur-linux-x86_64.tar.gz.sha256',"
            "'mommaur-linux-x86_64.tar.gz')\n"
            "assert(ok,err)\n"
        )
        child = env.copy()
        child["UPDATE_ROOT"] = str(update_root)
        lua_bin = os.environ.get("LUA") or shutil.which("lua") or "lua"
        real_lua = shutil.which(lua_bin) or lua_bin
        default_env = env.copy()
        default_env.pop("MOMMAUR_REPO", None)
        default_config = subprocess.run([lua_bin, "-e", "package.path='./src/?.lua;'..package.path; assert(require('config').repo == 'sakezinhaa/mommaur')"], cwd=ROOT, env=default_env,
                                        capture_output=True, text=True, timeout=20)
        assert default_config.returncode == 0, default_config.stderr
        applied = subprocess.run([lua_bin, "-e", lua_code], cwd=ROOT, env=child,
                                 capture_output=True, text=True, timeout=20)
        assert applied.returncode == 0, (applied.stdout, applied.stderr)
        assert (update_root / "main.lua").is_file()
        assert (update_root / "bin/mommaur").is_file()

        failed_download = base / "failed-download"
        failed = run(failed_download, success=False, extra={"FIXTURE_MODE": "failed-download"})
        assert "Release download failed" in failed.stderr
        assert not (failed_download / "opt/mommaur").exists()

        missing = base / "missing-release"
        missing_json = base / "missing.json"
        missing_json.write_text(json.dumps({"tag_name": "", "assets": []}))
        failed = run(missing, success=False, extra={"FIXTURE_JSON": str(missing_json)})
        assert "no valid stable semantic-version release" in failed.stderr

        unavailable = base / "unavailable"
        unavailable_curl = fakebin / "curl"
        original_curl = unavailable_curl.read_text()
        unavailable_curl.write_text(original_curl.replace('case "$url" in', 'if [ "${FIXTURE_MODE:-}" = github-down ]; then exit 22; fi\ncase "$url" in'))
        failed = run(unavailable, success=False, extra={"FIXTURE_MODE": "github-down"})
        assert "GitHub Releases API unavailable" in failed.stderr
        unavailable_curl.write_text(original_curl)

        unsupported = base / "unsupported-arch"
        fake_uname = fakebin / "uname"
        fake_uname.write_text("#!/bin/sh\nif [ \"${1:-}\" = -m ]; then printf '%s\\n' riscv64; else exec /usr/bin/uname \"$@\"; fi\n")
        fake_uname.chmod(0o755)
        failed = run(unsupported, success=False)
        assert "Unsupported architecture" in failed.stderr
        fake_uname.unlink()

        cancelled = base / "cancelled"
        marker = base / "download-started"
        child_env = env.copy()
        child_env.update(MOMMAUR_PREFIX=str(cancelled), FIXTURE_MODE="interrupted", FIXTURE_MARKER=str(marker))
        proc = subprocess.Popen(["sh", str(ROOT / "install.sh")], env=child_env,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        for _ in range(100):
            if marker.exists():
                break
            if proc.poll() is not None:
                break
            import time
            time.sleep(0.02)
        assert marker.exists(), "interrupt test did not reach download"
        proc.send_signal(signal.SIGINT)
        stdout, stderr = proc.communicate(timeout=5)
        assert proc.returncode == 130, (proc.returncode, stdout, stderr)
        assert not (cancelled / "opt/mommaur").exists()

        rollback_prefix = base / "rollback"
        run(rollback_prefix)
        old_main = (rollback_prefix / "opt/mommaur/main.lua").read_bytes()
        old_launcher = os.readlink(rollback_prefix / "bin/mommaur")
        fake_lua = fakebin / "lua"
        fake_lua.write_text("#!/bin/sh\ncase \"$*\" in *--version*) exit 77;; esac\nexec " + shlex.quote(real_lua) + " \"$@\"\n")
        fake_lua.chmod(0o755)
        failed = run(rollback_prefix, success=False)
        assert "rollback is in progress" in failed.stderr
        assert (rollback_prefix / "opt/mommaur/main.lua").read_bytes() == old_main
        assert os.readlink(rollback_prefix / "bin/mommaur") == old_launcher
        fake_lua.unlink()

        def run_tty(prefix, style="ULTRA", no_color=False):
            master, slave = pty.openpty()
            fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 90, 0, 0))
            child = env.copy()
            child.update(MOMMAUR_PREFIX=str(prefix), MOMMAUR_BOOTSTRAP_STYLE=style,
                         FIXTURE_MODE="slow", TERM="xterm-256color", COLORTERM="truecolor")
            if no_color:
                child["NO_COLOR"] = "1"
            else:
                child.pop("NO_COLOR", None)
            proc = subprocess.Popen(["sh", str(ROOT / "install.sh")], env=child,
                                    stdin=slave, stdout=slave, stderr=slave, close_fds=True)
            os.close(slave)
            data = bytearray()
            deadline = time.monotonic() + 15
            try:
                while proc.poll() is None and time.monotonic() < deadline:
                    ready, _, _ = select.select([master], [], [], 0.05)
                    if ready:
                        try:
                            data.extend(os.read(master, 65536))
                        except OSError:
                            break
                assert proc.poll() is not None, f"TTY bootstrap did not finish; tail={bytes(data[-3000:])!r}"
                assert proc.returncode == 0, bytes(data[-2048:])
                while True:
                    ready, _, _ = select.select([master], [], [], 0.03)
                    if not ready:
                        break
                    try:
                        data.extend(os.read(master, 65536))
                    except OSError:
                        break
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait()
                os.close(master)
            return bytes(data)

        ultra = run_tty(base / "tty-ultra")
        assert b"\x1b[38;2;" in ultra and b"MOMMAUR" in ultra
        # The bootstrap uses the same restrained Lavender Dream palette as the TUI.
        assert b"\x1b[38;2;185;154;217m" in ultra  # Soft Lilac
        assert b"\x1b[38;2;231;183;216m" in ultra  # Pastel Pink
        assert b"\x1b[48;2;23;18;31m" in ultra     # Midnight Violet background
        assert b"\x1b[H\x1b[2J" in ultra, "ULTRA must include the animated intro"
        assert "MOMMAUR · MOMMY AUR BOOTSTRAP".encode() in ultra
        assert b"lavender atmosphere" in ultra
        assert b"Meu bem~ Mommy is getting everything ready for you" in ultra
        assert b"Checking GitHub" in ultra
        for old in (b"fufu", b"danadinho", b"lindinho", b"calminha", b"sweetheart", b"aww"):
            assert old not in ultra.lower(), "old nickname remained in bootstrap: " + repr(old)
        plain_ultra = re.sub(rb"\x1b\[[0-9;?]*[ -/]*[@-~]", b"", ultra).decode("utf-8", "replace")
        first_frames = [line for line in plain_ultra.replace("\r", "\n").splitlines() if line.strip()]
        assert len(first_frames) >= 5 and len({len(line) for line in first_frames[:5]}) == 1, "logo borders must stay aligned"
        assert "━".encode() in ultra or "─".encode() in ultra, "ULTRA download must include an animated progress bar"
        assert "✦".encode() in ultra and b"INSTALLED" in ultra, "ULTRA must include particles and the final celebration"
        assert re.search(rb"\d{3}\.\d{3}%", ultra), "download indicator must use measured three-decimal progress"
        accessible = run_tty(base / "tty-accessible", style="ACCESSIBLE", no_color=True)
        assert b"Download bytes:" in accessible and b"\x1b[38;2;" not in accessible
        assert b"\x1b" not in accessible, "accessible bootstrap must be static text without ANSI animation or color"
        accessible_color = run_tty(base / "tty-accessible-color", style="ACCESSIBLE")
        assert b"Download bytes:" in accessible_color and b"\x1b" not in accessible_color, "ACCESSIBLE must disable color even on a truecolor TTY"
        no_color_ultra = run_tty(base / "tty-no-color-ultra", style="ULTRA", no_color=True)
        assert b"Download bytes:" in no_color_ultra and b"\x1b" not in no_color_ultra, "NO_COLOR must disable ANSI animation even in ULTRA"

        print("Bootstrap and updater apply tests passed: mocked release, animated ULTRA intro/bar/particles/celebration, measured bytes, truecolor/NO_COLOR/accessible modes, ownership, errors, Ctrl+C, rollback, atomic update; no system files touched")


if __name__ == "__main__":
    main()
