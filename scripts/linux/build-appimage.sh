#!/bin/bash
# SPDX-FileCopyrightText: 2026 HeyValue
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Build the HeyCloud AppImage with upstream's own pipeline: the container image and admin/linux/build-appimage.sh
# used by .github/workflows/linux-appimage.yml, with HeyCloud settings. See BRANDING.md "Linux".
#
#   scripts/linux/build-appimage.sh --build-number 90            # TEST build of committed HEAD, staging update URL
#   scripts/linux/build-appimage.sh --build-number 91 --clean --export   # clean build dir (keeps out/, screenshots/)
#   scripts/linux/build-appimage.sh --build-number 92 --worktree # include uncommitted changes (dev only, "-dirty")
#   scripts/linux/build-appimage.sh --release --update-url https://updates.heyvalue.com/cloud/ --build-number 2 --export
#   scripts/linux/build-appimage.sh --build-number 93 --build-dir ~/heyvalue/build/35.0-linux-updtest --update-url http://127.0.0.1:8080/
#   scripts/linux/build-appimage.sh ... --dry-run                # only check options + print names, build nothing
#
# Build numbers (--build-number, mandatory): TEST 90+ (35.0.3.90, .91, ...); RELEASE 1-89, small and sequential
# (.2, .3, ...; must be higher than every Linux release of this version already in out/ or the export folder).
# An artifact is never overwritten: the build stops before it starts if that file name already exists in out/ or in
# the export folder (a rebuild never has the same SHA-256), and export refuses a different SHA-256.
#
# TEST (default): update URL = staging https://updates.heyvaluex.com/cloud/ unless --update-url is given.
# RELEASE (--release): --update-url is mandatory and must be exactly https://updates.heyvalue.com/cloud/; no --worktree.
# Naming: TEST builds -> HeyCloud-<version>-TEST-x86_64.AppImage, RELEASE builds -> HeyCloud-<version>-x86_64.AppImage
#         (a RELEASE artifact never contains "-TEST"; same rule as scripts\update-url.ps1 on Windows).
# Output: out/<version>[-TEST]/ with the AppImage, SHA256SUMS, BUILD-INFO.txt, THIRD-PARTY-NOTICES.txt, appdir-files.txt
# --export copies the first four to /mnt/c/heyvalue/releases/linux/<version>[-TEST]/.
set -euo pipefail

# --- pinned inputs (update together, record in BRANDING.md) ---------------------------------------------------------
# Tag client-appimage-el9-6.11.2-5 = the image .github/workflows/linux-appimage.yml uses in v35.0.3.
IMAGE="ghcr.io/nextcloud/continuous-integration-client-appimage-qt6@sha256:24966737e70a4d815aac38e8964e034aa3e3bc39a1cfaa60894c09629fcc151f"
LINUXDEPLOY_URL="https://github.com/linuxdeploy/linuxdeploy/releases/download/1-alpha-20251107-1/linuxdeploy-x86_64.AppImage"
LINUXDEPLOY_SHA256="c20cd71e3a4e3b80c3483cef793cda3f4e990aca14014d23c544ca3ce1270b4d"
LINUXDEPLOY_QT_URL="https://github.com/linuxdeploy/linuxdeploy-plugin-qt/releases/download/1-alpha-20250213-1/linuxdeploy-plugin-qt-x86_64.AppImage"
LINUXDEPLOY_QT_SHA256="15106be885c1c48a021198e7e1e9a48ce9d02a86dd0a1848f00bdbf3c1c92724"
APPIMAGETOOL_URL="https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage"
APPIMAGETOOL_SHA256="ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0"

# --- options ----------------------------------------------------------------------------------------------------------
BUILD_DIR="${HOME}/heyvalue/build/35.0-linux"
TOOLS_DIR="${HOME}/heyvalue/build/linux-tools"
STAGING_UPDATE_URL="https://updates.heyvaluex.com/cloud/"
PRODUCTION_UPDATE_URL="https://updates.heyvalue.com/cloud/"
EXPORT_ROOT="/mnt/c/heyvalue/releases/linux"
UPDATE_URL=""
BUILD_NUMBER=""
TEST_MIN_BUILD=90
CLEAN=0
WORKTREE=0
RELEASE=0
EXPORT=0
DRY_RUN=0
usage() { sed -n '5,25p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }
while [ $# -gt 0 ]; do
    case "$1" in
        --clean) CLEAN=1 ;;
        --worktree) WORKTREE=1 ;;
        --release) RELEASE=1 ;;
        --export) EXPORT=1 ;;
        --dry-run) DRY_RUN=1 ;;
        --update-url) UPDATE_URL="$2"; shift ;;
        --build-number) BUILD_NUMBER="$2"; shift ;;
        --build-dir) BUILD_DIR="$2"; shift ;;
        -h|--help) usage 0 ;;
        *) echo "Unknown option: $1" >&2; usage 1 ;;
    esac
    shift
done
fail() { echo "ERROR: $*" >&2; exit 1; }
[ -n "$BUILD_NUMBER" ] || fail "--build-number is required (TEST: ${TEST_MIN_BUILD}+, RELEASE: 1-$((TEST_MIN_BUILD - 1)), sequential)"
[[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || fail "--build-number must be a number"
BUILD_NUMBER=$((10#$BUILD_NUMBER))
if [ "$RELEASE" = 1 ]; then
    [ "$BUILD_NUMBER" -ge 1 ] && [ "$BUILD_NUMBER" -lt "$TEST_MIN_BUILD" ] \
        || fail "RELEASE build numbers are 1-$((TEST_MIN_BUILD - 1)) (got $BUILD_NUMBER)"
else
    [ "$BUILD_NUMBER" -ge "$TEST_MIN_BUILD" ] || fail "TEST build numbers start at $TEST_MIN_BUILD (got $BUILD_NUMBER)"
fi
if [ "$RELEASE" = 1 ]; then
    BUILD_TYPE="RELEASE"
    [ -n "$UPDATE_URL" ] || fail "--release needs --update-url $PRODUCTION_UPDATE_URL"
    [[ "$UPDATE_URL" != *heyvaluex* ]] || fail "--release with a staging update URL ($UPDATE_URL)"
    [ "$UPDATE_URL" = "$PRODUCTION_UPDATE_URL" ] || fail "--release needs --update-url $PRODUCTION_UPDATE_URL (got $UPDATE_URL)"
    [ "$WORKTREE" = 0 ] || fail "--release builds committed HEAD only (no --worktree)"
else
    BUILD_TYPE="TEST"
    UPDATE_URL="${UPDATE_URL:-$STAGING_UPDATE_URL}"
fi
# https only; plain http is accepted for a local test server (docs/update-server.md "Testing")
[[ "$UPDATE_URL" =~ ^https://|^http://(127\.0\.0\.1|localhost)[:/] ]] || fail "--update-url must be an https:// URL"

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO"
ver() { sed -n "s/^set(${1} *\([0-9]*\)).*/\1/p" VERSION.cmake; }
VERSION="$(ver MIRALL_VERSION_MAJOR).$(ver MIRALL_VERSION_MINOR).$(ver MIRALL_VERSION_PATCH)"
VERSION_RE="${VERSION//./\\.}"
FULL_VERSION="${VERSION}.${BUILD_NUMBER}"
COMMIT="$(git rev-parse HEAD)"
REVISION="$COMMIT"
if [ "$WORKTREE" = 1 ] && [ -n "$(git status --porcelain)" ]; then REVISION="${COMMIT}-dirty"; fi
# Artifact naming rule: TEST artifacts carry "-TEST", RELEASE artifacts never do (checked again before export).
assert_artifact_name() { # <file name>
    if [ "$RELEASE" = 1 ]; then
        [[ "$1" != *-TEST* ]] || fail "RELEASE artifact must not contain '-TEST': $1"
    else
        [[ "$1" == *-TEST* ]] || fail "TEST artifact must contain '-TEST': $1"
    fi
}
if [ "$RELEASE" = 1 ]; then APPIMAGE="HeyCloud-${FULL_VERSION}-x86_64.AppImage"
else APPIMAGE="HeyCloud-${FULL_VERSION}-TEST-x86_64.AppImage"; fi
assert_artifact_name "$APPIMAGE"
OUT_NAME="$FULL_VERSION"
[ "$RELEASE" = 1 ] || OUT_NAME="$FULL_VERSION-TEST"
OUT_DIR="$BUILD_DIR/out/$OUT_NAME"
EXPORT_DEST="$EXPORT_ROOT/$OUT_NAME"

# --- no overwrites: every artifact name is used once --------------------------------------------------------------------
# Build numbers already used for this version (any build type), from out/ and the export folder.
used_numbers() { # [release|all] -> build numbers already used for $VERSION, one per line, ascending
    local names
    names="$(find "$BUILD_DIR/out" "$EXPORT_ROOT" -mindepth 1 -maxdepth 2 -type f \
                  -name "HeyCloud-${VERSION}.*-x86_64.AppImage" -printf '%f\n' 2>/dev/null || true)"
    [ "${1:-all}" = release ] && names="$(grep -v -e '-TEST-' <<<"$names" || true)"
    sed -n -E "s/^HeyCloud-${VERSION_RE}\.([0-9]+)(-TEST)?-x86_64\.AppImage$/\1/p" <<<"$names" | sort -n -u
}
next_free() {
    if [ "$RELEASE" = 1 ]; then
        local last; last="$(used_numbers release | tail -1)"; echo $(( ${last:-0} + 1 ))
    else
        local n=$TEST_MIN_BUILD; while used_numbers all | grep -qx "$n"; do n=$((n + 1)); done; echo "$n"
    fi
}
for existing in "$OUT_DIR/$APPIMAGE" "$EXPORT_DEST/$APPIMAGE"; do
    if [ -e "$existing" ]; then
        fail "$existing already exists (SHA-256 $(sha256sum "$existing" | cut -d' ' -f1)); a new build would overwrite it with a different SHA-256 - use --build-number $(next_free)"
    fi
done
if [ "$RELEASE" = 1 ]; then
    LAST_RELEASE="$(used_numbers release | tail -1)"
    if [ -n "$LAST_RELEASE" ] && [ "$BUILD_NUMBER" -le "$LAST_RELEASE" ]; then
        fail "RELEASE build numbers are sequential: $VERSION.$LAST_RELEASE already exists, next is --build-number $((LAST_RELEASE + 1))"
    fi
    if [ "$EXPORT" = 1 ] && [ -n "$(ls -A "$EXPORT_DEST" 2>/dev/null)" ]; then
        fail "$EXPORT_DEST already exists - a RELEASE export is never overwritten (use --build-number $(next_free))"
    fi
fi

if [ "$DRY_RUN" = 1 ]; then
    echo "DRY RUN: $BUILD_TYPE build $FULL_VERSION, commit $REVISION"
    echo "  update URL: $UPDATE_URL"
    echo "  artifact:   $APPIMAGE"
    echo "  output:     $OUT_DIR"
    if [ "$EXPORT" = 1 ]; then echo "  export to:  $EXPORT_DEST"; fi
    exit 0
fi

command -v docker >/dev/null || { echo "docker not found" >&2; exit 1; }
# --clean keeps out/ (earlier artifacts are never deleted) and screenshots/ (WSLg test screenshots, CLAUDE.md "Linux")
if [ "$CLEAN" = 1 ] && [ -d "$BUILD_DIR" ]; then
    find "$BUILD_DIR" -mindepth 1 -maxdepth 1 ! -name screenshots ! -name out -exec rm -rf {} +
fi
mkdir -p "$BUILD_DIR"/{src,out,logs} "$OUT_DIR" "$TOOLS_DIR"
LOG="$BUILD_DIR/logs/build-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee "$LOG") 2>&1
echo "HeyCloud AppImage $FULL_VERSION ($BUILD_TYPE build), commit $REVISION"
echo "Update URL baked in: $UPDATE_URL"
echo "Build dir $BUILD_DIR, log $LOG"

# --- pinned tools, verified on the host, cached in TOOLS_DIR (checked again inside the container) --------------------
fetch() { # <file> <url> <sha256>
    local f="$TOOLS_DIR/$1"
    if [ ! -f "$f" ] || ! echo "$3  $f" | sha256sum -c --status -; then
        curl -fsSL -o "$f.part" "$2"
        echo "$3  $f.part" | sha256sum -c --status - || { echo "SHA-256 mismatch for $2" >&2; rm -f "$f.part"; exit 1; }
        mv "$f.part" "$f"
    fi
    echo "tool ok: $1 ($3)"
}
fetch linuxdeploy-x86_64.AppImage "$LINUXDEPLOY_URL" "$LINUXDEPLOY_SHA256"
fetch linuxdeploy-plugin-qt-x86_64.AppImage "$LINUXDEPLOY_QT_URL" "$LINUXDEPLOY_QT_SHA256"
fetch appimagetool-x86_64.AppImage "$APPIMAGETOOL_URL" "$APPIMAGETOOL_SHA256"

# --- source: committed HEAD (git archive, .tag = commit) or the work tree; only changed files are touched so a kept
#     build dir builds incrementally. Generated icon PNGs (written next to the SVGs by CMake) are protected. ----------
STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
if [ "$WORKTREE" = 1 ]; then
    git ls-files -z --cached --others --exclude-standard | rsync -a --from0 --files-from=- ./ "$STAGE/"
    echo "$REVISION" > "$STAGE/.tag"
else
    git archive --format=tar HEAD | tar -x -C "$STAGE"
fi
rsync -rlpc --delete --exclude=/build-client --exclude='/*.AppImage' \
      --filter='P /theme/**/[0-9]*-*.png' "$STAGE/" "$BUILD_DIR/src/"
rm -f "$BUILD_DIR"/src/*.AppImage

# --- build inside the upstream container ------------------------------------------------------------------------------
docker pull -q "$IMAGE" >/dev/null || docker image inspect "$IMAGE" >/dev/null
docker run --rm \
    -v "$BUILD_DIR:/work" -v "$TOOLS_DIR:/tools:ro" \
    -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
    -e APPNAME=HeyCloud -e EXECUTABLE_NAME=heycloud \
    -e BUILD_UPDATER=ON -e BUILDNR="$BUILD_NUMBER" -e VERSION_SUFFIX="" \
    -e DESKTOP_CLIENT_ROOT=/work/src -e QT_BASE_DIR=/root/linux-gcc-x86_64 \
    -e CMAKE_EXTRA_ARGS="-DAPPLICATION_UPDATE_URL=${UPDATE_URL} -DNEXTCLOUD_DEV=OFF" \
    -e TOOLS_DIR=/tools \
    -e LINUXDEPLOY_URL="$LINUXDEPLOY_URL" -e LINUXDEPLOY_SHA256="$LINUXDEPLOY_SHA256" \
    -e LINUXDEPLOY_QT_URL="$LINUXDEPLOY_QT_URL" -e LINUXDEPLOY_QT_SHA256="$LINUXDEPLOY_QT_SHA256" \
    -e APPIMAGETOOL_URL="$APPIMAGETOOL_URL" -e APPIMAGETOOL_SHA256="$APPIMAGETOOL_SHA256" \
    -e APPDIR_HOOK=/work/src/scripts/linux/appdir-hook.sh \
    -e HEYCLOUD_VERSION="$FULL_VERSION" -e HEYCLOUD_COMMIT="$REVISION" -e HEYCLOUD_OUT="/work/out/$OUT_NAME" -e HEYCLOUD_IMAGE="$IMAGE" \
    "$IMAGE" bash -c '
        rc=0
        python3 /work/src/admin/linux/tests/test_appimage_icon.py && /work/src/admin/linux/build-appimage.sh || rc=$?
        chown -R "$HOST_UID:$HOST_GID" /work
        exit $rc'

# --- output -----------------------------------------------------------------------------------------------------------
built=( "$BUILD_DIR"/src/heycloud-*-x86_64.AppImage )
[ -f "${built[0]}" ] || { echo "No AppImage produced" >&2; exit 1; }
assert_artifact_name "$APPIMAGE"
[ ! -e "$OUT_DIR/$APPIMAGE" ] || fail "$OUT_DIR/$APPIMAGE appeared during the build - not overwriting it"
mv "${built[0]}" "$OUT_DIR/$APPIMAGE"
chmod a+x "$OUT_DIR/$APPIMAGE"
( cd "$OUT_DIR" && sha256sum "$APPIMAGE" > SHA256SUMS )

# --- verify the update URL baked into the finished AppImage -----------------------------------------------------------
CHECK="$(mktemp -d)"
( cd "$CHECK" && "$OUT_DIR/$APPIMAGE" --appimage-extract 'usr/bin/heycloud' >/dev/null \
              && "$OUT_DIR/$APPIMAGE" --appimage-extract 'usr/lib/libheycloudsync.so*' >/dev/null )
BAKED="$(strings "$CHECK"/squashfs-root/usr/bin/heycloud "$CHECK"/squashfs-root/usr/lib/libheycloudsync.so* \
         | grep -oE 'https?://(updates\.[A-Za-z0-9.-]+|127\.0\.0\.1(:[0-9]+)?|localhost(:[0-9]+)?)/[A-Za-z0-9/_.-]*' | sort -u)"
rm -rf "$CHECK"
[ "$BAKED" = "$UPDATE_URL" ] || fail "update URL in the AppImage is '$BAKED', expected '$UPDATE_URL'"
if [ "$RELEASE" = 1 ] && grep -q heyvaluex <<<"$BAKED"; then fail "RELEASE AppImage contains a staging URL"; fi
echo "Verified update URL in the AppImage: $BAKED"

cat > "$OUT_DIR/BUILD-INFO.txt" <<EOF
HeyCloud $FULL_VERSION (Linux x86_64 AppImage) - $BUILD_TYPE build
Update URL:    $UPDATE_URL
Source:        https://github.com/mdobra/heyvalue-desktop commit $REVISION
Built:         $(date -u +%Y-%m-%dT%H:%M:%SZ)
Image:         $IMAGE
linuxdeploy:   $LINUXDEPLOY_URL ($LINUXDEPLOY_SHA256)
plugin-qt:     $LINUXDEPLOY_QT_URL ($LINUXDEPLOY_QT_SHA256)
appimagetool:  $APPIMAGETOOL_URL ($APPIMAGETOOL_SHA256)
EOF
echo
echo "Done ($BUILD_TYPE build, update URL $UPDATE_URL): $OUT_DIR/$APPIMAGE"
cat "$OUT_DIR/SHA256SUMS"

# --- export to the Windows release folder -----------------------------------------------------------------------------
if [ "$EXPORT" = 1 ]; then
    DEST="$EXPORT_DEST"
    assert_artifact_name "$APPIMAGE"
    [ -d "$EXPORT_ROOT" ] || fail "export folder $EXPORT_ROOT does not exist"
    if [ "$RELEASE" = 1 ] && [ -n "$(ls -A "$DEST" 2>/dev/null)" ]; then
        fail "$DEST already exists - a RELEASE export is never overwritten (use a new --build-number)"
    fi
    NEW_SHA="$(cut -d' ' -f1 "$OUT_DIR/SHA256SUMS")"
    if [ -e "$DEST/$APPIMAGE" ]; then
        OLD_SHA="$(sha256sum "$DEST/$APPIMAGE" | cut -d' ' -f1)"
        [ "$OLD_SHA" = "$NEW_SHA" ] || fail "$DEST/$APPIMAGE exists with SHA-256 $OLD_SHA (new: $NEW_SHA) - not overwriting"
        echo "$DEST/$APPIMAGE already exported with the same SHA-256"
    fi
    mkdir -p "$DEST"
    for f in SHA256SUMS BUILD-INFO.txt THIRD-PARTY-NOTICES.txt; do
        if [ -e "$DEST/$f" ] && ! cmp -s "$OUT_DIR/$f" "$DEST/$f" && [ ! -e "$DEST/$APPIMAGE" ]; then
            fail "$DEST/$f exists and belongs to another build - not overwriting"
        fi
    done
    [ -e "$DEST/$APPIMAGE" ] || cp "$OUT_DIR/$APPIMAGE" "$DEST/"
    cp "$OUT_DIR/SHA256SUMS" "$OUT_DIR/BUILD-INFO.txt" "$OUT_DIR/THIRD-PARTY-NOTICES.txt" "$DEST/"
    ( cd "$DEST" && sha256sum -c SHA256SUMS ) || fail "checksum mismatch after export to $DEST"
    echo "Exported ($BUILD_TYPE build) to $DEST"
fi
