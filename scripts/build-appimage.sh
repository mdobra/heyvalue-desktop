#!/bin/bash
# HeyCloud - Linux AppImage (wrapper around upstream admin/linux/build-appimage.sh).
#
# Run INSIDE the upstream build container, from the repo root, e.g.
#   docker run --rm -v "$PWD":/src -w /src \
#     ghcr.io/nextcloud/continuous-integration-client-appimage-qt6:client-appimage-el9-6.11.2-5 \
#     bash scripts/build-appimage.sh --version-build 0
#
#   bash scripts/build-appimage.sh [--version-build N]                     # TEST build, staging update URL
#   bash scripts/build-appimage.sh --release --version-build 2 --update-url https://updates.heyvalue.com/cloud/
#   bash scripts/build-appimage.sh ... --dry-run                           # checks + output name only, no build
#
# Same rules as the Windows scripts (scripts/update-url.ps1):
#   - default update URL = staging https://updates.heyvaluex.com/cloud/ -> TEST build
#   - --release needs --update-url = exactly https://updates.heyvalue.com/cloud/ (fails on "heyvaluex"),
#     a clean git tree and --version-build > 0
#   - naming: TEST  -> HeyCloud-<ver>-TEST-x86_64.AppImage, RELEASE -> HeyCloud-<ver>-x86_64.AppImage (never -TEST)
#   - after the build the update URL compiled into heycloud / libheycloudsync must equal --update-url
# Output: <repo root>/<name>.AppImage. NOT YET RUN: the HeyCloud Linux build has never been built or tested.
set -euo pipefail

PRODUCTION_URL="https://updates.heyvalue.com/cloud/"
STAGING_URL="https://updates.heyvaluex.com/cloud/"

release=0; dry_run=0; version_build=0; update_url="$STAGING_URL"; url_given=0
while [ $# -gt 0 ]; do
    case "$1" in
        --release)       release=1 ;;
        --dry-run)       dry_run=1 ;;
        --version-build) version_build="$2"; shift ;;
        --update-url)    update_url="$2"; url_given=1; shift ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

die() { echo "ERROR: $*" >&2; exit 1; }
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[[ "$version_build" =~ ^[0-9]+$ ]] || die "--version-build must be a number"

if [ $release -eq 1 ]; then
    [ $url_given -eq 1 ] || die "--release requires --update-url $PRODUCTION_URL"
    [[ "$update_url" != *heyvaluex* ]] || die "--release: update URL '$update_url' is the STAGING server (heyvaluex). Use --update-url $PRODUCTION_URL"
    [ "$update_url" = "$PRODUCTION_URL" ] || die "--release: update URL must be exactly '$PRODUCTION_URL' (got '$update_url')"
    [ "$version_build" -gt 0 ] || die "--release requires --version-build > 0"
    [ -z "$(git -C "$root" status --porcelain)" ] || die "--release: working tree of $root is not clean"
fi
[ -n "$update_url" ] || die "update URL is empty"

# version from VERSION.cmake (same 4 parts as the MSI ProductVersion)
ver_part() { sed -n "s/^set( *MIRALL_VERSION_$1 *\([0-9]*\)).*/\1/p" "$root/VERSION.cmake" | head -1; }
version="$(ver_part MAJOR).$(ver_part MINOR).$(ver_part PATCH).$version_build"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "could not read the version from VERSION.cmake ($version)"

if [ $release -eq 1 ]; then name="HeyCloud-$version-x86_64.AppImage"; kind=RELEASE
else name="HeyCloud-$version-TEST-x86_64.AppImage"; kind=TEST; fi
# naming rule, checked explicitly
if [ $release -eq 1 ]; then [[ "$name" != *-TEST* ]] || die "RELEASE artifact must not contain -TEST: $name"
else [[ "$name" == *-TEST* ]] || die "TEST artifact must contain -TEST: $name"; fi

echo ">> $kind build $version, update URL $update_url -> $name"
[ $dry_run -eq 1 ] && exit 0

# upstream script: names come from APPNAME/EXECUTABLE_NAME; EXTRA_CMAKE_ARGS is our one-line hook.
# CI variables are cleared so the upstream output name is predictable (<exe>-master-x86_64.AppImage).
env -u GITHUB_SHA -u DRONE_COMMIT -u GITHUB_OUTPUT -u PR_ID -u DRONE_PULL_REQUEST \
    APPNAME=HeyCloud EXECUTABLE_NAME=heycloud BUILDNR="$version_build" VERSION_SUFFIX="" \
    DESKTOP_CLIENT_ROOT="$root" EXTRA_CMAKE_ARGS="-DAPPLICATION_UPDATE_URL=$update_url" \
    bash "$root/admin/linux/build-appimage.sh"

built="$root/heycloud-master-x86_64.AppImage"
[ -f "$built" ] || die "upstream script produced no $built"

# update URL actually compiled in (the extracted AppDir is left in /app/squashfs-root by the upstream script)
mapfile -t baked < <(grep -a -o -h -E 'https?://updates\.[A-Za-z0-9.-]+(/[!-~]*)?' \
    /app/squashfs-root/usr/bin/heycloud /app/squashfs-root/usr/lib*/libheycloudsync.so* 2>/dev/null | sort -u)
[ ${#baked[@]} -eq 1 ] && [ "${baked[0]}" = "$update_url" ] || die "compiled update URL(s) '${baked[*]:-none}' != '$update_url'"

mv "$built" "$root/$name"
sha256sum "$root/$name"
echo ">> Done: $root/$name ($kind, update URL $update_url)"
