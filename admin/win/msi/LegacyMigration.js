/*
 * SPDX-FileCopyrightText: 2026 HeyValue
 * SPDX-License-Identifier: GPL-2.0-or-later
 *
 * HeyCloud MSI custom action (immediate, runs as the installing user after InstallFinalize):
 * when replacing the legacy client, move its autostart entry
 *   HKCU\Software\Microsoft\Windows\CurrentVersion\Run\<MIGRATE_AUTOSTART_FROM>
 * to <MIGRATE_AUTOSTART_TO> = <MIGRATE_AUTOSTART_EXE> (same format as Utility::setLaunchOnStartup).
 * Only runs when the legacy autostart value exists (condition LEGACYAUTOSTART in Nextcloud.wxs).
 */

var runKey = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run\\";

// writes a message to the MSI log (msiMessageTypeInfo)
function logInfo(message) {
    var record = Session.Installer.CreateRecord(0);
    record.StringData(0) = "MigrateLegacyAutostart: " + message;
    Session.Message(0x04000000, record);
}

function MigrateLegacyAutostart() {
    var from = Session.Property("MIGRATE_AUTOSTART_FROM");
    var to = Session.Property("MIGRATE_AUTOSTART_TO");
    var exe = Session.Property("MIGRATE_AUTOSTART_EXE");
    if (!from || !to || !exe) {
        logInfo("missing properties, nothing to do");
        return 1; // msiDoActionStatusSuccess
    }

    var shell = new ActiveXObject("WScript.Shell");
    try {
        shell.RegWrite(runKey + to, exe, "REG_SZ");
        logInfo("set " + runKey + to + " = " + exe);
    } catch (e) {
        logInfo("could not write " + runKey + to + ": " + e.message);
    }
    try {
        shell.RegDelete(runKey + from);
        logInfo("removed " + runKey + from);
    } catch (e) {
        logInfo("could not remove " + runKey + from + ": " + e.message);
    }
    return 1;
}
