#!/bin/bash
# HeyCloud - Linux AppImage (wrapper around upstream admin/linux/build-appimage.sh).
#
# Run INSIDE the upstream build container, from the repo root, e.g.
#   docker run --rm -v "$PWD":/src -w /src \
#     ghcr.io/nextcloud/continuous-integration-client-appimage-qt6:client-appimage-el9-6.11.2-5 \
#     bash scripts/build-appimage.sh --version-build 90
#
#   bash scripts/build-appimage.sh --version-build 90                      # TEST build 35.0.3.90, staging URL
#   bash scripts/build-appimage.sh --release --version-build 2 --update-url https://updates.heyvalue.com/cloud/
#   bash scripts/build-appimage.sh ... --dry-run                           # checks + output name only, no build
#
# Same rules as the Windows scripts (scripts/update-url.ps1):
#   - default update URL = staging https://updates.heyvaluex.com/cloud/ -> TEST build
#   - --release needs --update-url = exactly https://updates.heyvalue.com/cloud/ (fails on "heyvaluex"),
#     and a clean git tree
#   - --version-build is mandatory: TEST 90+ (35.0.3.90, .91, ...), RELEASE 1-89 (.2, .3, ...); a version that
#     already has a tag heycloud-<ver> or heycloud-<ver>-test is refused
#   - an existing AppImage is never replaced by one with a different SHA-256
#   - naming: TEST  -> HeyCloud-<ver>-TEST-x86_64.AppImage, RELEASE -> HeyCloud-<ver>-x86_64.AppImage (never -TEST)
#   - after the build the update URL compiled into heycloud / libheycloudsync must equal --update-url
# Output: <repo root>/<name>.AppImage. NOT YET RUN: the HeyCloud Linux build has never been built or tested.
set -euo pipefail

PRODUCTION_URL="https://updates.heyvalue.com/cloud/"
STAGING_URL="https://updates.heyvaluex.com/cloud/"

release=0; dry_run=0; version_build=""; update_url="$STAGING_URL"; url_given=0
FIRST_TEST_BUILD=90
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
[ -n "$version_build" ] || die "--version-build is required (TEST builds $FIRST_TEST_BUILD+, RELEASE builds 1-$((FIRST_TEST_BUILD - 1)))"
[[ "$version_build" =~ ^[0-9]+$ ]] || die "--version-build must be a number"
if [ $release -eq 1 ]; then
    { [ "$version_build" -ge 1 ] && [ "$version_build" -lt $FIRST_TEST_BUILD ]; } || die "RELEASE build number must be 1-$((FIRST_TEST_BUILD - 1)) (got $version_build)"
else
    [ "$version_build" -ge $FIRST_TEST_BUILD ] || die "TEST build number must be $FIRST_TEST_BUILD or higher (got $version_build)"
fi

if [ $release -eq 1 ]; then
    [ $url_given -eq 1 ] || die "--release requires --update-url $PRODUCTION_URL"
    [[ "$update_url" != *heyvaluex* ]] || die "--release: update URL '$update_url' is the STAGING server (heyvaluex). Use --update-url $PRODUCTION_URL"
    [ "$update_url" = "$PRODUCTION_URL" ] || die "--release: update URL must be exactly '$PRODUCTION_URL' (got '$update_url')"
    [ -z "$(git -C "$root" status --porcelain)" ] || die "--release: working tree of $root is not clean"
fi
[ -n "$update_url" ] || die "update URL is empty"

# version from VERSION.cmake (same 4 parts as the MSI ProductVersion)
ver_part() { sed -n "s/^set( *MIRALL_VERSION_$1 *\([0-9]*\)).*/\1/p" "$root/VERSION.cmake" | head -1; }
version="$(ver_part MAJOR).$(ver_part MINOR).$(ver_part PATCH).$version_build"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "could not read the version from VERSION.cmake ($version)"
used="$(git -C "$root" tag -l "heycloud-$version" "heycloud-$version-test")"
[ -z "$used" ] || die "version $version is already used (tag $(echo $used)) - pick the next build number"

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

if [ -f "$root/$name" ]; then
    old_sha="$(sha256sum "$root/$name" | cut -d" " -f1)"; new_sha="$(sha256sum "$built" | cut -d" " -f1)"
    [ "$old_sha" = "$new_sha" ] || die "refusing to overwrite $root/$name (existing SHA-256 $old_sha, new $new_sha; new build left at $built). Use the next build number."
    rm -f "$built"
else
    mv "$built" "$root/$name"
fi
sha256sum "$root/$name"
echo ">> Done: $root/$name ($kind, update URL $update_url)"
