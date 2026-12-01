# shellcheck shell=bash
# HeyCloud macOS build helpers — shared settings and rules (sourced, not executed).
# macOS counterpart of scripts/update-url.ps1: update URLs, TEST/RELEASE naming, build numbers, version layout.
# bash 3.2 compatible (macOS /bin/bash).

HC_UPDATE_URL_PRODUCTION="https://updates.heyvalue.com/cloud/"
HC_UPDATE_URL_STAGING="https://updates.heyvaluex.com/cloud/"
HC_TEAM_ID="55XVMNHV6T"
HC_SIGN_APP="Developer ID Application: Konibit Technologies SRL (55XVMNHV6T)"
HC_SIGN_PKG="Developer ID Installer: Konibit Technologies SRL (55XVMNHV6T)"
HC_NOTARY_PROFILE="heycloud-notary"
HC_BUNDLE_ID="com.heyvalue.cloud.desktopclient"
HC_APP_NAME="HeyCloud"
HC_DATA_VOLUME="/Volumes/DATA"
HC_BUILD_BASE="$HC_DATA_VOLUME/heyvalue-build"
HC_RELEASES="$HOME/heyvalue/releases/macos"
HC_MIN_FREE_GB=20
HC_PY_ARM64="/opt/homebrew/opt/python@3.12/libexec/bin"
HC_PY_X86_64="/Library/Frameworks/Python.framework/Versions/3.12/bin"   # python.org universal2

hc_die()  { echo "ERROR: $*" >&2; exit 1; }
hc_info() { echo "== $*"; }

# Source tree per version (git worktrees, see CLAUDE.md "macOS").
hc_src_for_version() {
    case "$1" in
        35.0) echo "$HOME/heyvalue/heyvalue-desktop" ;;
        4.0)  echo "$HOME/heyvalue/desktop-4.0-macos" ;;
        3.17) echo "$HOME/heyvalue/desktop-3.17-macos" ;;
        *) hc_die "unknown version '$1' (35.0 | 4.0 | 3.17)" ;;
    esac
}
hc_root_for_version() { echo "$HC_BUILD_BASE/$1-macos"; }

# "35.0.3" from VERSION.cmake of a source tree
hc_marketing_version() {
    local f="$1/VERSION.cmake" ma mi pa
    ma=$(sed -n 's/^set(MIRALL_VERSION_MAJOR[[:space:]]*\([0-9]*\)).*/\1/p' "$f")
    mi=$(sed -n 's/^set(MIRALL_VERSION_MINOR[[:space:]]*\([0-9]*\)).*/\1/p' "$f")
    pa=$(sed -n 's/^set(MIRALL_VERSION_PATCH[[:space:]]*\([0-9]*\)).*/\1/p' "$f")
    [ -n "$ma" ] && [ -n "$mi" ] && [ -n "$pa" ] || hc_die "cannot read version from $f"
    echo "$ma.$mi.$pa"
}

# Build numbers: TEST 90+, RELEASE 1-89 (decided 2026-11-29, same as Windows/Linux).
hc_check_build_number() {   # <n> <release:0|1>
    case "$1" in ''|*[!0-9]*) hc_die "--build-number must be a positive integer" ;; esac
    if [ "$2" = 1 ]; then
        [ "$1" -ge 1 ] && [ "$1" -le 89 ] || hc_die "RELEASE build numbers are 1-89 (got $1)"
    else
        [ "$1" -ge 90 ] || hc_die "TEST build numbers are 90 and up (got $1)"
    fi
}

# Update URL rules: RELEASE = production exactly; TEST = anything except production (default staging).
hc_check_update_url() {     # <url> <release:0|1>
    case "$1" in */) ;; *) hc_die "update URL must end with '/' (the client does not follow redirects): $1" ;; esac
    if [ "$2" = 1 ]; then
        case "$1" in *heyvaluex*) hc_die "RELEASE build with a staging URL: $1" ;; esac
        [ "$1" = "$HC_UPDATE_URL_PRODUCTION" ] || hc_die "RELEASE requires --update-url $HC_UPDATE_URL_PRODUCTION exactly (got $1)"
    else
        [ "$1" != "$HC_UPDATE_URL_PRODUCTION" ] || hc_die "TEST builds must not use the production update URL (use --release)"
    fi
}

# Artifact naming: TEST has -TEST right before the architecture, RELEASE never contains -TEST.
hc_artifact_base() {        # <full version a.b.c.n> <release:0|1>
    if [ "$2" = 1 ]; then echo "$HC_APP_NAME-$1-universal"; else echo "$HC_APP_NAME-$1-TEST-universal"; fi
}
hc_tag_name() {             # <full version> <release:0|1>
    if [ "$2" = 1 ]; then echo "heycloud-$1-macos"; else echo "heycloud-$1-macos-test"; fi
}

hc_free_gb() { df -g "$HC_DATA_VOLUME" | awk 'NR==2 {print $4}'; }

# lipo -archs contains both slices?
hc_is_universal() {
    case "$(lipo -archs "$1" 2>/dev/null)" in *x86_64*arm64*|*arm64*x86_64*) return 0 ;; *) return 1 ;; esac
}
hc_is_macho() { file -b "$1" 2>/dev/null | grep -q '^Mach-O'; }

# The update URLs baked into a binary (sorted, unique)
hc_baked_update_urls() { strings -a "$1" | grep -o -E 'https://updates\.[a-z.]+/[!-~]*' | sort -u; }

# ---------------------------------------------------------------- load paths (build-pkg.sh step 3)
# Dependencies of a Mach-O (all slices), without its own install name (LC_ID_DYLIB).
hc_deps() {
    local f="$1" ids
    ids=$(otool -D -arch all "$f" 2>/dev/null | grep -v ':$' | sort -u)
    otool -L -arch all "$f" | awk '/^\t/ {print $1}' | sort -u | while IFS= read -r d; do
        printf '%s\n' "$ids" | grep -qxF "$d" || printf '%s\n' "$d"
    done
}

# Remove absolute LC_RPATHs (build-machine paths) per slice; set an absolute install name to @rpath/<name>.
hc_fix_load_paths() {   # <mach-o> <tmp dir>
    local f="$1" tmp="$2" changed=0 arch rp id
    mkdir -p "$tmp"; rm -f "$tmp"/slice.*
    for arch in $(lipo -archs "$f"); do
        lipo "$f" -thin "$arch" -output "$tmp/slice.$arch"
        for rp in $(otool -l "$tmp/slice.$arch" | awk '/cmd LC_RPATH/ {getline; getline; print $2}'); do
            case "$rp" in /*) install_name_tool -delete_rpath "$rp" "$tmp/slice.$arch" 2>/dev/null; changed=1 ;; esac
        done
        id=$(otool -D "$tmp/slice.$arch" | sed -n 2p)
        case "$id" in /usr/lib/*|/System/*) ;; /*) install_name_tool -id "@rpath/$(basename "$id")" "$tmp/slice.$arch" 2>/dev/null; changed=1 ;; esac
    done
    if [ "$changed" = 1 ]; then lipo -create "$tmp"/slice.* -output "$f"; echo "  fixed load paths: $f"; fi
    rm -f "$tmp"/slice.*
}

# Unused second copies: lib*.dylib in Contents/MacOS whose install name is in Contents/Frameworks (CMake install leftover,
# with unfixed build paths; app and cmd load the Frameworks copies). Removes the files and their symlinks.
hc_remove_duplicate_libs() {   # <app>
    local app="$1" f
    local id
    for f in "$app/Contents/MacOS/"lib*.dylib; do          # 1. regular files whose install name is in Frameworks
        [ -f "$f" ] && [ ! -L "$f" ] || continue
        id=$(otool -D "$f" | sed -n 2p)
        [ -n "$id" ] && [ -e "$app/Contents/Frameworks/$(basename "$id")" ] || continue
        rm -f "$f"; echo "  removed unused duplicate Contents/MacOS/$(basename "$f") (= Frameworks/$(basename "$id"))"
    done
    for f in "$app/Contents/MacOS/"lib*.dylib; do          # 2. symlinks left dangling by step 1
        [ -L "$f" ] && [ ! -e "$f" ] || continue
        rm -f "$f"; echo "  removed dangling symlink Contents/MacOS/$(basename "$f")"
    done
}

# Every dependency must be a system library or resolve inside the bundle. Prints problems; fails if any.
hc_check_load_paths() {   # <app>
    local app="$1" bad=0 f d rest
    while IFS= read -r -d '' f; do
        hc_is_macho "$f" || continue
        if otool -l -arch all "$f" | awk '/cmd LC_RPATH/ {getline; getline; print $2}' | grep -q '^/'; then
            echo "absolute rpath: ${f#$app/}"; bad=$((bad+1)); fi
        while IFS= read -r d; do
            case "$d" in
                /usr/lib/*|/System/*) ;;
                @loader_path/*) rest=${d#@loader_path/}; [ -e "$(dirname "$f")/$rest" ] || { echo "unresolved $d in ${f#$app/}"; bad=$((bad+1)); } ;;
                @executable_path/*) rest=${d#@executable_path/}; [ -e "$app/Contents/MacOS/$rest" ] || [ -e "$(dirname "$f")/$rest" ] \
                                        || { echo "unresolved $d in ${f#$app/}"; bad=$((bad+1)); } ;;
                @rpath/*) rest=${d#@rpath/}
                    [ -e "$app/Contents/Frameworks/$rest" ] || [ -e "$(dirname "$f")/$rest" ] || [ -e "$(dirname "$f")/../Frameworks/$rest" ] \
                        || { echo "unresolved $d in ${f#$app/}"; bad=$((bad+1)); } ;;
                *) echo "absolute dependency $d in ${f#$app/}"; bad=$((bad+1)) ;;
            esac
        done < <(hc_deps "$f")
    done < <(find "$app" -type f -print0)
    [ "$bad" -eq 0 ]
}
