#!/usr/bin/env python3
"""Exercise AUR install commands with isolated makepkg/sudo/pacman fixtures."""
import os
from pathlib import Path
import subprocess
import tempfile
import textwrap
import tarfile

ROOT = Path(__file__).resolve().parent.parent
LUA = os.environ.get("LUA", "lua")


def write_executable(path: Path, content: str) -> None:
    path.write_text(textwrap.dedent(content).lstrip("\n"), encoding="utf-8")
    path.chmod(0o755)


def main() -> None:
    with tempfile.TemporaryDirectory(prefix="mommaur-install-test-") as temporary:
        root = Path(temporary)
        data = root / "data with 'quote'"
        build = data / "mommaur" / "build" / "demo"
        build.mkdir(parents=True)
        (build / "PKGBUILD").write_text("pkgname=demo\n", encoding="utf-8")
        bindir = root / "bin"
        bindir.mkdir()
        tmpdir = root / "tmp with space"
        tmpdir.mkdir()
        log = root / "commands.log"
        first = build / "demo package's-1.pkg.tar.zst"
        second = build / "demo second-1.pkg.tar.zst"
        missing = build / "missing-debug.pkg.tar.zst"

        write_executable(bindir / "makepkg", r"""
            #!/bin/sh
            config=; prev=
            for arg in "$@"; do [ "$prev" = '--config' ] && config=$arg; prev=$arg; done
            case " $* " in
              *' --packagelist '*)
                printf '%s\n' "$FAKE_DIR/demo package's-1.pkg.tar.zst" "$FAKE_DIR/demo second-1.pkg.tar.zst" "$FAKE_DIR/missing-debug.pkg.tar.zst"
                if [ "${FAKE_MODE:-}" = empty ]; then : > "$FAKE_DIR/empty-mode"; fi
                ;;
              *)
                grep -F 'PACMAN_AUTH=(sudo -n)' "$config" >/dev/null || exit 90
                if [ "${FAKE_MODE:-}" != empty ]; then
                  : > "$FAKE_DIR/demo package's-1.pkg.tar.zst"
                  : > "$FAKE_DIR/demo second-1.pkg.tar.zst"
                fi
                ;;
            esac
        """)
        write_executable(bindir / "sudo", r"""
            #!/bin/sh
            printf 'sudo %s\n' "$*" >> "$FAKE_LOG"
            [ "$1" = '-v' ] && exit 0
            [ "$1" = '-n' ] && shift
            exec "$@"
        """)
        write_executable(bindir / "pacman", r"""
            #!/bin/sh
            printf 'pacman' >> "$FAKE_LOG"
            for arg in "$@"; do printf ' <%s>' "$arg" >> "$FAKE_LOG"; done
            printf '\n' >> "$FAKE_LOG"
            exit "${FAKE_PACMAN_RC:-0}"
        """)

        env = os.environ.copy()
        env.update(
            PATH=str(bindir) + os.pathsep + env.get("PATH", ""),
            XDG_DATA_HOME=str(data), HOME=str(root), TMPDIR=str(tmpdir),
            FAKE_DIR=str(build), FAKE_LOG=str(log),
        )
        lua_code = "package.path='./src/?.lua;'..package.path; print(assert(require('installer').command('install','demo')))"
        command = subprocess.run([LUA, "-e", lua_code], cwd=ROOT, env=env,
                                 check=True, capture_output=True, text=True).stdout.strip()
        result = subprocess.run(["sh", "-c", command], env=env, capture_output=True, text=True)
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        commands = log.read_text(encoding="utf-8")
        assert "PACMAN_AUTH" not in commands  # the fixture validates the config internally
        assert str(first) in commands and str(second) in commands
        assert str(missing) not in commands
        assert "sudo -k" not in commands
        assert not list(tmpdir.iterdir()), "temporary makepkg config was not cleaned"

        # A list containing only files which were not produced must fail closed.
        first.unlink(); second.unlink(); log.unlink()
        env["FAKE_MODE"] = "empty"
        result = subprocess.run(["sh", "-c", command], env=env, capture_output=True, text=True)
        assert result.returncode != 0, "empty package output must not invoke pacman"
        assert "without producing an installable package file" in result.stderr
        assert not log.exists() or "pacman" not in log.read_text(encoding="utf-8")
        assert not list(tmpdir.iterdir()), "failure path left temporary files"

        # Prepare runs inside a noclobber job worker.  A stale progress file
        # must be replaceable, while a pre-existing symlink must never be
        # followed or allowed to overwrite its target.
        prepare_data = root / "prepare data"
        prepare_build = prepare_data / "mommaur" / "build"
        prepare_build.mkdir(parents=True)
        archive_stage = root / "archive-stage" / "demo"
        archive_stage.mkdir(parents=True)
        (archive_stage / "PKGBUILD").write_text("pkgname=demo\npkgver=1.0\n", encoding="utf-8")
        archive = root / "demo-source.tar.gz"
        with tarfile.open(archive, "w:gz") as tar:
            tar.add(archive_stage, arcname="demo", recursive=True)
        write_executable(bindir / "curl", r"""
            #!/bin/sh
            head=0; out=; prev=
            for arg in "$@"; do
              [ "$arg" = '-fsSLI' ] && head=1
              [ "$prev" = '-o' ] && out=$arg
              prev=$arg
            done
            if [ "$head" -eq 1 ]; then
              printf 'HTTP/2 200\r\nContent-Length: %s\r\n\r\n' "$(wc -c < "$FAKE_ARCHIVE" | awk '{print $1}')"
              exit 0
            fi
            [ -n "$out" ] || exit 22
            cp "$FAKE_ARCHIVE" "$out"
        """)
        write_executable(bindir / "git", r"""
            #!/bin/sh
            printf 'unexpected git fallback\n' > "$FAKE_GIT_LOG"
            exit 1
        """)
        prepare_env = env.copy()
        prepare_env.update(XDG_DATA_HOME=str(prepare_data), FAKE_ARCHIVE=str(archive),
                           FAKE_GIT_LOG=str(root / "git-called"))
        prepare_code = "package.path='./src/?.lua;'..package.path; print(assert(require('installer').command('prepare','demo')))"
        prepare_command = subprocess.run([LUA, "-e", prepare_code], cwd=ROOT, env=prepare_env,
                                         check=True, capture_output=True, text=True).stdout.strip()

        def run_prepare():
            return subprocess.run(["sh", "-c", "set -C; " + prepare_command], env=prepare_env,
                                  capture_output=True, text=True)

        total = prepare_build / "demo.total"
        total.write_text("stale\n", encoding="utf-8")
        result = run_prepare()
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        actual_total = total.read_text(encoding="utf-8").strip()
        assert actual_total == str(archive.stat().st_size), (actual_total, archive.stat().st_size, result.stdout, result.stderr)
        assert "pkgname=demo" in result.stdout
        assert not (root / "git-called").exists(), "valid archive must not use the git fallback"

        victim = root / "progress-victim"
        victim.write_text("do not overwrite", encoding="utf-8")
        total.unlink()
        total.symlink_to(victim)
        result = run_prepare()
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        assert victim.read_text(encoding="utf-8") == "do not overwrite"
        assert not total.is_symlink() and total.read_text(encoding="utf-8").strip() == str(archive.stat().st_size)

    print("AUR install command integration tests passed: install, prepare, noclobber, stale progress, symlink safety")


if __name__ == "__main__":
    main()
