#!/bin/bash
# HeyCloud macOS: merge an x86_64 and an arm64 .app into one universal .app with upstream's
# admin/osx/make_universal.py, then check that EVERY Mach-O file has both slices.
#
#   make-universal.sh --x86 <x86_64 .app> --arm <arm64 .app> --out <dir> [--repo <src>] [--adhoc] [--zip <name.zip>]
#
# make_universal.py copies the arm64 app and lipo-merges each Mach-O. It only *prints* "Could not merge" and
# continues; we accept that only where the copied file is already universal (Sparkle.framework ships
# x86_64+arm64, lipo refuses "same architectures"). Any other failure, or any single-arch Mach-O, stops here.
# The merge invalidates signatures: the result is UNSIGNED. build-pkg.sh signs it (Developer ID, inside-out).
# --adhoc re-signs ad-hoc inside-out for TEST COPIES ONLY (VM / Intel Mac), never for a pkg.
# Refuses to overwrite an existing <out>/<App>.app.
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
. "$HERE/lib.sh"

X86=""; ARM=""; OUT=""; REPO="$(cd "$HERE/../.." && pwd)"; ADHOC=0; ZIP=""
while [ $# -gt 0 ]; do
    case "$1" in
        --x86) X86="$2"; shift ;;
        --arm) ARM="$2"; shift ;;
        --out) OUT="$2"; shift ;;
        --repo) REPO="$2"; shift ;;
        --adhoc) ADHOC=1 ;;
        --zip) ZIP="$2"; shift ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) hc_die "unknown option $1" ;;
    esac
    shift
done
[ -d "$X86" ] && [ -d "$ARM" ] && [ -n "$OUT" ] || hc_die "--x86, --arm (existing .app) and --out are required"
APP="$(basename "$ARM")"
[ "$(basename "$X86")" = "$APP" ] || hc_die "app names differ: $(basename "$X86") vs $APP"
[ ! -e "$OUT/$APP" ] || hc_die "$OUT/$APP exists - refusing to overwrite"
mkdir -p "$OUT"
PY="$HC_PY_ARM64/python3"

hc_info "make_universal: $X86 + $ARM -> $OUT"
"$PY" -I "$REPO/admin/osx/make_universal.py" "$X86" "$ARM" "$OUT" > "$OUT/make_universal.log" 2>&1
echo "merged files: $(grep -c 'Going to merge' "$OUT/make_universal.log")"
FAIL=0
while IFS= read -r line; do
    t=${line##* into }; t=${t%!}
    if hc_is_universal "$t"; then echo "already universal (ok): ${t#$OUT/}"
    else echo "MERGE FAILURE: $(lipo -archs "$t" 2>/dev/null) ${t#$OUT/}"; FAIL=1; fi
done < <(grep 'Could not merge' "$OUT/make_universal.log" || true)
[ "$FAIL" -eq 0 ] || hc_die "make_universal failed"

BAD=0; N=0
while IFS= read -r -d '' f; do
    hc_is_macho "$f" || continue
    N=$((N+1))
    hc_is_universal "$f" || { echo "NOT UNIVERSAL: $(lipo -archs "$f" 2>/dev/null)  ${f#$OUT/}"; BAD=$((BAD+1)); }
done < <(find "$OUT/$APP" -type f -print0)
echo "Mach-O files: $N, not universal: $BAD"
[ "$BAD" -eq 0 ] || hc_die "single-architecture Mach-O files in $OUT/$APP"

diff <(cd "$X86" && find . | sort) <(cd "$ARM" && find . | sort) | grep '^[<>]' > "$OUT/tree-diff.txt" || true
echo "tree differences x86_64 vs arm64: $(wc -l < "$OUT/tree-diff.txt" | tr -d ' ') (see $OUT/tree-diff.txt)"
[ -s "$OUT/tree-diff.txt" ] && hc_die "x86_64 and arm64 bundles differ (files only in one of them)"

if [ "$ADHOC" = 1 ]; then
    hc_info "ad-hoc signing (test copy only), inside-out, no --deep"
    while IFS= read -r -d '' f; do
        hc_is_macho "$f" && codesign --force --sign - --timestamp=none "$f" >/dev/null
    done < <(find "$OUT/$APP" -type f -print0)
    find "$OUT/$APP/Contents" -type d \( -name '*.framework' -o -name '*.appex' -o -name '*.app' -o -name '*.xpc' \) \
        | awk -F/ '{print NF"\t"$0}' | sort -rn | cut -f2- | while IFS= read -r b; do
            codesign --force --sign - --timestamp=none "$b" >/dev/null
        done
    codesign --force --sign - --timestamp=none "$OUT/$APP"
    codesign --verify --deep --strict "$OUT/$APP" && echo "codesign verify (ad-hoc): OK"
fi

if [ -n "$ZIP" ]; then
    [ ! -e "$OUT/$ZIP" ] || hc_die "$OUT/$ZIP exists - refusing to overwrite"
    (cd "$OUT" && ditto -c -k --keepParent "$APP" "$ZIP" && shasum -a 256 "$ZIP")
fi
du -sh "$OUT/$APP"
