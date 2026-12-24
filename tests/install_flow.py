#!/usr/bin/env python3
"""Exercise AUR install commands with isolated makepkg/sudo/pacman fixtures."""
import io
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
        trace = []
        def mark(label):
            trace.append((label, [(p.name, p.is_dir()) for p in tmpdir.iterdir()]))
        log = root / "commands.log"
        first = build / "demo package's-1.pkg.tar.zst"
        second = build / "demo second-1.pkg.tar.zst"
        missing = build / "missing-debug.pkg.tar.zst"

        write_executable(bindir / "makepkg", r"""
            #!/bin/sh
            case " $* " in
              *' --printsrcinfo '*)
                printf 'pkgbase = demo\ndepends = foo>=1.0\nmakedepends = bar\ncheckdepends = baz\noptdepends = ignored\n'
                ;;
              *' --packagelist '*)
                printf '%s\n' "$FAKE_DIR/demo package's-1.pkg.tar.zst" "$FAKE_DIR/demo second-1.pkg.tar.zst" "$FAKE_DIR/missing-debug.pkg.tar.zst"
                if [ "${FAKE_MODE:-}" = empty ]; then : > "$FAKE_DIR/empty-mode"; fi
                ;;
              *' --nodeps '*)
                if [ "${FAKE_MODE:-}" != empty ]; then
                  : > "$FAKE_DIR/demo package's-1.pkg.tar.zst"
                  : > "$FAKE_DIR/demo second-1.pkg.tar.zst"
                fi
                ;;
              *)
                echo "unexpected makepkg args: $*" >&2; exit 90
                ;;
            esac
        """)
        write_executable(bindir / "sudo", r"""
            #!/bin/sh
            if [ "$1" = '-S' ]; then
              IFS= read -r password || exit 91
              [ "$password" = "$FAKE_EXPECTED_PASSWORD" ] || { echo 'authentication failed' >&2; exit 1; }
              shift; [ "$1" = '--' ] && shift
              exec "$@"
            fi
            printf 'sudo %s\n' "$*" >> "$FAKE_LOG"
            [ "$1" = '-v' ] && exit "${FAKE_SUDO_AUTH_RC:-0}"
            [ "$1" = '-n' ] && shift
            exec "$@"
        """)
        write_executable(bindir / "pacman", r"""
            #!/bin/sh
            printf 'pacman' >> "$FAKE_LOG"
            for arg in "$@"; do printf ' <%s>' "$arg" >> "$FAKE_LOG"; done
            printf '\n' >> "$FAKE_LOG"
            case " $* " in
              *' -U '*) printf '(1/1) installing demo...\n'; sleep 0.2;;
              *' -S '*) printf '(1/1) installing dependency...\n';;
              *' -Rns '*) printf '(1/1) removing package...\n';;
            esac
            exit "${FAKE_PACMAN_RC:-0}"
        """)

        env = os.environ.copy()
        env.update(
            PATH=str(bindir) + os.pathsep + env.get("PATH", ""),
            XDG_DATA_HOME=str(data), HOME=str(root), TMPDIR=str(tmpdir),
            FAKE_DIR=str(build), FAKE_LOG=str(log),
        )
        initial_build_code = (
            "package.path='./src/?.lua;'..package.path; "
            "print(assert(require('installer').command('build','demo',nil,true)))"
        )
        initial_build_command = subprocess.run([LUA, "-e", initial_build_code], cwd=ROOT, env=env,
                                               check=True, capture_output=True, text=True).stdout.strip()
        mark("generate-build")
        package_code = (
            "package.path='./src/?.lua;'..package.path; "
            "print(assert(require('installer').command('install-package','demo',nil,true)))"
        )
        package_command = subprocess.run([LUA, "-e", package_code], cwd=ROOT, env=env,
                                         check=True, capture_output=True, text=True).stdout.strip()
        mark("generate-package")
        package_command = "mommaur_sudo() { \"$@\"; }; " + package_command
        assert package_command.count("mommaur_sudo /usr/bin/stdbuf -oL -eL pacman -U") == 1
        assert "makepkg --packagelist" in initial_build_command
        assert "makepkg --packagelist" not in package_command
        assert ".mommaur-packages" in package_command
        assert "Refusing an unsafe or foreign package file" in package_command
        stale = build / "stale.pkg.tar.zst"
        stale.write_text("old package", encoding="utf-8")
        rejected = subprocess.run(["sh", "-c", initial_build_command], env=env,
                                  capture_output=True, text=True)
        mark("rejected-build")
        assert rejected.returncode != 0, "pre-existing package artifacts must be refused"
        stale.unlink()
        built = subprocess.run(["sh", "-c", initial_build_command], env=env,
                               capture_output=True, text=True)
        mark("built")
        assert built.returncode == 0, (built.returncode, built.stdout, built.stderr)
        result = subprocess.run(["sh", "-c", package_command], env=env, capture_output=True, text=True)
        mark("packaged")
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        commands = log.read_text(encoding="utf-8")
        assert "sudo" not in commands
        assert str(first) in commands and str(second) in commands
        assert str(missing) not in commands
        leftovers = list(tmpdir.iterdir())
        details = [(p.name, p.is_dir(), p.stat().st_size) for p in leftovers]
        assert not leftovers, f"temporary makepkg config was not cleaned: {details}; trace={trace}; tmpdir={tmpdir}; build stdout={built.stdout!r}, build stderr={built.stderr!r}, package stdout={result.stdout!r}, package stderr={result.stderr!r}, PATH={env['PATH']!r}"

        # The install receipt must not authorize out-of-tree or linked files.
        receipt = build / ".mommaur-packages"
        valid_receipt = receipt.read_text(encoding="utf-8")
        outside = root / "outside.pkg.tar.zst"
        outside.write_text("foreign", encoding="utf-8")
        log.unlink()
        receipt.write_text(str(outside) + "\n", encoding="utf-8")
        rejected = subprocess.run(["sh", "-c", package_command], env=env, capture_output=True, text=True)
        assert rejected.returncode != 0 and "unsafe or foreign" in rejected.stderr
        assert not log.exists() or "pacman" not in log.read_text(encoding="utf-8")
        linked = build / "linked.pkg.tar.zst"
        linked.symlink_to(first)
        receipt.write_text(str(linked) + "\n", encoding="utf-8")
        rejected = subprocess.run(["sh", "-c", package_command], env=env, capture_output=True, text=True)
        assert rejected.returncode != 0 and "unsafe or foreign" in rejected.stderr
        linked.unlink()
        receipt.write_text(valid_receipt, encoding="utf-8")

        # A list containing only files which were not produced must fail closed.
        first.unlink(); second.unlink(); log.unlink(missing_ok=True)
        env["FAKE_MODE"] = "empty"
        built = subprocess.run(["sh", "-c", initial_build_command], env=env,
                               capture_output=True, text=True)
        assert built.returncode == 0, (built.returncode, built.stdout, built.stderr)
        result = subprocess.run(["sh", "-c", package_command], env=env, capture_output=True, text=True)
        assert result.returncode != 0, "empty package output must not invoke pacman"
        assert "without producing an installable package file" in result.stderr
        assert not log.exists() or "pacman" not in log.read_text(encoding="utf-8")
        assert not list(tmpdir.iterdir()), "failure path left temporary files"

        env.pop("FAKE_MODE", None)

        # Dependency metadata is parsed without privileged execution.
        deps_code = (
            "package.path='./src/?.lua;'..package.path; "
            "local d=assert(require('installer').dependencies('demo')); "
            "assert(#d==3 and d[1]=='foo' and d[2]=='bar' and d[3]=='baz'); "
            "local specs=assert(require('installer').dependencies('demo',true)); "
            "assert(specs[1]=='foo>=1.0' and specs[2]=='bar' and specs[3]=='baz'); "
            "print(table.concat(d,','))"
        )
        deps = subprocess.run([LUA, "-e", deps_code], cwd=ROOT, env=env,
                              capture_output=True, text=True)
        assert deps.returncode == 0, (deps.returncode, deps.stdout, deps.stderr)
        assert deps.stdout.strip() == "foo,bar,baz"
        raw_deps_code = (
            "package.path='./src/?.lua;'..package.path; "
            "print(assert(require('installer').command('install-deps','demo',{'foo','bar','baz'},true)))"
        )
        raw_deps = subprocess.run([LUA, "-e", raw_deps_code], cwd=ROOT, env=env,
                                  check=True, capture_output=True, text=True).stdout.strip()
        assert "pacman -S" in raw_deps and "sudo" not in raw_deps
        assert subprocess.run(["sh", "-n", "-c", raw_deps]).returncode == 0
        injected_deps = subprocess.run([LUA, "-e",
            "package.path='./src/?.lua;'..package.path; local ok,err=require('installer').command('install-deps','demo',{'foo>=1.0;id'},true); assert(not ok and err)"],
            cwd=ROOT, env=env, capture_output=True, text=True)
        assert injected_deps.returncode == 0, injected_deps.stderr

        build_code = (
            "package.path='./src/?.lua;'..package.path; "
            "print(assert(require('installer').command('build','demo',nil,true)))"
        )
        build_command = subprocess.run([LUA, "-e", build_code], cwd=ROOT, env=env,
                                       check=True, capture_output=True, text=True).stdout.strip()
        built = subprocess.run(["sh", "-c", build_command], env=env,
                               capture_output=True, text=True)
        assert built.returncode == 0, (built.returncode, built.stdout, built.stderr)
        assert first.exists() and second.exists(), (built.stdout, built.stderr, list(build.iterdir()))
        assert not list(tmpdir.iterdir()), "build temporary config was not cleaned"

        # The final package command runs in a detached job, but sudo receives
        # the password through a private FIFO and sudo -S, never through argv,
        # environment, a password file, or job logs.
        env["FAKE_EXPECTED_PASSWORD"] = "secret"
        env["TEST_JOB_ROOT"] = str(root / "privileged-jobs")
        privileged_code = r"""package.path='./src/?.lua;'..package.path
local i=require('installer'); local Jobs=require('jobs'); local j=Jobs.new({root=os.getenv('TEST_JOB_ROOT')})
local function wait(id) for _=1,500 do local r=assert(j:poll(id)); if not r.running then return r end; os.execute('sleep 0.01') end; error('timeout') end
local function clean(id) for _=1,200 do if j:cleanup(id) then return end; os.execute('sleep 0.01') end; error('cleanup timeout') end
local cmd=assert(i.command('install-package','demo',nil,true))
local id=assert(j:start(cmd,{sudo_password='secret',sudo_selective=true,label='final install'})); local r=wait(id)
assert(r.code==0,r.stderr..r.stdout); assert(not r.stdout:find('secret',1,true) and not r.stderr:find('secret',1,true)); clean(id)
local bad=assert(j:start(cmd,{sudo_password='wrong',sudo_selective=true,label='bad auth'})); local br=wait(bad)
assert(br.code~=0); assert(not br.stdout:find('secret',1,true) and not br.stderr:find('secret',1,true)); clean(bad)
local cases={
 {action='remove',name='demo'},
 {action='remove-many',name='one,two'},
 {action='clean-cache',name=nil},
}
for _,case in ipairs(cases) do
 local cmd=assert(i.command(case.action,case.name,nil,true))
 local id=assert(j:start(cmd,{sudo_password='secret',label=case.action})); local r=wait(id)
 assert(r.code==0,r.stderr..r.stdout); clean(id)
end
print('PRIVILEGED_JOBS_OK')"""
        privileged = subprocess.run([LUA, "-e", privileged_code], cwd=ROOT, env=env,
                                    capture_output=True, text=True, timeout=45)
        assert privileged.returncode == 0, (privileged.returncode, privileged.stdout, privileged.stderr)
        assert "PRIVILEGED_JOBS_OK" in privileged.stdout
        commands = log.read_text(encoding="utf-8")
        assert commands.count("<-U>") == 1, commands
        assert "<-Rns>" in commands and "<-Sc>" in commands, commands
        assert "secret" not in privileged.stdout and "secret" not in privileged.stderr and "secret" not in commands
        assert not list((root / "privileged-jobs").glob("*.password"))
        env.pop("FAKE_EXPECTED_PASSWORD", None)
        env.pop("TEST_JOB_ROOT", None)

        history_env = env.copy()
        history_env["XDG_DATA_HOME"] = str(root / "history-data")
        history_code = (
            "package.path='./src/?.lua;'..package.path; "
            "assert(require('history').add('install','demo','success','first\\nsecond'))"
        )
        history_result = subprocess.run([LUA, "-e", history_code], cwd=ROOT, env=history_env,
                                        capture_output=True, text=True)
        assert history_result.returncode == 0, history_result.stderr
        history_line = (root / "history-data" / "mommaur" / "history.log").read_text(encoding="utf-8").rstrip("\n")
        assert len(history_line.split("\t")) == 5, history_line
        assert history_line.split("\t")[4] == "first second"

        # Full TUI state flow: hidden prompt -> dependencies -> build -> install.
        state_data = root / "state data"
        state_build = state_data / "mommaur" / "build" / "demo"
        state_build.mkdir(parents=True)
        (state_build / "PKGBUILD").write_text("pkgname=demo\n", encoding="utf-8")
        state_log = root / "state-commands.log"
        state_env = env.copy()
        state_env.update(XDG_DATA_HOME=str(state_data), FAKE_DIR=str(state_build),
                         FAKE_LOG=str(state_log), FAKE_EXPECTED_PASSWORD="secret",
                         TEST_JOB_ROOT=str(root / "state-jobs"))
        state_code = r"""package.path='./src/?.lua;'..package.path
local App=require('app').new(); local Jobs=require('jobs'); local app=App
app.jobs=Jobs.new({root=os.getenv('TEST_JOB_ROOT')}); app.tab=2; app.install_queue=nil; app.review=nil
app.confirm={action='install',name='demo'}; assert(app:action('y'))
assert(app.sudo_prompt and app.sudo_prompt.action=='install-deps')
app.sudo_prompt.password='secret'; assert(app:action('ENTER')); assert(app.activejob and app.activejob.action=='install-deps')
local deadline=os.time()+30; local saw_live=false
while os.time()<deadline do
 app:poll(); if app.activejob and app.activejob.progress_kind=='packages' then saw_live=true end; if not app.activejob and not app.sudo_prompt then break end; os.execute('sleep 0.02')
end
assert(saw_live,'pacman progress must update while the install job is still running')
assert(not app.activejob and not app.sudo_prompt,'install flow did not finish')
assert(app.completed_operation and app.completed_operation.known and app.completed_operation.current==app.completed_operation.total,'successful pacman operation must finish with real full progress')
assert(#require('history').list()>0,'missing install history'); print('STATE_FLOW_OK')"""
        state_result = subprocess.run([LUA, "-e", state_code], cwd=ROOT, env=state_env,
                                      capture_output=True, text=True, timeout=45)
        assert state_result.returncode == 0, (state_result.returncode, state_result.stdout, state_result.stderr)
        assert "STATE_FLOW_OK" in state_result.stdout
        state_commands = state_log.read_text(encoding="utf-8")
        state_history = (state_data / "mommaur" / "history.log").read_text(encoding="utf-8").rstrip("\n")
        assert "<foo>=1.0> <bar> <baz>" in state_commands and "<-U>" in state_commands, (state_commands, state_history, state_result.stdout, state_result.stderr)
        assert "secret" not in state_result.stdout and "secret" not in state_result.stderr and "secret" not in state_commands
        assert not list((root / "state-jobs").glob("*.password"))
        assert len(state_history.split("\t")) == 5 and "\tsuccess\t" in state_history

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
        assert "tar -tvzf" in prepare_command and "104857600" in prepare_command

        unsafe_archive = root / "unsafe-source.tar.gz"
        with tarfile.open(unsafe_archive, "w:gz") as tar:
            payload = b"bad"
            info = tarfile.TarInfo("demo/../escape")
            info.size = len(payload)
            tar.addfile(info, io.BytesIO(payload))
        prepare_env["FAKE_ARCHIVE"] = str(unsafe_archive)
        rejected = run_prepare()
        assert rejected.returncode != 0, "unsafe archive paths must fail closed"
        assert not (root / "escape").exists() and not (prepare_data / "escape").exists()
        prepare_env["FAKE_ARCHIVE"] = str(archive)
        (root / "git-called").unlink(missing_ok=True)

        victim = root / "progress-victim"
        victim.write_text("do not overwrite", encoding="utf-8")
        total.unlink()
        total.symlink_to(victim)
        result = run_prepare()
        assert result.returncode == 0, (result.returncode, result.stdout, result.stderr)
        assert victim.read_text(encoding="utf-8") == "do not overwrite"
        assert not total.is_symlink() and total.read_text(encoding="utf-8").strip() == str(archive.stat().st_size)

    print("AUR install command integration tests passed: dependencies, build, privileged sudo jobs, auth guard, prepare, noclobber, stale progress, symlink safety")


if __name__ == "__main__":
    main()
