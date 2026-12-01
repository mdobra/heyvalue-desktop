#!/bin/sh

# SPDX-FileCopyrightText: 2021 Nextcloud GmbH and Nextcloud contributors
# SPDX-FileCopyrightText: 2014 ownCloud GmbH
# SPDX-License-Identifier: GPL-2.0-or-later

# kill the old version. see issue #2044
killall @APPLICATION_EXECUTABLE@
killall @APPLICATION_NAME@

# HeyCloud replaces the legacy product (decision D1): quit it, unregister its Finder extension, delete its bundle and
# forget its receipt, so the same folder is never synced by two clients. Its config folder
# (~/Library/Preferences/<legacy name>) is left alone here: container-migration.plist moves it into HeyCloud's
# sandbox container on HeyCloud's first launch, and the account migration imports it from there.
# NOTE: this file goes through configure_file() without @ONLY, so no dollar-brace shell variables below.
LEGACY_NAME="@APPLICATION_LEGACY_NAME@"
LEGACY_ID="@APPLICATION_LEGACY_REV_DOMAIN@"
LEGACY_APP="/Applications/$LEGACY_NAME.app"
LOG_PREFIX="@APPLICATION_NAME@ legacy:"

if [ -n "$LEGACY_NAME" ] && [ -n "$LEGACY_ID" ]; then
    killall "$LEGACY_NAME" 2>/dev/null && echo "$LOG_PREFIX quit $LEGACY_NAME"

    CONSOLE_USER=$(stat -f%Su /dev/console 2>/dev/null)
    CONSOLE_UID=$(id -u "$CONSOLE_USER" 2>/dev/null)
    # pluginkit registrations are per user: run it in the logged-in user's session, never as root.
    if [ -n "$CONSOLE_USER" ] && [ "$CONSOLE_USER" != "root" ] && [ -n "$CONSOLE_UID" ] && [ "$CONSOLE_UID" -ne 0 ]; then
        launchctl asuser "$CONSOLE_UID" sudo -u "$CONSOLE_USER" pluginkit -e ignore -i "$LEGACY_ID.FinderSyncExt"
        echo "$LOG_PREFIX pluginkit -e ignore $LEGACY_ID.FinderSyncExt for $CONSOLE_USER: rc $?"
        if [ -d "$LEGACY_APP/Contents/PlugIns/FinderSyncExt.appex" ]; then
            launchctl asuser "$CONSOLE_UID" sudo -u "$CONSOLE_USER" pluginkit -r "$LEGACY_APP/Contents/PlugIns/FinderSyncExt.appex"
            echo "$LOG_PREFIX pluginkit -r legacy FinderSyncExt for $CONSOLE_USER: rc $?"
        fi
        # remaining registration for the support log (empty = gone)
        launchctl asuser "$CONSOLE_UID" sudo -u "$CONSOLE_USER" pluginkit -m -v -i "$LEGACY_ID.FinderSyncExt"
    else
        echo "$LOG_PREFIX no console user logged in: legacy Finder extension registration not touched"
    fi

    if [ -d "$LEGACY_APP" ]; then
        BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$LEGACY_APP/Contents/Info.plist" 2>/dev/null)
        if [ "$BUNDLE_ID" = "$LEGACY_ID" ]; then
            rm -rf "$LEGACY_APP" && echo "$LOG_PREFIX removed $LEGACY_APP"
            # tell post_install to start @APPLICATION_NAME@, the legacy app's login item is gone with it
            [ -n "$INSTALLER_TEMP" ] && touch "$INSTALLER_TEMP/legacy-removed"
        else
            echo "$LOG_PREFIX $LEGACY_APP has bundle ID '$BUNDLE_ID', not $LEGACY_ID: left untouched"
        fi
    fi

    pkgutil --forget "$LEGACY_ID" >/dev/null 2>&1 && echo "$LOG_PREFIX forgot receipt $LEGACY_ID"
fi

exit 0
