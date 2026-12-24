# MOMMAUR

[![GitHub releases](https://img.shields.io/github/v/release/sakezinhaa/mommaur.svg)](https://github.com/sakezinhaa/mommaur/releases)
[![Lua 5.4](https://img.shields.io/badge/Lua-5.4-2255AA)](https://www.lua.org/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/sakezinhaa/mommaur/blob/main/LICENSE)
[![Bootstrap](https://img.shields.io/badge/bootstrap-GitHub%20Releases-8A2BE2?labelColor=171321)](https://raw.githubusercontent.com/sakezinhaa/mommaur/main/install.sh)

Animated AUR package management for Arch Linux, made with care by [@sakezinhaa](https://github.com/sakezinhaa).

MOMMAUR is a Lua 5.4 terminal interface for AUR discovery and package management. It uses the official AUR RPC v5 for search. AUR builds are cloned and compiled with `makepkg` as the invoking unprivileged user. The UI fetches and displays the PKGBUILD before requesting a separate build confirmation; privilege is refreshed with `sudo -v`, then pacman is called noninteractively inside the job.

## Requirements

Linux, Lua 5.4 (the target) or compatible Lua 5.5, curl, git, pacman/makepkg for package operations. JSON decoding is included in `src/json.lua`; there is no Lua JSON package dependency. The terminal should support ANSI escape codes. Source builds are architecture independent; release tarballs contain a Lua launcher and source, not native ELF binaries. Packaging additionally uses the Arch/GNU shell utilities (`find`, `stat`, `tar`, `zip`, and `sha256sum`). `make verify LUA=/path/to/lua5.4` runs the suite with a specific Lua 5.4 interpreter.

## Install

For a local install, use the source tree directly:

```sh
PREFIX="$HOME/.local" make install
mommaur --version
```

Ensure `~/.local/bin` is in PATH. Global install requires root:

```sh
sudo make install
```

The release bootstrap defaults to the official `sakezinhaa/mommaur` repository, so no manual repository configuration is needed. It verifies HTTPS, safe archive paths and types, and an exact SHA-256 entry for the selected artifact. Missing, duplicate, ambiguous, or malformed checksum entries are rejected. Installation also checks directory/marker/launcher ownership and symbolic links, writes a `.mommaur-managed` file allowlist, validates the installed launcher, and rolls back on failure. If an existing managed tree contains unrecognized files, installation refuses the replacement instead of deleting them. Legacy directories without a usable allowlist are not recursively removed; inspect them manually. Configuration and history in the XDG data directory are not touched. Forks and tests can override the repository with `MOMMAUR_REPO=owner/repository`. The package workflow emits an x86_64-labeled Lua source/launcher bundle and a source ZIP; aarch64 is rejected until it has its own validated artifact.

The Arch PKGBUILD uses `sakezinhaa/mommaur` by default and requires `MOMMAUR_SOURCE_SHA256` for the tagged source archive. It rejects missing or malformed hashes rather than using `SKIP`; `MOMMAUR_REPO` remains an optional fork/test override.

```sh
cd packaging
MOMMAUR_SOURCE_SHA256=64_HEX_DIGEST makepkg
```

Install from the official repository:

```sh
curl -fsSL https://raw.githubusercontent.com/sakezinhaa/mommaur/main/install.sh | sh
```

The default `ULTRA` bootstrap is an animated Mommy experience on a color-capable TTY: a shifting gradient logo, glow, particles, step transitions, an animated download ring/bar, and a final celebration. `MOMMAUR_BOOTSTRAP_STYLE=BALANCED` reduces the animation workload; `ACCESSIBLE`, `MOMMAUR_ACCESSIBLE=1`, or `MOMMAUR_REDUCE_MOTION=1` selects static text. `NO_COLOR`, terminals without color support, and redirected output use plain text without ANSI animation. Download percentages are shown only when the server provides a real total.

## Accessibility

MOMMAUR keeps all operations keyboard-driven, uses text labels in addition to color, and marks selection with a glyph. `MOMMAUR_ACCESSIBLE=1` enables high contrast and reduced motion together. `MOMMAUR_CONTRAST=high` enables high contrast; `MOMMAUR_REDUCE_MOTION=1` disables animation movement. `MOMMAUR_HIGH_CONTRAST=1` remains supported for compatibility. For terminal font scaling, use the terminal emulator's zoom/font-size control before launching MOMMAUR: ANSI TUI applications have no portable terminal protocol to change the user's font size. The layout reflows to the terminal's actual row/column size.

Screen readers receive ordinary package names, operation labels, confirmations, and status text through the terminal's text stream. MOMMAUR does not currently expose native semantic widgets or a screen-reader speech API; reading behavior and announcements depend on the terminal and screen reader. Animated mode rewrites the TUI, so `MOMMAUR_ACCESSIBLE=1` is recommended with screen readers. Physical TTY and specific assistive-technology combinations still need direct validation.

## Manual use

```sh
lua main.lua
```

Or install the launcher and source tree with `make install`; run `make verify` for syntax and tests. Runtime configuration: `MOMMAUR_LANG=en`, `MOMMAUR_PROFILE=ULTRA|BALANCED|PERFORMANCE`, `MOMMAUR_FPS=60`, `MOMMAUR_PARTICLES=30`, `MOMMAUR_ACCESSIBLE=1`, `MOMMAUR_REDUCE_MOTION=1`, `MOMMAUR_CONTRAST=normal|high`, `MOMMAUR_HIGH_CONTRAST=1`, `MOMMAUR_KEY_UP`, `MOMMAUR_KEY_DOWN`, `MOMMAUR_KEY_PREVIOUS_TAB`, and `MOMMAUR_KEY_NEXT_TAB`.

## Controls

W/S navigate; A/D switch tabs; Tab twice enters search; Esc leaves search; 0 Home; 1 Anime; 2 Streaming; Space toggles multi-selection; Enter requests installation after source preview; Backspace requests removal; Ctrl-Q exits. Kitty keyboard protocol terminals also support Ctrl+Shift+Space (select), Ctrl+Shift+Enter (install), Ctrl+Shift+Tab (remove), and Ctrl+Shift+Alt+Enter (install). Other terminals use Space/Enter/Backspace fallbacks. The input layer disables XON/XOFF so Ctrl-Q reaches MOMMAUR.

Tabs: Home, AUR, Anime, Streaming, Installed, History, Cache. In Cache, press C and confirm to run pacman cache cleanup. AUR package builds run in a background job so the TUI keeps polling input and rendering. The initial package source download displays measured archive bytes divided by the server's `Content-Length` when the snapshot endpoint supplies both a body and a total; otherwise MOMMAUR falls back to a shallow Git clone and keeps the circle indeterminate. In this workspace the AUR endpoint returned an empty HTTP 200 body with no total, and the real shallow clone fallback succeeded. Later source downloads managed internally by makepkg have no byte-total progress integrated yet. Privileged commands need valid sudo credentials; the job has no interactive terminal.

## Update and uninstall

The updater uses `sakezinhaa/mommaur` by default; set `MOMMAUR_REPO=owner/repository` only for forks or tests. `mommaur --check-updates` queries GitHub Releases. `mommaur --update` downloads the matching release, validates its unique SHA-256 entry and archive contents, compares the old and new trees so unknown files block the swap, and restores the previous tree if replacement fails. For a system bundle install, run `sudo mommaur --update`. Package-manager installs should be updated through pacman. `mommaur --uninstall` and `make uninstall` require the managed-file allowlist before removing program files; unrecognized files and legacy unmanifested trees are preserved and cause a refusal. User data removal remains a separate confirmation. `make uninstall` removes the local installation under `PREFIX` and preserves XDG user data.

## Build and release

`make verify` runs the test suite. `make package` (with `zip` installed) writes `dist/mommaur-linux-x86_64.tar.gz` and `dist/mommaur-source.zip`, each with a `.sha256` file. The source ZIP uses an explicit allowlist and excludes `dist`, caches, `.pyc`, symbolic links, and nested ZIPs. CI is configured for Lua 5.4 and publishes those four artifacts from a semantic tag, e.g. `git tag v1.0.0 && git push origin v1.0.0`. The workflows use the official `sakezinhaa/mommaur` repository and publish releases from semantic tags. The `v1.0.0` build and release workflows completed successfully.

## Validation and limitations

The input reader is nonblocking and the render loop paces itself at the selected FPS. Pseudo-TTY tests measured redraw rates and enforced the suite's pacing bounds; results vary with terminal and output throughput. These are measured outputs, not a claim that every terminal sustains 60 FPS.

**Passed in this workspace:** `make verify` with Lua 5.4.8 and Lua 5.5.1; Lua unit and integration tests; background jobs and cancellation; local install/uninstall; ownership, symlink, manifest, unknown-file, checksum, and rollback tests; mocked GitHub/curl bootstrap and updater apply with animated ULTRA intro/progress/celebration, measured byte progress, atomic swap, and TTY/`NO_COLOR`/accessible modes; isolated Lua updater uninstall tests; and pseudo-TTY input/restoration tests. The public `v1.0.0` release assets passed SHA-256 verification, and the raw bootstrap returned HTTP 200 and completed a real x86_64 installation, `mommaur --version`, and isolated uninstall with data preservation.

**Not validated:** physical TTY hardware and multiple terminal emulators; real `makepkg`/pacman installation or removal; a public GitHub update end to end; native screen-reader semantic widgets and terminal font scaling. Actionlint and ShellCheck were unavailable locally; the actionlint installation attempt failed because GitHub requested authentication. PKGBUILDs remain executable source and must be reviewed before confirmation. Dependency resolution and privileged installation are delegated to Arch makepkg/pacman.
