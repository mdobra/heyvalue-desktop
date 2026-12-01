# HeyCloud macOS — test checklist

Two test machines; **never test on the build Mac (Mac mini M4)**, which holds real HeyValueCloud data and the official
Nextcloud client.

| Machine | Arch | Purpose |
|---|---|---|
| **INTEL** — old Intel Mac, freshly reinstalled, **macOS 15.8.1 Sequoia** | x86_64 native | x86_64 slice; the realistic legacy-user upgrade (3.4.2 ran natively there) |
| **VM** — macOS VM on the Mac mini (UTM or Tart) | arm64 | arm64 slice; Rosetta check of the x86_64 slice; fast resets via snapshots |

Record for every run: date, machine, macOS version (`sw_vers`), artifact name + SHA-256, result per step
(PASS / FAIL + screenshot), and attach the logs listed in §7. Results go to BRANDING.md "macOS" (tests section).

Test account: a dedicated test user on https://cloud.heyvalue.com with a small test folder (a few files, one
subfolder, one file > 10 MB, one file with non-ASCII name). Never use a production user's account.

---

## 0. Prepare the machines (once)

Minimum macOS for HeyCloud 35.0.3 is **13.0 Ventura** (`LSMinimumSystemVersion` 13.0 = Craft
`MacDeploymentTarget` 13.0; the FinderSync broker also needs SMAppService, macOS 13+).

Test matrix (decided 2026-12-02):

| Machine | Arch | macOS |
|---|---|---|
| INTEL | x86_64 (native) | 15.8.1 Sequoia |
| VM on the Mac mini | arm64 (+ x86_64 slice via Rosetta) | 26 (same major as the build Mac) |
| optional, later: VM | arm64 | 13 Ventura and/or 14 Sonoma (minimum supported versions) |

- [ ] INTEL: macOS 15.8.1 Sequoia, freshly reinstalled. Record `sw_vers` in every test report.
- [ ] VM: macOS 26 in UTM or Tart on the Mac mini; install Rosetta inside the VM
      (`softwareupdate --install-rosetta` — you run it, it's an admin action).
- [ ] Later, optional: a second VM with macOS 13 Ventura and/or 14 Sonoma for the minimum-version check
      (§1 smoke test + §3 clean install are enough there).
- [ ] Both: create a local admin user `tester`; Automatic updates off; Time Machine off.
- [ ] Both: snapshot / note **S0 = clean OS**. (INTEL: if no snapshots, keep a bootable backup or accept reinstall.)

### Transferring test builds without Gatekeeper trouble

Gatekeeper only checks files that carry the `com.apple.quarantine` attribute. That attribute is added by apps that
*download/receive* files: browsers, Mail, Messages, **AirDrop**. It is **not** added by `scp`/`rsync` over SSH,
by copying from a USB/external disk, or by a VM shared folder. So:

- [ ] Copy the zip with **one** of: `scp`/`rsync` (enable Remote Login on the test machine:
      System Settings → General → Sharing), a USB stick / external disk, or the UTM/Tart shared folder.
      **Not** AirDrop, mail, chat or a browser download.
- [ ] Check it: `shasum -a 256 <zip>` = the value from the build report; `xattr -l <zip>` shows no `com.apple.quarantine`.
- [ ] Unpack with `ditto -x -k <zip> ~/Applications/` (not by double-click: Archive Utility copies the zip's quarantine
      onto the app).
- [ ] Only if `xattr -l ~/Applications/<App>.app` still shows `com.apple.quarantine` (e.g. AirDrop was used anyway):
      remove it **on the test machine, for that one app only**:
      `xattr -dr com.apple.quarantine ~/Applications/<App>.app`. Never `spctl --master-disable` or similar global
      switches. Signed + notarized pkgs (Stage MD) need none of this.

## 1. Stage MA/MC — smoke test of the unsigned dev builds (ad-hoc signed, not a pkg)

Artifacts (`/Volumes/DATA/heyvalue-build/35.0-macos/universal/`):
`baseline/NextcloudDev-35.0.3-baseline-universal.zip` (unbranded v35.0.3) and
`branded/HeyCloudDev-35.0.3-branded-universal.zip` (HeyCloud, `--dev`). SHA-256 in BRANDING.md §17.4.

Limits of these test copies: ad-hoc signature **without entitlements**, so they run **unsandboxed**; app group,
container migration, Finder extension and login item are **not** representative. Those are tested with the signed
pkg (§3–§4). Baseline and the official Nextcloud share bundle ID `com.nextcloud.desktopclient`: don't install
the official client on the test machine before this step.

- [ ] Unpack per "Transferring test builds" above into `~/Applications` (not /Applications; no installer).
- [ ] `lipo -archs ~/Applications/<App>.app/Contents/MacOS/<App>` → `x86_64 arm64`.
- [ ] VM: start the app → Activity Monitor "Kind" = Apple. Quit, start again with
      `arch -x86_64 ~/Applications/<App>.app/Contents/MacOS/<App>` → Kind = Intel (Rosetta).
- [ ] INTEL: start the app → Kind = Intel, runs natively.
- [ ] Baseline (`NextcloudDev`): menu-bar icon; wizard opens with "Server address" (unbranded = expected).
- [ ] Branded (`HeyCloudDev`): HeyCloud icon in Dock/Finder/menu bar (orange, white hand); wizard has no server field,
      no "Sign up" / "Self-host", no "Nextcloud" text; login opens https://cloud.heyvalue.com; About = HeyCloudDev.
- [ ] Quit. Delete the app and `~/Library/Preferences/NextcloudDev` / `~/Library/Preferences/HeyCloudDev`,
      `~/Library/Containers/*nextcloud*` / `*heyvalue*` if created.
- [ ] Revert to S0.

## 2. Prepare the legacy state (snapshot S1)

- [ ] Install `HeyValueCloud-3.4.2-qt5.15.2-0git.pkg` (VM: needs Rosetta).
- [ ] Log in to the test account, sync to `~/HeyValueCloud`, wait until "All synced".
- [ ] Enable "Launch on system startup" in HeyValueCloud settings. Reboot → HeyValueCloud starts.
- [ ] Note: `pkgutil --pkgs | grep heyvalue`, `ls ~/Library/Preferences/HeyValueCloud`,
      `ls -la ~/HeyValueCloud` (journal `.sync_*.db` name), System Settings → General → Login Items (screenshot).
- [ ] Snapshot **S1 = 3.4.2 installed, logged in, synced, running**.

## 3. Clean install (from S0)

- [ ] Double-click `HeyCloud-<ver>-TEST-universal.pkg`. Installer: no Gatekeeper warning (signed + notarized builds
      only), title/texts/background say HeyCloud (no "Nextcloud"), install location /Applications.
- [ ] `spctl -a -vv -t install <pkg>` → accepted, source=Notarized Developer ID (Stage MD builds only).
- [ ] `/Applications/HeyCloud.app` exists; `spctl -a -vv /Applications/HeyCloud.app` → accepted.
- [ ] HeyCloud starts (or start it from Launchpad); menu-bar icon is the HeyCloud logo.
- [ ] Wizard: no free-text server field, no "Sign up" / "Self-host", no "Nextcloud" text; login opens the browser at
      https://cloud.heyvalue.com.
- [ ] Log in, choose the sync folder, files sync; Finder shows sync badges (FinderSync extension: System Settings →
      General → Login Items & Extensions → Finder → HeyCloud enabled).
- [ ] About dialog: HeyCloud, version 35.0.3.N, GPL/copyright notices present, no git revision (D7).
- [ ] Settings → "Launch on system startup" on → reboot → HeyCloud starts; Login Items shows "HeyCloud".
- [ ] Settings → update check: TEST build asks staging (log line with `https://updates.heyvaluex.com/cloud/?…`).
- [ ] Revert to S0.

## 4. Upgrade from HeyValueCloud 3.4.2 (from S1) — the main migration test

- [ ] With HeyValueCloud **running**, install the HeyCloud pkg.
- [ ] During install HeyValueCloud quits; after install `/Applications/HeyValueCloud.app` is gone;
      `pkgutil --pkgs | grep heyvaluecloud` → nothing; `pluginkit -m -i com.heyvaluecloud.desktopclient.FinderSyncExt` → nothing.
- [ ] **pkg scripts run user-scoped steps as the logged-in user, not root.** In `/var/log/install.log` (or
      Installer → Window → Installer Log) find the `HeyCloud legacy:` lines:
      `pluginkit -e ignore com.heyvaluecloud.desktopclient.FinderSyncExt for tester: rc …`, and
      `open -a /Applications/HeyCloud.app as tester (uid 501): rc 0`. A line naming `root` = FAIL.
- [ ] **HeyCloud started by the installer runs as the user:** right after the install, without starting anything
      by hand, `ps -o user,pid,command -ax | grep -i '[H]eyCloud.app'` → user `tester`, never `root`;
      the menu-bar icon is visible in tester's session.
- [ ] **Legacy Finder extension gone for the user:** as tester, `pluginkit -m -v -i com.heyvaluecloud.desktopclient.FinderSyncExt`
      → no output; System Settings → General → Login Items & Extensions → Finder: no "HeyValueCloud Extensions".
      (The 3.4.2 appex shipped without an executable, so it may never have been registered: record the
      `pluginkit -m` output from snapshot S1 *before* the install too.)
- [ ] **HeyCloud Finder extension registered for the user:** as tester,
      `pluginkit -m -v -i com.heyvalue.cloud.desktopclient.FinderSyncExt` → listed with `+` (elected);
      the install log shows `pluginkit -a succeeded` / `pluginkit -e use succeeded`; sync badges appear in Finder.
- [ ] Start HeyCloud (if it isn't already running): the HeyValueCloud account is imported (no new wizard), server https://cloud.heyvalue.com.
- [ ] Sync folder is `~/HeyValueCloud` (same path); HeyCloud asks once to re-approve the folder (sandbox) → approve.
- [ ] **No re-download:** the same `.sync_<hash>.db` is used (no new journal file), sync log shows no mass download,
      file modification dates unchanged (`ls -lT ~/HeyValueCloud` before/after).
- [ ] If asked: one browser re-login (keychain item of the old app not readable) — record whether it happened.
- [ ] Create / edit / delete a file on each side → synced both ways; no conflict files.
- [ ] `pgrep -fl -i heyvalue` → only HeyCloud processes, never `HeyValueCloud`.
- [ ] Reboot: only HeyCloud starts. Login Items: record whether a stale "HeyValueCloud" entry remains (known,
      harmless — it points to a deleted app).
- [ ] `~/Library/Preferences/HeyValueCloud` was moved into HeyCloud's container (record final paths).
- [ ] Revert to S1 and repeat with HeyValueCloud **not running** (quit before install).
- [ ] Revert to S1 and install **from the command line with nobody logged in at the GUI** (SSH:
      `sudo installer -pkg <pkg> -target /`, login window showing): install succeeds, install log says
      `no console user logged in` for both pluginkit and the HeyCloud start, and nothing runs as root afterwards.
      Then log in: HeyCloud migrates on first start (from Launchpad).

## 5. Side by side with the official Nextcloud client

- [ ] Install the official Nextcloud (latest) and log in to a different account / folder.
- [ ] Install HeyCloud: both apps run at the same time, two menu-bar icons, each with its own Finder badges,
      separate Login Items, separate config (`~/Library/Containers/com.heyvalue.cloud.desktopclient` vs Nextcloud's).
- [ ] Quit / uninstall one → the other keeps working.
- [ ] HeyCloud never offers to import the Nextcloud account.

## 6. Update (Sparkle) — Stage MD, TEST builds against staging

- [ ] Install TEST .90; staging serves an appcast offering TEST .91.
- [ ] "Check for updates" → HeyCloud shows the update to .91 → install → app restarts as .91, account and sync intact.
- [ ] With .91 installed: "up to date".
- [ ] Tamper test: serve .91 with a wrong `sparkle:edSignature` → Sparkle refuses the update.

## 7. Uninstall

- [ ] Quit HeyCloud, drag `/Applications/HeyCloud.app` to Trash (macOS has no pkg uninstaller; document this).
- [ ] Login item and Finder extension disappear; sync folder files remain.

## Logs to attach on any failure

- HeyCloud log: Settings → General → "Create debug archive" (or `~/Library/Containers/com.heyvalue.cloud.desktopclient/Data/Library/Logs/…`).
- Installer log: `/var/log/install.log` (Installer → Window → Installer Log → Save).
- `log show --last 30m --predicate 'process CONTAINS "HeyCloud" OR subsystem CONTAINS "heyvalue"' > heycloud-os.log`
- Screenshots of every dialog that is not expected.
