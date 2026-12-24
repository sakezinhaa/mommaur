#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
. "$ROOT/scripts/install-safety.sh"
VERSION=$(sed -n 's/.*version="\([^"]*\)".*/\1/p' "$ROOT/src/config.lua" | head -n1)
[ -n "$VERSION" ] || { echo 'Could not read version' >&2; exit 1; }
PKGVERSION=$(sed -n 's/^pkgver=//p' "$ROOT/packaging/PKGBUILD" | head -n1)
[ "$PKGVERSION" = "$VERSION" ] || { echo "Version mismatch: src/config.lua=$VERSION packaging/PKGBUILD=$PKGVERSION" >&2; exit 1; }
if [ "${GITHUB_REF_TYPE:-}" = tag ]; then
  TAG=${GITHUB_REF_NAME:-}
  printf '%s\n' "$TAG" | grep -Eq '^v[0-9]+\.[0-9]+\.[0-9]+$' || { echo "Refusing non-stable or malformed tag: $TAG" >&2; exit 1; }
  [ "$TAG" = "v$VERSION" ] || { echo "Tag $TAG does not match application version $VERSION" >&2; exit 1; }
fi
OUT=${1:-"$ROOT/dist"}; mkdir -p "$OUT"; OUT=$(CDPATH= cd -- "$OUT" && pwd); TMP=$(mktemp -d -p "${TMPDIR:-/tmp}" "mommaur-package.XXXXXXXX"); trap 'rm -rf "$TMP"' EXIT HUP INT TERM
for tool in zip tar sha256sum find awk sort grep; do command -v "$tool" >/dev/null 2>&1 || { echo "Missing packaging dependency: $tool" >&2; exit 1; }; done
# The previous build mislabeled an unvalidated ARM bundle; never leave it in
# the release output directory when producing the current x86_64-only artifact.
rm -f "$OUT/mommaur-linux-aarch64.tar.gz" "$OUT/mommaur-linux-aarch64.tar.gz.sha256"
for arch in x86_64; do
 stage="$TMP/mommaur"; mkdir -p "$stage/bin" "$stage/share/mommaur"
 cp "$ROOT/main.lua" "$stage/main.lua"; cp -R "$ROOT/src" "$stage/src"; cp "$ROOT/bin-mommaur" "$stage/bin/mommaur"; cp "$ROOT/LICENSE" "$ROOT/README.md" "$stage/share/mommaur/"
 mommaur_write_manifest "$stage" 'release bundle' || { echo 'Could not write release manifest' >&2; exit 1; }
 mommaur_verify_manifest "$stage" || { echo 'Release bundle failed manifest validation' >&2; exit 1; }
 tar --sort=name --mtime="@0" --owner=0 --group=0 --numeric-owner -czf "$OUT/mommaur-linux-$arch.tar.gz" -C "$TMP" mommaur
 (cd "$OUT" && sha256sum "mommaur-linux-$arch.tar.gz" > "mommaur-linux-$arch.tar.gz.sha256")
 rm -rf "$stage"
done

# Build a source archive from an explicit allowlist.  The output ZIP is
# removed first so `zip` can never retain entries from an earlier archive.
rm -f "$OUT/mommaur-source.zip" "$OUT/mommaur-source.zip.sha256"
zip_stage="$TMP/source"; mkdir -p "$zip_stage"
for path in main.lua bin-mommaur install.sh Makefile README.md LICENSE; do cp "$ROOT/$path" "$zip_stage/"; done
for dir in src scripts tests packaging .github; do cp -R "$ROOT/$dir" "$zip_stage/"; done
rm -rf "$zip_stage/tests/__pycache__"
find "$zip_stage" -type f \( -name '*.zip' -o -name '*.pyc' \) -delete
if find "$zip_stage" -type l -print -quit | grep -q .; then echo 'Refusing to package symbolic links' >&2; exit 1; fi
(cd "$zip_stage" && zip -q -r -X "$OUT/mommaur-source.zip" .)
(cd "$OUT" && sha256sum mommaur-source.zip > mommaur-source.zip.sha256)
