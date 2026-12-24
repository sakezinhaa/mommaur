#!/usr/bin/env python3
"""Exercise raw input and terminal restoration through a real POSIX pty."""
import fcntl
import os
import pty
import select
import struct
import subprocess
import termios
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LUA = os.environ.get("LUA", "lua")


def run_case(term, payload, expect_protocol):
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
    env = os.environ.copy()
    env.update(TERM=term, COLORTERM="truecolor")
    proc = subprocess.Popen([LUA, "main.lua"], cwd=ROOT, stdin=slave,
                            stdout=slave, stderr=slave, env=env, close_fds=True)
    os.close(slave)
    data = bytearray()
    deadline = time.monotonic() + 5
    try:
        while time.monotonic() < deadline and b"MOMMAUR" not in data:
            ready, _, _ = select.select([master], [], [], 0.1)
            if ready:
                try:
                    data.extend(os.read(master, 65536))
                except OSError:
                    break
        assert b"MOMMAUR" in data, "TUI did not render on a pty"
        os.write(master, payload)
        deadline = time.monotonic() + 8
        while proc.poll() is None and time.monotonic() < deadline:
            ready, _, _ = select.select([master], [], [], 0.1)
            if ready:
                try:
                    data.extend(os.read(master, 65536))
                except OSError:
                    break
        assert proc.poll() is not None, "TUI did not respond to the quit key"
        proc.wait()
        while True:
            ready, _, _ = select.select([master], [], [], 0.05)
            if not ready:
                break
            try:
                data.extend(os.read(master, 65536))
            except OSError:
                break
        assert proc.returncode == 0, f"TUI exit code {proc.returncode}"
        assert b"\x1b[?1049l" in data, "alternate screen was not restored"
        if expect_protocol:
            assert b"\x1b[>1u" in data and b"\x1b[<u" in data
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        os.close(master)


def measure_rate(target):
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
    env = os.environ.copy()
    env.update(TERM="xterm-256color", COLORTERM="truecolor", MOMMAUR_FPS=str(target),
               MOMMAUR_PARTICLES="0", MOMMAUR_AUR_PACKAGES="https://127.0.0.1:9/packages.gz")
    proc = subprocess.Popen([LUA, "main.lua"], cwd=ROOT, stdin=slave,
                            stdout=slave, stderr=slave, env=env, close_fds=True)
    os.close(slave)
    data = bytearray()
    try:
        # Let startup, the local failed fixture request, and the first job
        # handshake finish before measuring steady-state frame pacing.
        warmup_deadline = time.monotonic() + 0.25
        while time.monotonic() < warmup_deadline:
            ready, _, _ = select.select([master], [], [], 0.02)
            if ready:
                try:
                    os.read(master, 262144)
                except OSError:
                    break
        data.clear()
        started = time.monotonic()
        deadline = started + 0.8
        while time.monotonic() < deadline:
            ready, _, _ = select.select([master], [], [], 0.02)
            if ready:
                try:
                    data.extend(os.read(master, 262144))
                except OSError:
                    break
        elapsed = time.monotonic() - started
        frames = data.count(b"\x1b[H\x1b[2J")
        os.write(master, b"\x11")
        # Keep draining the pty while the process exits. A real terminal emulator
        # does this continuously; stopping reads can fill the kernel buffer and
        # artificially block the application's final frames and terminal restore.
        quit_deadline = time.monotonic() + 5
        while proc.poll() is None and time.monotonic() < quit_deadline:
            ready, _, _ = select.select([master], [], [], 0.05)
            if ready:
                try:
                    data.extend(os.read(master, 262144))
                except OSError:
                    break
        proc.wait(timeout=3)
        measured = frames / elapsed
        print(f"TTY redraw target={target} fps, measured={measured:.1f} fps ({frames} frames/{elapsed:.2f}s)")
        assert measured >= target * 0.55, f"frame pacing too slow for {target} FPS: {measured:.1f}"
        assert measured <= target * 1.35, f"frame pacing exceeded configured cap {target}: {measured:.1f}"
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        os.close(master)


run_case("xterm-256color", b"\x03\x11", False)
run_case("xterm-kitty", b"\x1b[113;5u", True)
for rate in (15, 30, 60):
    measure_rate(rate)
print("Pseudo-TTY input and terminal restoration tests passed")
