#!/bin/bash
# SPDX-FileCopyrightText: 2026 HeyValue
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Runs inside the build container on the extracted AppDir, just before admin/linux/build-appimage.sh repacks it
# (APPDIR_HOOK, set by scripts/linux/build-appimage.sh). Adds THIRD-PARTY-NOTICES.txt and fails the build when a
# shipped library is not covered by scripts/linux/components.json.
set -euo pipefail
APPDIR="$1"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
OUT="${HEYCLOUD_OUT:-/work/out}"
mkdir -p "$OUT"

# Inventory of every file in the AppDir (for review / diffing between builds)
( cd "$APPDIR" && find . -type f -o -type l | sed 's|^\./||' | LC_ALL=C sort ) > "$OUT/appdir-files.txt"

DOC="$APPDIR/usr/share/doc/heycloud"
mkdir -p "$DOC"
python3 -I "$HERE/make-notices.py" --appdir "$APPDIR" --repo "$REPO" \
    --version "${HEYCLOUD_VERSION:?}" --commit "${HEYCLOUD_COMMIT:?}" --out "$DOC/THIRD-PARTY-NOTICES.txt"
cp "$DOC/THIRD-PARTY-NOTICES.txt" "$OUT/THIRD-PARTY-NOTICES.txt"
# Next to the AppRun too, so it is visible right after --appimage-extract
cp "$DOC/THIRD-PARTY-NOTICES.txt" "$APPDIR/THIRD-PARTY-NOTICES.txt"
