#!/bin/bash
# HeyCloud macOS: build the client for ONE architecture with upstream's mac-crafter / KDE Craft.
#
#   build-app.sh --version 35.0 --arch arm64|x86_64 --dev [--label branded] [--app-name HeyCloud] [--src DIR] [-n]
#   build-app.sh --version 35.0 --arch arm64|x86_64 --pkg --build-number N --update-url URL [--label pkg] [-n]
#
# --dev  Stage MA/MC test build: `mac-crafter build --dev` (NEXTCLOUD_DEV, app <name>Dev.app). Never distributed.
# --pkg  Input for build-pkg.sh: non-dev build. mac-crafter is only used once to set up the Craft root; the client
#        is then built with the same CraftMaster command mac-crafter runs, plus
#        nextcloud-client.args = -DMIRALL_VERSION_BUILD=N -DAPPLICATION_UPDATE_URL=URL (mac-crafter cannot pass
#        CMake arguments). The client build dir is wiped first (full rebuild, like mac-crafter --full-rebuild).
#
# Build root: /Volumes/DATA/heyvalue-build/<version>-macos/<label>-<arch> (one Craft root per label + arch).
# The app ends up in <root>/<craft target>/build/nextcloud-client/image-RelWithDebInfo-master/<App>.app
# (mac-crafter's product/ copy is not used: in --dev mode it returns before copying).
# A watchdog stops the build when /Volumes/DATA has less than 20 GB free.
# x86_64 runs under Rosetta (arch -x86_64) with python.org Python 3.12 universal2 (absolute path, only on the
# build process's PATH; the default python3 is not touched).
# -n / --dry-run: print what would run, change nothing.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"

VERSION=""; ARCH=""; MODE=""; LABEL=""; APP_NAME="$HC_APP_NAME"; SRC=""; BUILD_NUMBER=""; UPDATE_URL=""; DRY=0
while [ $# -gt 0 ]; do
    case "$1" in
        --version) VERSION="$2"; shift ;;
        --arch) ARCH="$2"; shift ;;
        --dev) MODE=dev ;;
        --pkg) MODE=pkg ;;
        --label) LABEL="$2"; shift ;;
        --app-name) APP_NAME="$2"; shift ;;
        --src) SRC="$2"; shift ;;
        --build-number) BUILD_NUMBER="$2"; shift ;;
        --update-url) UPDATE_URL="$2"; shift ;;
        -n|--dry-run) DRY=1 ;;
        -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
        *) hc_die "unknown option $1" ;;
    esac
    shift
done
[ -n "$VERSION" ] || hc_die "--version is required"
case "$ARCH" in arm64|x86_64) ;; *) hc_die "--arch arm64|x86_64" ;; esac
[ -n "$MODE" ] || hc_die "--dev or --pkg is required"
[ -n "$SRC" ] || SRC="$(hc_src_for_version "$VERSION")"
[ -d "$SRC/admin/osx/mac-crafter" ] || hc_die "no mac-crafter in $SRC"
[ -n "$LABEL" ] || { [ "$MODE" = dev ] && LABEL=branded || LABEL=pkg; }
if [ "$MODE" = pkg ]; then
    [ -n "$BUILD_NUMBER" ] && [ -n "$UPDATE_URL" ] || hc_die "--pkg needs --build-number and --update-url"
    case "$BUILD_NUMBER" in ''|*[!0-9]*) hc_die "--build-number must be an integer" ;; esac
    case "$UPDATE_URL" in https://*/) ;; *) hc_die "--update-url must be https://…/ (trailing slash)" ;; esac
fi

ROOT="$(hc_root_for_version "$VERSION")"
BUILD="$ROOT/$LABEL-$ARCH"
LOGDIR="$ROOT/logs"
if [ "$ARCH" = arm64 ]; then PY_BIN="$HC_PY_ARM64"; RUN=(env); TARGET=macos-clang-arm64
else PY_BIN="$HC_PY_X86_64"; RUN=(arch -x86_64); TARGET=macos-64-clang; fi
[ -x "$PY_BIN/python3" ] || hc_die "missing $PY_BIN/python3"
[ "$MODE" = dev ] && APP_BUNDLE="${APP_NAME}Dev.app" || APP_BUNDLE="$APP_NAME.app"
IMAGE="$BUILD/$TARGET/build/nextcloud-client/image-RelWithDebInfo-master"
export PATH="$PY_BIN:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"   # this process tree only

MAC_CRAFTER=("${RUN[@]}" swift run --package-path "$SRC/admin/osx/mac-crafter" --scratch-path "$ROOT/mac-crafter-swift-$ARCH"
    mac-crafter build "$SRC" --build-path "$BUILD" --product-path "$BUILD/product" --arch "$ARCH"
    --app-name "$APP_NAME" --kde-blueprints-git-ref "stable-$VERSION"
    --client-blueprints-git-url https://github.com/mdobra/heyvalue-craft-blueprints.git
    --client-blueprints-git-ref "heyvalue/stable-$VERSION")
[ "$MODE" = dev ] && MAC_CRAFTER+=(--dev)

CRAFT=("${RUN[@]}" python3 "$BUILD/craftmaster/CraftMaster.py" --config "$SRC/craftmaster.ini" --target "$TARGET" -c
    --buildtype RelWithDebInfo -i
    --options "nextcloud-client.srcDir=$SRC"
    --options "nextcloud-client.osxArchs=$ARCH"
    --options "nextcloud-client.buildTests=False"
    --options "nextcloud-client.buildMacOSBundle=True"
    --options "nextcloud-client.buildFileProviderModule=False"
    --options "nextcloud-client.devMode=False"
    --options "nextcloud-client.sparkleLibPath=$BUILD/Sparkle.framework"
    --options "nextcloud-client.args=-DMIRALL_VERSION_BUILD=$BUILD_NUMBER -DAPPLICATION_UPDATE_URL=$UPDATE_URL"
    nextcloud-client)

hc_info "build-app $MODE $ARCH  version $VERSION  label $LABEL"
echo "source   $SRC ($(git -C "$SRC" describe --tags --always --dirty))"
echo "build    $BUILD"
echo "app      $IMAGE/$APP_BUNDLE"
echo "python   $("${RUN[@]}" "$PY_BIN/python3" -c 'import platform,sys;print(sys.version.split()[0], platform.machine())')"
echo "free     $(hc_free_gb) GB on $HC_DATA_VOLUME"
[ "$(hc_free_gb)" -ge "$HC_MIN_FREE_GB" ] || hc_die "less than $HC_MIN_FREE_GB GB free on $HC_DATA_VOLUME"

NEED_SETUP=0
[ -f "$BUILD/$TARGET/etc/craftmaster_setup" ] && [ -d "$BUILD/Sparkle.framework" ] || NEED_SETUP=1

if [ "$DRY" = 1 ]; then
    if [ "$MODE" = dev ]; then
        echo "[dry-run] ${MAC_CRAFTER[*]}"
    else
        [ "$NEED_SETUP" = 1 ] && echo "[dry-run] (Craft root not set up yet) ${MAC_CRAFTER[*]}"
        echo "[dry-run] rm -rf $BUILD/$TARGET/build/nextcloud-client"
        echo "[dry-run] ${CRAFT[*]}"
    fi
    exit 0
fi

mkdir -p "$BUILD" "$LOGDIR"
LOG="$LOGDIR/build-app-$LABEL-$ARCH-$(date +%Y%m%d-%H%M%S).log"
echo "log      $LOG"

# run "$@" in its own process group with the disk watchdog
run_watched() {
    set -m
    ( "$@" ) >>"$LOG" 2>&1 &
    local pid=$! f
    while kill -0 "$pid" 2>/dev/null; do
        f=$(hc_free_gb)
        if [ "$f" -lt "$HC_MIN_FREE_GB" ]; then
            echo "== WATCHDOG: only $f GB free on $HC_DATA_VOLUME - stopping build $(date)" | tee -a "$LOG"
            kill -TERM -- -"$pid" 2>/dev/null; sleep 20; kill -KILL -- -"$pid" 2>/dev/null
            exit 4
        fi
        sleep 30
    done
    wait "$pid"
}

{ echo "== build-app $MODE $ARCH $(date)"; echo "source $SRC $(git -C "$SRC" rev-parse HEAD)"; } >>"$LOG"
if [ "$MODE" = dev ] || [ "$NEED_SETUP" = 1 ]; then
    echo "${MAC_CRAFTER[*]}" >>"$LOG"
    run_watched "${MAC_CRAFTER[@]}" || hc_die "mac-crafter failed (rc $?), see $LOG"
fi
if [ "$MODE" = pkg ]; then
    rm -rf "$BUILD/$TARGET/build/nextcloud-client"
    echo "${CRAFT[*]}" >>"$LOG"
    run_watched "${CRAFT[@]}" || hc_die "Craft client build failed (rc $?), see $LOG"
fi

[ -d "$IMAGE/$APP_BUNDLE" ] || hc_die "no $IMAGE/$APP_BUNDLE after the build, see $LOG"
{
  echo "== done $(date)  free $(hc_free_gb) GB"
  du -sh "$BUILD" "$IMAGE/$APP_BUNDLE"
  plutil -p "$IMAGE/$APP_BUNDLE/Contents/Info.plist" | grep -E '"CFBundleIdentifier"|"CFBundleVersion"'
  lipo -archs "$IMAGE/$APP_BUNDLE/Contents/MacOS/${APP_BUNDLE%.app}"
} | tee -a "$LOG"
