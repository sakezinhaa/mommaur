#!/usr/bin/env python3
"""Isolated tests for the Lua bundle uninstaller and launcher guard."""
import os
import pathlib
import shutil
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
LUA = os.environ.get("LUA") or shutil.which("lua") or "lua"


def make_install(base: pathlib.Path, regular_launcher=False):
    prefix = base / "prefix"
    root = prefix / "opt/mommaur"
    (root / "src").mkdir(parents=True)
    (root / "bin").mkdir()
    for name in ("updater.lua", "config.lua", "util.lua"):
        shutil.copy2(ROOT / "src" / name, root / "src" / name)
    launcher = root / "bin/mommaur"
    launcher.write_text("#!/bin/sh\nexit 0\n")
    launcher.chmod(0o755)
    (root / ".mommaur-managed").write_text(
        "MOMMAUR test\nD bin\nD src\nF bin/mommaur\n"
        "F src/config.lua\nF src/updater.lua\nF src/util.lua\n"
    )
    (prefix / "bin").mkdir()
    public = prefix / "bin/mommaur"
    if regular_launcher:
        public.write_text("do not remove")
    else:
        public.symlink_to(launcher)
    sentinel = base / "sentinel"
    sentinel.write_text("keep")
    return prefix, root, public, sentinel


def run_uninstall(prefix: pathlib.Path, fakebin: pathlib.Path):
    root = prefix / "opt/mommaur"
    env = os.environ.copy()
    env["PATH"] = str(fakebin) + os.pathsep + env["PATH"]
    lua_path = str(root / "src" / "?.lua").replace("\\", "\\\\").replace("'", "\\'")
    code = f"package.path='{lua_path};'..package.path\nlocal rc=require('updater').uninstall(); os.exit(rc or 1)\n"
    return subprocess.run([LUA, "-e", code], input="y\nn\n", text=True,
                          capture_output=True, env=env, timeout=20)


def main():
    with tempfile.TemporaryDirectory(prefix="mommaur-uninstall-test-") as raw:
        base = pathlib.Path(raw)
        fakebin = base / "fakebin"
        fakebin.mkdir()
        (fakebin / "pacman").write_text("#!/bin/sh\nexit 1\n")
        (fakebin / "pacman").chmod(0o755)

        prefix, root, public, sentinel = make_install(base / "managed")
        result = run_uninstall(prefix, fakebin)
        assert result.returncode == 0, (result.stdout, result.stderr)
        assert not root.exists() and not public.exists()
        assert sentinel.read_text() == "keep"

        prefix, root, public, sentinel = make_install(base / "foreign", regular_launcher=True)
        result = run_uninstall(prefix, fakebin)
        assert result.returncode != 0, (result.stdout, result.stderr)
        assert root.exists() and public.read_text() == "do not remove"
        assert sentinel.read_text() == "keep"

    print("Lua updater uninstall tests passed: manifest, launcher guard, rollback-safe refusal; no system files touched")


if __name__ == "__main__":
    main()
