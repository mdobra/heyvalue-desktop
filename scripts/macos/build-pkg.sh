#!/bin/bash
# HeyCloud macOS — Stage MD: universal, signed, notarized, stapled .pkg.
#
#   build-pkg.sh --version 35.0 --build-number 90 [-n]                                    TEST (staging URL)
#   build-pkg.sh --version 35.0 --build-number 2 --release \
#                --update-url https://updates.heyvalue.com/cloud/ [-n]                     RELEASE
#   options: --skip-build (TEST only: reuse the last pkg-arm64/pkg-x86_64 builds, must have this build number)
#            --sparkle-sign (run `sign_update --account heycloud` on the Sparkle archive; may show a keychain
#                            access dialog for Mircea's private key — otherwise the command is only printed)
#            --export (copy the artifacts to ~/heyvalue/releases/macos/<ver>[-TEST]/)
#            -n / --dry-run (all checks that only read, every other step printed instead of run)
#
# Steps: preflight → build arm64 + x86_64 (build-app.sh --pkg: MIRALL_VERSION_BUILD + APPLICATION_UPDATE_URL)
#   → check both apps → make-universal.sh (unsigned) → remove absolute LC_RPATHs → codesign inside-out with
#   per-component entitlements (--options runtime --timestamp, never --deep) → verify → packagesbuild →
#   productsign → notarytool submit --keychain-profile heycloud-notary --wait → stapler staple → verify the pkg
#   and the app inside it → Sparkle archive (.pkg.tbz) → SHA256SUMS + BUILD-INFO.txt → (TEST) local tag.
#
# Rules (CLAUDE.md "macOS"): TEST build numbers 90+, RELEASE 1-89; TEST = staging URL and -TEST in every name;
# RELEASE = clean tree + production URL exactly; nothing is ever overwritten; a number with a tag or an
# artifact is refused. Never prints or asks for passwords (notarization only via the keychain profile).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"

VERSION=""; BUILD_NUMBER=""; RELEASE=0; UPDATE_URL=""; SKIP_BUILD=0; SPARKLE_SIGN=0; EXPORT=0; DRY=0
while [ $# -gt 0 ]; do
    case "$1" in
        --version) VERSION="$2"; shift ;;
        --build-number) BUILD_NUMBER="$2"; shift ;;
        --release) RELEASE=1 ;;
        --update-url) UPDATE_URL="$2"; shift ;;
        --skip-build) SKIP_BUILD=1 ;;
        --sparkle-sign) SPARKLE_SIGN=1 ;;
        --export) EXPORT=1 ;;
        -n|--dry-run) DRY=1 ;;
        -h|--help) sed -n '2,23p' "$0"; exit 0 ;;
        *) hc_die "unknown option $1" ;;
    esac
    shift
done

# ---------------------------------------------------------------- preflight (read-only, also in dry-run)
[ -n "$VERSION" ] || hc_die "--version is required (35.0 | 4.0 | 3.17)"
[ -n "$BUILD_NUMBER" ] || hc_die "--build-number is required (TEST 90+, RELEASE 1-89)"
hc_check_build_number "$BUILD_NUMBER" "$RELEASE"
if [ -z "$UPDATE_URL" ]; then
    [ "$RELEASE" = 1 ] && hc_die "--release requires --update-url $HC_UPDATE_URL_PRODUCTION"
    UPDATE_URL="$HC_UPDATE_URL_STAGING"
fi
hc_check_update_url "$UPDATE_URL" "$RELEASE"
[ "$RELEASE" = 1 ] && [ "$SKIP_BUILD" = 1 ] && hc_die "--skip-build is not allowed for RELEASE builds"

SRC="$(hc_src_for_version "$VERSION")"
ROOT="$(hc_root_for_version "$VERSION")"
MV="$(hc_marketing_version "$SRC")"
FULL="$MV.$BUILD_NUMBER"
BASE="$(hc_artifact_base "$FULL" "$RELEASE")"
TAG="$(hc_tag_name "$FULL" "$RELEASE")"
[ "$RELEASE" = 1 ] && KIND=RELEASE || KIND=TEST
[ "$RELEASE" = 1 ] && OUTNAME="$FULL" || OUTNAME="$FULL-TEST"
PKGDIR="$ROOT/package/$OUTNAME"          # work dir: stage/, entitlements/, notarization logs, expand check
OUTDIR="$ROOT/out/$OUTNAME"              # final artifacts
EXPORTDIR="$HC_RELEASES/$OUTNAME"
APP="$HC_APP_NAME.app"
COMMIT="$(git -C "$SRC" rev-parse HEAD)"
DIRTY="$(git -C "$SRC" status --porcelain)"

hc_info "HeyCloud macOS pkg  $KIND  $FULL"
echo "source       $SRC  $COMMIT${DIRTY:+ (DIRTY)}"
echo "update URL   $UPDATE_URL"
echo "artifact     $OUTDIR/$BASE.pkg"
echo "work dir     $PKGDIR"
[ "$DRY" = 1 ] && echo "mode         DRY RUN - nothing is built, signed, packaged or notarized"

PROBLEMS=0
problem() { if [ "$DRY" = 1 ]; then echo "  would FAIL: $*"; PROBLEMS=$((PROBLEMS+1)); else hc_die "$*"; fi; }

[ "$RELEASE" = 1 ] && [ -n "$DIRTY" ] && problem "RELEASE needs a clean tree (git status not empty)"
[ "$RELEASE" = 0 ] && [ -n "$DIRTY" ] && echo "  note: TEST build from a dirty tree"
if [ "$RELEASE" = 1 ] && [ -z "$(git -C "$SRC" branch -r --contains "$COMMIT" 2>/dev/null)" ]; then
    problem "RELEASE commit $COMMIT is not on any remote branch (push first)"
fi
for t in "heycloud-$FULL-macos" "heycloud-$FULL-macos-test"; do
    [ -z "$(git -C "$SRC" tag -l "$t")" ] || problem "tag $t exists: build number $BUILD_NUMBER is used, take the next one"
done
for d in "$PKGDIR" "$OUTDIR" "$EXPORTDIR"; do
    [ ! -e "$d" ] || problem "$d exists: build number $BUILD_NUMBER is used, take the next one (never overwritten)"
done
[ -d "$HC_DATA_VOLUME" ] || problem "$HC_DATA_VOLUME is not mounted"
[ -d "$HC_DATA_VOLUME" ] && { [ "$(hc_free_gb)" -ge "$HC_MIN_FREE_GB" ] || problem "less than $HC_MIN_FREE_GB GB free on $HC_DATA_VOLUME"; }

PACKAGESBUILD="$(command -v packagesbuild || true)"; PACKAGESUTIL="$(command -v packagesutil || true)"
[ -n "$PACKAGESBUILD" ] || PACKAGESBUILD=/usr/local/bin/packagesbuild
[ -n "$PACKAGESUTIL" ] || PACKAGESUTIL=/usr/local/bin/packagesutil
[ -x "$PACKAGESBUILD" ] || problem "Packages (packagesbuild) is not installed: brew install --cask packages"
for tool in codesign productsign pkgutil spctl lipo otool install_name_tool plutil ditto; do
    command -v "$tool" >/dev/null || problem "$tool not found"
done
xcrun --find notarytool >/dev/null 2>&1 || problem "xcrun notarytool not found"
xcrun --find stapler >/dev/null 2>&1 || problem "xcrun stapler not found"
SIGN_UPDATE="$(ls -d /opt/homebrew/Caskroom/sparkle/*/bin/sign_update 2>/dev/null | tail -1 || true)"
[ "$SPARKLE_SIGN" = 1 ] && [ -z "$SIGN_UPDATE" ] && problem "Sparkle sign_update not found (brew cask sparkle)"
# identities: names only, no secrets
security find-identity -v -p codesigning 2>/dev/null | grep -qF "\"$HC_SIGN_APP\"" \
    || problem "code signing identity not in the keychain: $HC_SIGN_APP"
security find-identity -v 2>/dev/null | grep -qF "\"$HC_SIGN_PKG\"" \
    || problem "installer signing identity not in the keychain: $HC_SIGN_PKG"

if [ "$DRY" = 1 ]; then
    echo "preflight: $PROBLEMS problem(s) that would stop a real run"
fi

# ---------------------------------------------------------------- helpers
run() {   # run a command, or print it in dry-run
    if [ "$DRY" = 1 ]; then printf '[dry-run]'; printf ' %q' "$@"; echo; else "$@"; fi
}
step() { echo; hc_info "$*"; }

TARGET_ARM=macos-clang-arm64; TARGET_X86=macos-64-clang
ARM_APP="$ROOT/pkg-arm64/$TARGET_ARM/build/nextcloud-client/image-RelWithDebInfo-master/$APP"
X86_APP="$ROOT/pkg-x86_64/$TARGET_X86/build/nextcloud-client/image-RelWithDebInfo-master/$APP"
WORK_ARM="$ROOT/pkg-arm64/$TARGET_ARM/build/nextcloud-client/work/build"
STAGE="$PKGDIR/stage"
U_APP="$STAGE/$APP"

check_app() {   # <app> <label>: version, bundle ID, baked update URL
    local a="$1" v id urls
    v=$(plutil -extract CFBundleVersion raw "$a/Contents/Info.plist")
    id=$(plutil -extract CFBundleIdentifier raw "$a/Contents/Info.plist")
    [ "$v" = "$FULL" ] || hc_die "$2: CFBundleVersion $v, expected $FULL"
    [ "$id" = "$HC_BUNDLE_ID" ] || hc_die "$2: CFBundleIdentifier $id, expected $HC_BUNDLE_ID"
    urls=$(hc_baked_update_urls "$a/Contents/MacOS/$HC_APP_NAME")
    [ "$urls" = "$UPDATE_URL" ] || hc_die "$2: baked update URL(s) '$urls', expected exactly $UPDATE_URL"
    echo "$2: $id $v, update URL $urls, archs $(lipo -archs "$a/Contents/MacOS/$HC_APP_NAME")"
}

# ---------------------------------------------------------------- 1. build both architectures
step "1. build arm64 + x86_64 (non-dev, build $BUILD_NUMBER, $UPDATE_URL)"
if [ "$SKIP_BUILD" = 1 ]; then
    echo "skipped (--skip-build): reusing $ARM_APP and $X86_APP"
else
    for arch in arm64 x86_64; do
        if [ "$DRY" = 1 ]; then
            "$HERE/build-app.sh" --version "$VERSION" --arch "$arch" --pkg --label pkg \
                --build-number "$BUILD_NUMBER" --update-url "$UPDATE_URL" -n | grep '^\[dry-run\]'
        else
            "$HERE/build-app.sh" --version "$VERSION" --arch "$arch" --pkg --label pkg \
                --build-number "$BUILD_NUMBER" --update-url "$UPDATE_URL"
        fi
    done
fi

# ---------------------------------------------------------------- 2. check, merge
step "2. check both apps, make universal (unsigned)"
if [ "$DRY" = 1 ]; then
    echo "[dry-run] check CFBundleVersion = $FULL, CFBundleIdentifier = $HC_BUNDLE_ID, baked URL = $UPDATE_URL in both apps"
    echo "[dry-run] $HERE/make-universal.sh --x86 $X86_APP --arm $ARM_APP --out $STAGE --repo $SRC"
else
    check_app "$ARM_APP" arm64
    check_app "$X86_APP" x86_64
    mkdir -p "$PKGDIR"
    "$HERE/make-universal.sh" --x86 "$X86_APP" --arm "$ARM_APP" --out "$STAGE" --repo "$SRC"
    check_app "$U_APP" universal
fi

# ---------------------------------------------------------------- 3. load paths
step "3. load paths: drop unused duplicate libs, remove absolute LC_RPATHs, fix absolute install names"
if [ "$DRY" = 1 ]; then
    echo "[dry-run] remove Contents/MacOS/lib*.dylib that also exist in Contents/Frameworks (unused CMake-install copies)"
    echo "[dry-run] for every Mach-O, per slice: install_name_tool -delete_rpath </absolute/path>; absolute install name -> @rpath/<name>"
    echo "[dry-run] then fail unless every dependency is /usr/lib, /System or resolves inside $APP"
else
    hc_remove_duplicate_libs "$U_APP"
    while IFS= read -r -d '' f; do hc_is_macho "$f" && hc_fix_load_paths "$f" "$PKGDIR/slices"; done < <(find "$U_APP" -type f -print0)
    hc_check_load_paths "$U_APP" || hc_die "load path problems in $U_APP (see above)"
    echo "load paths ok: no absolute rpaths, all dependencies resolve inside the bundle or in the system"
fi

# ---------------------------------------------------------------- 4. entitlements
step "4. entitlements per component (CMake-generated, arm64 build)"
ENT="$PKGDIR/entitlements"
ENT_APP="$ENT/app.entitlements"; ENT_FS="$ENT/FinderSyncExt.entitlements"; ENT_BROKER="$ENT/FinderSyncBroker.entitlements"
if [ "$DRY" = 1 ]; then
    echo "[dry-run] copy $WORK_ARM/admin/osx/macosx.entitlements -> $ENT_APP"
    echo "[dry-run] copy $WORK_ARM/shell_integration/MacOSX/FinderSyncExt.entitlements -> $ENT_FS"
    echo "[dry-run] copy $WORK_ARM/shell_integration/MacOSX/FinderSyncBroker.entitlements -> $ENT_BROKER"
    echo "[dry-run] check: plutil -lint, no get-task-allow, app-sandbox true, app group $HC_TEAM_ID.$HC_BUNDLE_ID"
else
    mkdir -p "$ENT"
    cp "$WORK_ARM/admin/osx/macosx.entitlements" "$ENT_APP"
    cp "$WORK_ARM/shell_integration/MacOSX/FinderSyncExt.entitlements" "$ENT_FS"
    cp "$WORK_ARM/shell_integration/MacOSX/FinderSyncBroker.entitlements" "$ENT_BROKER"
    for e in "$ENT_APP" "$ENT_FS" "$ENT_BROKER"; do
        plutil -lint -s "$e" || hc_die "invalid plist $e"
        grep -q 'get-task-allow' "$e" && hc_die "$e contains get-task-allow (debug entitlement)"
        grep -q "<string>$HC_TEAM_ID.$HC_BUNDLE_ID</string>" "$e" || hc_die "$e: app group is not $HC_TEAM_ID.$HC_BUNDLE_ID"
        [ "$(plutil -extract com.apple.security.app-sandbox raw "$e")" = true ] || hc_die "$e: not sandboxed"
        echo "  ok: $(basename "$e")"
    done
    ls "$U_APP/Contents/PlugIns/"*.appex >/dev/null 2>&1 || hc_die "no app extension in the bundle"
    for x in "$U_APP/Contents/PlugIns/"*.appex; do
        [ "$(basename "$x")" = FinderSyncExt.appex ] || hc_die "unexpected extension $(basename "$x") (File Provider is OFF for $VERSION)"
    done
fi

# ---------------------------------------------------------------- 5. sign inside-out
step "5. codesign inside-out ($HC_SIGN_APP), --options runtime --timestamp, no --deep"
SIGN=(codesign --force --timestamp --options runtime --sign "$HC_SIGN_APP")
sign_with() {   # <path> <entitlements file | ->
    if [ "$2" = - ]; then run "${SIGN[@]}" --preserve-metadata=entitlements "$1"
    else run "${SIGN[@]}" --entitlements "$2" "$1"; fi
}
bundle_main_binary() {   # true if $1 is the main executable of the bundle it belongs to
    local f="$1" b exe
    case "$f" in
        */Contents/MacOS/*) b="${f%/Contents/MacOS/*}"
            exe=$(plutil -extract CFBundleExecutable raw "$b/Contents/Info.plist" 2>/dev/null || true)
            [ "$(basename "$f")" = "$exe" ] ;;
        *.framework/Versions/*/*) b="${f%/Versions/*}"; [ "$(basename "$f")" = "$(basename "$b" .framework)" ] ;;
        *) return 1 ;;
    esac
}
if [ "$DRY" = 1 ]; then
    echo "[dry-run] a) every Mach-O that is not a bundle's main executable (dylibs, Qt plugins, heycloudcmd,"
    echo "          Sparkle Autoupdate): ${SIGN[*]} --preserve-metadata=entitlements <file>"
    echo "[dry-run] b) nested bundles, deepest first:"
    echo "          Sparkle XPCServices/*.xpc, Sparkle Updater.app      --preserve-metadata=entitlements"
    echo "          Contents/Library/LoginItems/$HC_TEAM_ID.$HC_BUNDLE_ID.FinderSyncBroker.app  --entitlements $ENT_BROKER"
    echo "          Contents/PlugIns/FinderSyncExt.appex                --entitlements $ENT_FS"
    echo "          Contents/Frameworks/*.framework                     --preserve-metadata=entitlements"
    echo "[dry-run] c) ${SIGN[*]} --entitlements $ENT_APP $U_APP"
else
    # a) loose Mach-O files
    while IFS= read -r -d '' f; do
        hc_is_macho "$f" || continue
        bundle_main_binary "$f" && continue
        sign_with "$f" - >/dev/null
    done < <(find "$U_APP" -type f -print0)
    # b) nested bundles, deepest first
    find "$U_APP/Contents" -type d \( -name '*.framework' -o -name '*.appex' -o -name '*.app' -o -name '*.xpc' \) \
        | awk -F/ '{print NF"\t"$0}' | sort -rn | cut -f2- | while IFS= read -r b; do
            case "$b" in
                */Contents/Library/LoginItems/*.app)
                    id=$(plutil -extract CFBundleIdentifier raw "$b/Contents/Info.plist")
                    [ "$id" = "$(basename "$b" .app)" ] || hc_die "login item ID $id does not match its file name"
                    sign_with "$b" "$ENT_BROKER" ;;
                */Contents/PlugIns/FinderSyncExt.appex) sign_with "$b" "$ENT_FS" ;;
                *.appex) hc_die "no entitlements for $b" ;;
                *) sign_with "$b" - ;;
            esac
        done
    # c) the app
    sign_with "$U_APP" "$ENT_APP"
fi

# ---------------------------------------------------------------- 6. verify the signed app
step "6. verify the signed app"
verify_app() {   # <app>
    local a="$1" bad=0 f info
    codesign --verify --deep --strict --verbose=2 "$a" || hc_die "codesign --verify failed for $a"
    while IFS= read -r -d '' f; do
        hc_is_macho "$f" || continue
        hc_is_universal "$f" || { echo "not universal: ${f#$a/}"; bad=1; }
        info=$(codesign -dvv "$f" 2>&1 || true)
        echo "$info" | grep -q "^TeamIdentifier=$HC_TEAM_ID$" || { echo "team ID != $HC_TEAM_ID: ${f#$a/}"; bad=1; }
        echo "$info" | grep -q '^Timestamp=' || { echo "no secure timestamp: ${f#$a/}"; bad=1; }
        echo "$info" | grep -q 'flags=.*runtime' || { echo "no hardened runtime: ${f#$a/}"; bad=1; }
        echo "$info" | grep -qF "Authority=$HC_SIGN_APP" || { echo "not signed by $HC_SIGN_APP: ${f#$a/}"; bad=1; }
    done < <(find "$a" -type f -print0)
    codesign -d --entitlements - --xml "$a" 2>/dev/null | grep -q get-task-allow && { echo "get-task-allow on the app"; bad=1; }
    [ "$bad" = 0 ] || hc_die "signature checks failed for $a"
    check_app "$a" "signed app"
    echo "all Mach-O files: universal, team $HC_TEAM_ID, hardened runtime, timestamped"
}
if [ "$DRY" = 1 ]; then
    echo "[dry-run] codesign --verify --deep --strict --verbose=2 (verification only); per Mach-O: lipo x86_64+arm64,"
    echo "          TeamIdentifier=$HC_TEAM_ID, Timestamp, runtime flag, Authority=$HC_SIGN_APP; no get-task-allow;"
    echo "          CFBundleVersion=$FULL; baked update URL = $UPDATE_URL"
else
    verify_app "$U_APP"
fi

# ---------------------------------------------------------------- 7. pkg
step "7. packagesbuild + productsign ($HC_SIGN_PKG)"
PKGPROJ="$PKGDIR/$HC_APP_NAME.pkgproj"
UNSIGNED="$PKGDIR/build/$BASE.pkg"
SIGNED="$OUTDIR/$BASE.pkg"
run mkdir -p "$PKGDIR/build" "$OUTDIR"
run cp "$WORK_ARM/admin/osx/macosx.pkgproj" "$PKGPROJ"
run "$PACKAGESUTIL" --file "$PKGPROJ" set project name "$BASE"
if [ "$DRY" = 0 ]; then
    grep -q "<string>$FULL</string>" "$PKGPROJ" || hc_die "pkgproj version is not $FULL"
    grep -q "<string>$APP</string>" "$PKGPROJ" || hc_die "pkgproj payload is not $APP"
fi
# -F = reference folder for the payload (upstream Packaging.swift does the same with its product dir)
run "$PACKAGESBUILD" -v --build-folder "$PKGDIR/build" -F "$STAGE" "$PKGPROJ"
run productsign --timestamp --sign "$HC_SIGN_PKG" "$UNSIGNED" "$SIGNED"
if [ "$DRY" = 0 ]; then
    pkgutil --check-signature "$SIGNED" | tee "$PKGDIR/check-signature.txt"
    grep -qF "$HC_SIGN_PKG" "$PKGDIR/check-signature.txt" || hc_die "pkg not signed by $HC_SIGN_PKG"
    grep -q 'Signed with a trusted timestamp' "$PKGDIR/check-signature.txt" || hc_die "pkg has no trusted timestamp"
else
    echo "[dry-run] pkgutil --check-signature $SIGNED  (expect $HC_SIGN_PKG + trusted timestamp)"
fi

# ---------------------------------------------------------------- 8. notarize + staple
step "8. notarize ($HC_NOTARY_PROFILE) + staple"
if [ "$DRY" = 1 ]; then
    echo "[dry-run] xcrun notarytool submit $SIGNED --keychain-profile $HC_NOTARY_PROFILE --wait --output-format json > $PKGDIR/notary-submit.json"
    echo "[dry-run] require status Accepted; xcrun notarytool log <id> --keychain-profile $HC_NOTARY_PROFILE $PKGDIR/notary-log.json"
    echo "[dry-run] xcrun stapler staple $SIGNED && xcrun stapler validate $SIGNED"
else
    xcrun notarytool submit "$SIGNED" --keychain-profile "$HC_NOTARY_PROFILE" --wait --output-format json \
        > "$PKGDIR/notary-submit.json" || true
    NID=$(plutil -extract id raw "$PKGDIR/notary-submit.json" 2>/dev/null || true)
    NSTATUS=$(plutil -extract status raw "$PKGDIR/notary-submit.json" 2>/dev/null || true)
    echo "notarization id $NID: $NSTATUS"
    [ -n "$NID" ] && xcrun notarytool log "$NID" --keychain-profile "$HC_NOTARY_PROFILE" "$PKGDIR/notary-log.json" || true
    [ "$NSTATUS" = Accepted ] || hc_die "notarization not accepted ($NSTATUS), see $PKGDIR/notary-log.json"
    xcrun stapler staple "$SIGNED"
    xcrun stapler validate "$SIGNED"
fi

# ---------------------------------------------------------------- 9. verify the pkg and the app inside it
step "9. verify pkg (spctl, pkgutil) and the app inside it"
if [ "$DRY" = 1 ]; then
    echo "[dry-run] spctl -a -vv -t install $SIGNED  (expect accepted, source=Notarized Developer ID)"
    echo "[dry-run] pkgutil --expand-full $SIGNED $PKGDIR/expand; same checks as step 6 on the expanded app;"
    echo "          spctl -a -vv -t exec on the expanded app (expect Notarized Developer ID)"
else
    spctl -a -vv -t install "$SIGNED" 2>&1 | tee "$PKGDIR/spctl-pkg.txt"
    grep -q 'accepted' "$PKGDIR/spctl-pkg.txt" && grep -q 'Notarized Developer ID' "$PKGDIR/spctl-pkg.txt" \
        || hc_die "spctl does not accept the pkg as Notarized Developer ID"
    pkgutil --expand-full "$SIGNED" "$PKGDIR/expand"
    X_APP=$(find "$PKGDIR/expand" -type d -name "$APP" -path '*/Payload/*' | head -1)
    [ -n "$X_APP" ] || hc_die "no $APP in the pkg payload"
    verify_app "$X_APP"
    spctl -a -vv -t exec "$X_APP" 2>&1 | tee "$PKGDIR/spctl-app.txt"
    grep -q 'Notarized Developer ID' "$PKGDIR/spctl-app.txt" || hc_die "spctl: app inside the pkg is not Notarized Developer ID"
fi

# ---------------------------------------------------------------- 10. Sparkle archive, checksums, build info
step "10. Sparkle archive, SHA256SUMS, BUILD-INFO.txt"
TBZ="$OUTDIR/$BASE.pkg.tbz"
run tar -C "$OUTDIR" -cjf "$TBZ" "$BASE.pkg"
if [ "$SPARKLE_SIGN" = 1 ]; then
    echo "running sign_update (macOS may ask to allow access to the 'heycloud' Sparkle key in the keychain)"
    if [ "$DRY" = 1 ]; then run "$SIGN_UPDATE" --account heycloud "$TBZ"
    else "$SIGN_UPDATE" --account heycloud "$TBZ" | tee "$OUTDIR/$BASE.pkg.tbz.sparkle.txt"; fi
else
    echo "Sparkle signature (run by Mircea, prints sparkle:edSignature and length for the appcast):"
    echo "  $(ls -d /opt/homebrew/Caskroom/sparkle/*/bin 2>/dev/null | tail -1)/sign_update --account heycloud $TBZ"
fi
if [ "$DRY" = 0 ]; then
    (cd "$OUTDIR" && shasum -a 256 "$BASE.pkg" "$BASE.pkg.tbz" > SHA256SUMS.txt && cat SHA256SUMS.txt)
    {
        echo "HeyCloud $FULL macOS ($KIND build)"
        echo "Build kind   $KIND"
        echo "Update URL   $UPDATE_URL"
        echo "Commit       $COMMIT${DIRTY:+ (dirty tree)}"
        echo "Built        $(date '+%Y-%m-%d %H:%M:%S %z') on $(sw_vers -productName) $(sw_vers -productVersion), $(xcodebuild -version | head -1)"
        echo "Archs        $(lipo -archs "$U_APP/Contents/MacOS/$HC_APP_NAME")"
        echo "Code sign    $HC_SIGN_APP"
        echo "pkg sign     $HC_SIGN_PKG"
        echo "Notarization $(plutil -extract id raw "$PKGDIR/notary-submit.json") $(plutil -extract status raw "$PKGDIR/notary-submit.json"), stapled"
        echo "Files"
        sed 's/^/  /' "$OUTDIR/SHA256SUMS.txt"
    } > "$OUTDIR/BUILD-INFO.txt"
    cat "$OUTDIR/BUILD-INFO.txt"
else
    echo "[dry-run] shasum -a 256 -> $OUTDIR/SHA256SUMS.txt; BUILD-INFO.txt (kind, URL, commit, identities, notarization id)"
fi

# ---------------------------------------------------------------- 11. tag, export
step "11. tag and export"
if [ "$RELEASE" = 1 ]; then
    echo "RELEASE tag: create it only after the test checklist passed (ask Mircea before pushing):"
    echo "  git -C $SRC tag -a $TAG $COMMIT -m \"HeyCloud $FULL macOS release\""
else
    run git -C "$SRC" tag -a "$TAG" "$COMMIT" -m "HeyCloud $FULL macOS TEST build (not for distribution)"
    echo "(local tag only, never pushed)"
fi
if [ "$EXPORT" = 1 ]; then
    run mkdir -p "$EXPORTDIR"
    for f in "$BASE.pkg" "$BASE.pkg.tbz" SHA256SUMS.txt BUILD-INFO.txt; do
        run cp -n "$OUTDIR/$f" "$EXPORTDIR/$f"
    done
fi

echo
if [ "$DRY" = 1 ]; then
    hc_info "DRY RUN finished: $PROBLEMS problem(s) would stop a real run (see 'would FAIL' above)"
    [ "$PROBLEMS" = 0 ]
else
    hc_info "done: $SIGNED"
fi
