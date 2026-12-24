# MOMMAUR

[![GitHub releases](https://img.shields.io/github/v/release/sakezinhaa/mommaur.svg)](https://github.com/sakezinhaa/mommaur/releases)
[![Lua 5.4](https://img.shields.io/badge/Lua-5.4-2255AA)](https://www.lua.org/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/sakezinhaa/mommaur/blob/main/LICENSE)
[![Bootstrap](https://img.shields.io/badge/bootstrap-GitHub%20Releases-8A2BE2?labelColor=171321)](https://raw.githubusercontent.com/sakezinhaa/mommaur/main/install.sh)

Animated AUR package management for Arch Linux, made with care by [@sakezinhaa](https://github.com/sakezinhaa).

MOMMAUR is a Lua 5.4 terminal interface for AUR discovery and package management. It uses the official AUR RPC v5 for search. AUR builds are cloned and compiled with `makepkg` as the invoking unprivileged user. The UI fetches and displays the PKGBUILD before requesting a separate build confirmation; privilege is requested through the hidden in-TUI sudo prompt, and trusted pacman commands run in background jobs.

## Requirements

Linux, Lua 5.4 (the target) or compatible Lua 5.5, curl, gzip, git, pacman/makepkg and sudo for package operations, `base-devel` for compiling AUR packages on Arch, and `/usr/bin/stdbuf` from coreutils for live pacman output. JSON decoding is included in `src/json.lua`; there is no Lua JSON package dependency. The terminal should support ANSI escape codes. Source builds are architecture independent; release tarballs contain a Lua launcher and source, not native ELF binaries. Packaging additionally uses the Arch/GNU shell utilities (`find`, `stat`, `tar`, `zip`, and `sha256sum`). `make verify LUA=/path/to/lua5.4` runs the suite with a specific Lua 5.4 interpreter.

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

Install from the official repository:

```sh
curl -fsSL https://raw.githubusercontent.com/sakezinhaa/mommaur/main/install.sh | sh
```

The default `ULTRA` bootstrap is an animated Mommy experience on a color-capable TTY: an aligned lavender wordmark, a restrained midnight-violet/lavender/pastel-pink gradient, soft particles, step transitions, an animated download bar with measured bytes and three-decimal percentages, and a final celebration. It uses the same visual palette as the Lavender Dream TUI without changing the secure installation transaction. `MOMMAUR_BOOTSTRAP_STYLE=BALANCED` reduces the animation workload; `ACCESSIBLE`, `MOMMAUR_ACCESSIBLE=1`, or `MOMMAUR_REDUCE_MOTION=1` selects static text and disables color. `NO_COLOR`, terminals without color support, and redirected output use plain text without ANSI animation. Download percentages are shown only when the server provides a real total; unknown totals stay indeterminate.

## Arch Linux packaging and AUR readiness

`packaging/PKGBUILD` builds the Lua source and launcher as an architecture-independent Arch package. It installs the executable in `/usr/bin`, application files in `/usr/share/mommaur`, documentation in `/usr/share/doc/mommaur`, and the license in `/usr/share/licenses/mommaur`. The source is pinned to an immutable GitHub commit archive with an exact SHA-256; the PKGBUILD does not use `SKIP`, does not require root during `package()`, and does not install a second ownership marker when pacman already owns the files.

```sh
cd packaging
makepkg --printsrcinfo > .SRCINFO
makepkg --clean --cleanbuild
namcap PKGBUILD
namcap mommaur-*.pkg.tar.*
```

The Arch CI workflow runs the complete test suite, validates `.SRCINFO`, builds as an unprivileged user, runs `namcap`, and installs/removes the package only inside a disposable Arch container.

### Security model

- AUR snapshots and PKGBUILDs are reviewed and built only as the invoking unprivileged user. MOMMAUR never runs `makepkg` or a PKGBUILD through `sudo`.
- Privilege escalation is limited to the reviewed pacman install/removal commands after explicit in-TUI confirmation. The sudo password is entered in a hidden prompt and passed through a private pipe, never argv, environment variables, logs, or the PKGBUILD.
- Downloaded archives require HTTPS, exact unique SHA-256 entries, safe paths, and regular files/directories only. Package artifacts are checked for provenance, ownership, type, and supported package extensions before installation.
- Local and release updates use staged trees, ownership/manifest checks, symlink refusal, atomic swaps, launcher smoke tests, and rollback on failure or interruption. Unknown user files block replacement instead of being deleted.
- Configuration, history, and XDG user data are preserved during program updates and removal unless the user explicitly confirms data deletion.

### AUR submission preparation

The repository contains a ready-to-review `packaging/PKGBUILD` and generated `packaging/.SRCINFO`. Publication to the AUR is a separate, explicitly authorized action; this project does not push to the AUR automatically. When authorized, the maintainer can use:

```sh
git clone ssh://aur@aur.archlinux.org/mommaur.git
cp packaging/PKGBUILD packaging/.SRCINFO /path/to/mommaur-aur/
cd /path/to/mommaur-aur
git add PKGBUILD .SRCINFO
git commit -m "Update to 1.1.2"
git push origin main
```

### Official `extra` policy assessment

MOMMAUR is an AUR helper/pacman wrapper: it searches the AUR, builds packages, and invokes pacman. Arch's current policy states that pacman wrappers are never permitted in the official repositories; other AUR helpers require a proposal to `arch-dev-public` and respect maintainer objections. Popularity thresholds and maintainer sponsorship are community/policy considerations, not something this repository can self-certify. Therefore AUR readiness does **not** imply acceptance into `extra`, and no official-repository status is claimed. The legitimate route is AUR publication and community testing first, followed by an `arch-dev-public` proposal if the maintainers consider it appropriate.

## Lavender Dream renderer

The default `ULTRA` profile uses a coordinated midnight-violet, lavender and pastel-pink palette. The renderer is integrated with the real TUI, not a separate demo: it provides layered atmospheric light and particles, parallax, UTF-8 cell composition, Braille sub-cell details, coordinate-based block rings, liquid selection/tab indicators, motion trails and spring easing. The operation view uses one large circular instrument for the active operation. Known download progress is calculated from transferred archive bytes and the server's `Content-Length`. If the snapshot endpoint returns an empty body, the git fallback uses `--progress` and real `Receiving objects: done/total` measurements instead of inventing a byte total. Pacman transaction lines provide real measurement points. The renderer counts linearly between those real measurements on every rendered frame, including the decimal places, in real time; the number of displayed values is limited by the terminal FPS. Unknown totals stay indeterminate, and a genuinely successful operation finishes at `100.000%`. A completed download remains visible at full real progress until the user returns, then the PKGBUILD review is shown.

`BALANCED` reduces atmospheric density and `PERFORMANCE` disables decorative particles. `MOMMAUR_FPS` and `MOMMAUR_PARTICLES` remain available for tuning. `MOMMAUR_REDUCE_MOTION=1` or `MOMMAUR_ACCESSIBLE=1` snaps selection/tab motion and freezes ambient animation. `NO_COLOR` disables color sequences, `MOMMAUR_ASCII=1` selects ASCII panel/ring fallbacks, and terminals without truecolor automatically use 256-color or basic ANSI rendering. The layout reflows to the actual terminal dimensions and shows a compact message when there is not enough room for the three-panel workspace.

## Accessibility

MOMMAUR keeps all operations keyboard-driven, uses text labels in addition to color, and marks selection with a glyph. `MOMMAUR_ACCESSIBLE=1` enables high contrast and reduced motion together. `MOMMAUR_CONTRAST=high` enables high contrast; `MOMMAUR_REDUCE_MOTION=1` disables animation movement. `MOMMAUR_HIGH_CONTRAST=1` remains supported for compatibility. For terminal font scaling, use the terminal emulator's zoom/font-size control before launching MOMMAUR: ANSI TUI applications have no portable terminal protocol to change the user's font size. The layout reflows to the terminal's actual row/column size.

Screen readers receive ordinary package names, operation labels, confirmations, and status text through the terminal's text stream. MOMMAUR does not currently expose native semantic widgets or a screen-reader speech API; reading behavior and announcements depend on the terminal and screen reader. Animated mode rewrites the TUI, so `MOMMAUR_ACCESSIBLE=1` is recommended with screen readers. Physical TTY and specific assistive-technology combinations still need direct validation.

## Manual use

```sh
lua main.lua
```

Or install the launcher and source tree with `make install`; run `make verify` for syntax and tests. The TUI, command help, and bootstrap messages are in English. Runtime configuration: `MOMMAUR_LANG=en`, `MOMMAUR_PROFILE=ULTRA|BALANCED|PERFORMANCE`, `MOMMAUR_FPS=60`, `MOMMAUR_PARTICLES=30`, `MOMMAUR_ACCESSIBLE=1`, `MOMMAUR_REDUCE_MOTION=1`, `MOMMAUR_CONTRAST=normal|high`, `MOMMAUR_HIGH_CONTRAST=1`, `MOMMAUR_ASCII=1`, `NO_COLOR`, `MOMMAUR_AUR_PACKAGES`, `MOMMAUR_KEY_UP`, `MOMMAUR_KEY_DOWN`, `MOMMAUR_KEY_PREVIOUS_TAB`, and `MOMMAUR_KEY_NEXT_TAB`.

## Installation reliability

AUR installation resolves dependencies from `.SRCINFO`, builds with `makepkg --nodeps` in a background job, and runs the required `pacman -S`/`pacman -U` operations in privileged jobs. The sudo password is entered in a hidden TUI prompt and sent through a private FIFO to `sudo -S`; it is not stored in argv, environment variables, a password file, or job logs, and the PKGBUILD does not receive it. The TUI and circular operation view remain visible throughout. Pacman output is line-buffered with GNU `/usr/bin/stdbuf` in the same privileged invocation when available; systems with uutils `stdbuf` use direct pacman output instead of triggering that implementation's temporary-directory leak; `makepkg` and PKGBUILD validation remain unprivileged. Package installation also filters `--packagelist` entries to files actually produced by the build, skips absent debug artifacts, rejects unsafe links/special files, preserves split-package arguments and paths containing spaces or quotes, and fails cleanly when no installable file exists. Missing job results return an error instead of raising a Lua exception, and the PKGBUILD review output limit accommodates the complete allowed PKGBUILD. Prepare removes stale progress files without following symbolic links and writes the measured `Content-Length` safely under the job worker's noclobber mode, so repeated installations do not fail with `cannot overwrite existing file`. Temporary build, update, bootstrap and test directories use `mktemp -p` with relative templates for compatibility with both GNU coreutils and uutils coreutils.

## Controls

W/S navigate; A/D switch tabs; Tab twice enters search; Esc leaves search; 0 Home; 1 Anime; 2 Streaming; Space toggles multi-selection; Enter requests installation after source preview; Backspace requests removal; Ctrl-Q exits. Kitty keyboard protocol terminals also support Ctrl+Shift+Space (select), Ctrl+Shift+Enter (install), Ctrl+Shift+Tab (remove), and Ctrl+Shift+Alt+Enter (install). Other terminals use Space/Enter/Backspace fallbacks. The input layer disables XON/XOFF so Ctrl-Q reaches MOMMAUR.

The unfiltered Home tab downloads the official AUR name index from `https://aur.archlinux.org/packages.gz` in a background job, validates and decompresses it, removes duplicates, and sorts every package alphabetically. The RPC search endpoint rejects empty queries, so MOMMAUR does not pretend that an empty RPC search returns the catalog. The index is cached for five minutes; its name-only rows do not invent metadata, and Enter fetches the PKGBUILD for review before installation. `MOMMAUR_AUR_PACKAGES` can override the HTTPS index URL for forks or tests. Job output remains bounded, and a truncated index is rejected instead of displayed as a complete catalog.

Anime and Streaming reuse the same five-minute AUR index cache and apply their respective name/description filters; an empty search restores the filtered catalog instead of clearing it. A completed circular operation remains visible at its real final percentage until the user presses a key, and that first key only returns to the workspace.

Tabs: Home, AUR, Anime, Streaming, Installed, History, Cache. In Cache, press C and confirm to run pacman cache cleanup. Source download, PKGBUILD preparation, dependency installation, builds, and final package installation remain in the TUI operation view with its circular progress indicator. Sudo authentication uses the hidden in-TUI password prompt and a private pipe; builds run without credentials, while only the trusted pacman commands receive `sudo -S`. The initial package source download displays measured archive bytes divided by the server's `Content-Length` when the snapshot endpoint supplies both a body and a total; otherwise MOMMAUR falls back to a shallow Git clone and keeps the circle indeterminate. In this workspace the AUR endpoint returned an empty HTTP 200 body with no total, and the real shallow clone fallback succeeded. Later source downloads managed internally by makepkg have no byte-total progress integrated yet.

## Update and uninstall

The updater uses `sakezinhaa/mommaur` by default; set `MOMMAUR_REPO=owner/repository` only for forks or tests. `mommaur --check-updates` queries GitHub Releases. `mommaur --update` downloads the matching release, validates its unique SHA-256 entry and archive contents, compares the old and new trees so unknown files block the swap, and restores the previous tree if replacement fails. For a system bundle install, run `sudo mommaur --update`. Package-manager installs should be updated through pacman. `mommaur --uninstall` and `make uninstall` require the managed-file allowlist before removing program files; unrecognized files and legacy unmanifested trees are preserved and cause a refusal. User data removal remains a separate confirmation. `make uninstall` removes the local installation under `PREFIX` and preserves XDG user data.

## Build and release

`make verify` runs the test suite. `make package` (with `zip` installed) writes `dist/mommaur-linux-x86_64.tar.gz` and `dist/mommaur-source.zip`, each with a `.sha256` file. The source ZIP uses an explicit allowlist and excludes `dist`, caches, `.pyc`, symbolic links, and nested ZIPs. CI includes an Ubuntu Lua 5.4 job and an Arch Linux package job; third-party actions are pinned to immutable commit SHAs. Release artifacts are published only from semantic tags that exactly match `src/config.lua` version, e.g. `git tag v1.1.2 && git push origin v1.1.2`. The workflows use the official `sakezinhaa/mommaur` repository. The public `v1.0.0` release exists; `v1.1.0` and `v1.1.1` tags do not have published releases. The current version is `1.1.2`.

## Validation and limitations

The input reader is nonblocking and the render loop paces itself at the selected FPS without spawning an external `sleep` process per frame. Pseudo-TTY tests use a local failed AUR fixture and measure steady state after warmup; the pacing thresholds are unchanged. In the final host and Arch-container runs, 15 FPS targets measured 13.7–14.7 FPS, 30 FPS targets measured 25.0–26.1 FPS, and 60 FPS targets measured 49.3–51.2 FPS. These are measured outputs, not a claim that every terminal sustains 60 FPS.

**Passed in this workspace:** `make verify` with Lua 5.4.8 and Lua 5.5.1; Lua unit and integration tests, including Lavender palette/capability, easing/spring, UTF-8, Braille/block geometry, circular percentage alignment, indeterminate progress, ASCII, 256-color/basic ANSI detection and `NO_COLOR` renderer tests; background jobs and cancellation; Home AUR index parsing, deduplication, alphabetical ordering, caching and real download of the complete catalog (over 131,000 packages; the live count changes); local install/uninstall; AUR install command integration tests for noninteractive sudo, absent debug artifacts, split packages, special paths and empty output, plus a real makepkg build with mocked sudo/pacman; ownership, symlink, manifest, unknown-file, checksum, and rollback tests; mocked GitHub/curl bootstrap and updater apply with the lavender ULTRA intro, aligned logo geometry, progress/celebration, measured byte progress, atomic swap, and TTY/`NO_COLOR`/accessible modes (including accessible mode on a truecolor TTY); isolated Lua updater uninstall tests; and pseudo-TTY input/restoration tests. Real tmux frames were inspected for the unfiltered Home catalog, the normal workspace, AUR search results, selection/detail updates, tab transitions, known and unknown downloads, completion/error states, reduced motion, ASCII, and a 40×14 terminal. `make package` produced a clean x86_64 tarball and source ZIP; both SHA-256 files passed verification and the source archive contains no nested ZIPs or caches. The public `v1.0.0` release assets also passed SHA-256 verification, and the raw bootstrap returned HTTP 200 and completed a real x86_64 installation, `mommaur --version`, and isolated uninstall with data preservation. The complete suite also passed in a disposable Arch Linux container as an unprivileged user; `packaging/PKGBUILD` built successfully, `.SRCINFO` matched `makepkg --printsrcinfo`, `namcap` exited 0 with heuristic script-dependency warnings, and pacman install, upgrade (`1.1.2-1` to `1.1.2-2`), launcher smoke test, and removal passed only inside that container. `actionlint` 1.7.12 passed all workflows, and ShellCheck reported no error-severity findings.

**Not validated / remaining blockers:** physical TTY hardware and multiple terminal emulators; real pacman installation or removal on the host (validation used only a disposable container); a public GitHub update end to end; native screen-reader semantic widgets and terminal font scaling. Real privileged pacman cancellation and the same-origin SHA-256 trust model remain limitations. Both GitHub Actions workflows pass on the latest `main` commit, including the Ubuntu test/package job and the Arch package job. No `v1.1.2` tag or release has been published, and no AUR or official-repository submission has been made. PKGBUILDs remain executable source and must be reviewed before confirmation. Dependency resolution and privileged installation are delegated to Arch makepkg/pacman. The current version is `1.1.2`; publication status is tracked on GitHub.
