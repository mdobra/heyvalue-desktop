# HeyCloud branding — inventory and plan (v35.0.3, branch heyvalue/35.0)

Status: **Stage C in progress on 35.0** (2026-11-26) — see §11 for what is applied, tested and still open.
Sections 1–7 are the Stage B inventory (upstream line numbers).
Brand values: see the "Brand" section of CLAUDE.md. Paths are relative to the repo root; line numbers are v35.0.3.

Contents
1. Summary and recommended approach
2. Where branding is defined (inventory)
3. Server URL enforcement and the setup wizard
4. Updater
5. Windows identity (GUIDs, registry, side-by-side)
6. Installer
7. Legacy HeyValueCloud 3.4.2 (7.1 source changes, 7.2 what to reuse)
8. Decisions (D1–D8)
9. Stage C change list (planned)
10. TODO / open items
11. Stage C status (35.0)
12. Stage D — installer (35.0)
13. TEST build 35.0.3.1
14. TEST build 35.0.3.90
15. Linux AppImage (branch heyvalue/35.0-linux, Stage L)
16. RELEASE 35.0.3.2
17. macOS (branch heyvalue/35.0-macos, stages MA–ME)

---

## 1. Summary and recommended approach

- **No OEM theme dir.** `OEM_THEME_DIR` exists only in two commented lines (`NEXTCLOUD.cmake:102-103`).
  `NEXTCLOUD.cmake` is included unconditionally (`CMakeLists.txt:30`) and `theme_dir` is hard-wired to
  `${CMAKE_SOURCE_DIR}/theme` (`src/gui/CMakeLists.txt:36`). A custom `THEME_CLASS` is possible but its sources
  would still have to be added to `src/libsync/CMakeLists.txt`.
  → **Recommendation: brand in place** — edit `NEXTCLOUD.cmake`, add/replace files in `theme/` and `admin/win/`,
  each in a small `brand:` commit so they cherry-pick cleanly to 4.0 / 3.17.
- **Most values can be set in NEXTCLOUD.cmake.** CMake minimum is 3.16 (policy CMP0077 NEW), so a plain `set()` in
  NEXTCLOUD.cmake also pre-sets the `option()`s declared later in `CMakeLists.txt:62-68`
  (`WIZARD_HIDE_*`, `DISABLE_ACCOUNT_MIGRATION`, …). To verify in Stage C via CMakeCache.
- **A few identifiers live outside the allowed files** (top-level `CMakeLists.txt`, `src/gui`, `src/libsync`).
  They matter for side-by-side with the official client and for the "only cloud.heyvalue.com" rule — see §8 D3/D4.

## 2. Where branding is defined (inventory)

### 2.1 NEXTCLOUD.cmake (main branding file)

| Variable | Line | Upstream value | HeyCloud value | `-D` overridable? |
|---|---|---|---|---|
| APPLICATION_NAME | 8 / 13 | NextcloudDev / Nextcloud | HeyCloudDev / **HeyCloud** | no (plain set) |
| APPLICATION_SHORTNAME | 9 / 14 | NextcloudDev / Nextcloud | HeyCloudDev / **HeyCloud** | no |
| APPLICATION_EXECUTABLE | 10 / 15 | nextclouddev / nextcloud | heyclouddev / **heycloud** | no |
| APPLICATION_ICON_NAME | 11 / 16 | Nextcloud | **HeyCloud** | no |
| APPLICATION_CONFIG_NAME | 19 | = EXECUTABLE | (unchanged: heycloud) | no |
| APPLICATION_DOMAIN | 20 | nextcloud.com | **heyvalue.com** | no |
| APPLICATION_VENDOR | 21 | Nextcloud GmbH | **HeyValue** | no |
| APPLICATION_UPDATE_URL | 22 | https://updates.nextcloud.org/client/ | **https://updates.heyvaluex.com/cloud/** = staging (cache; `-UpdateUrl`; releases `-Release -UpdateUrl https://updates.heyvalue.com/cloud/`, see §4) | yes |
| APPLICATION_HELP_URL | 23 | "" → falls back to docs.nextcloud.com (`theme.cpp:493-500`) | **https://help.heyvalue.com/cloud/** | yes |
| APPLICATION_SERVER_URL | 82 | "" | **https://cloud.heyvalue.com** | yes |
| APPLICATION_SERVER_URL_ENFORCE | 83 | ON | ON (keep) | no |
| APPLICATION_REV_DOMAIN | 84 | com.nextcloud.desktopclient | **com.heyvalue.cloud.desktopclient** (legacy: com.heyvaluecloud.desktopclient, D8) | no |
| APPLICATION_REV_DOMAIN_DBUS | 85 | desktopclient.nextcloud.com | desktopclient.cloud.heyvalue.com | no |
| DEVELOPMENT_TEAM | 86 | NKUJUXUJ3B (Apple) | n/a on Windows; clear/TODO for macOS | yes |
| APPLICATION_VIRTUALFILE_SUFFIX | 87 | nextcloud | **heycloud** | yes |
| LINUX_PACKAGE_SHORTNAME | 91 | nextcloud | heycloud | no |
| THEME_CLASS | 97 | NextcloudTheme | keep (edit nextcloudtheme.cpp only if needed, §3) | no |
| WIN_SETUP_BITMAP_PATH | 98 | admin/win/nsi | keep (NSIS legacy, unused) | no |
| BUILD_UPDATER | 106 | ON | ON | yes |
| WITH_PROVIDERS | 108 | ON | unused in v35 src (no effect) | yes |
| NEXTCLOUD_BACKGROUND_COLOR | 120 | #0082c9 | **#FE6540** | yes |
| APPLICATION_WIZARD_HEADER_BACKGROUND_COLOR | 121 | = background color | #FE6540 | yes |
| APPLICATION_WIZARD_HEADER_TITLE_COLOR | 122 | #ffffff | #ffffff | yes |
| Windows GUIDs + WIN_MSI_UPGRADE_CODE | 130-140 | Nextcloud GUIDs | new or legacy, see §5 / §8 D1 | no |

Options declared in top-level `CMakeLists.txt` that we will set from NEXTCLOUD.cmake:

| Option | Line | Default | HeyCloud |
|---|---|---|---|
| WIZARD_HIDE_SIGNUP_BUTTON | 65 | OFF | **ON** (or set APPLICATION_SIGNUP_URL, §8 D5) |
| WIZARD_HIDE_SELF_HOST_BUTTON | 64 | OFF | **ON** (Self-host URL is hard-coded to docs.nextcloud.com) |
| APPLICATION_SIGNUP_URL | 66-68 | "" → https://nextcloud.com/sign-up/?flow=V3 (`theme.cpp:639-658`) | HeyValue URL if Sign up is kept |
| DISABLE_ACCOUNT_MIGRATION | 63 | OFF | **ON** — otherwise a branded build imports the official Nextcloud client's accounts (`src/libsync/settings/migration.cpp:21,156-160`) |
| APPLICATION_DISPLAY_LEGACY_IMPORT_DIALOG | 62 | ON | follows D1 |

Version / channel (`VERSION.cmake:36-42`): `MIRALL_VERSION_SUFFIX` defaults to **"daily"** → the About dialog shows
"35.0.3daily". Release builds should pass `-DMIRALL_VERSION_SUFFIX=` (empty) and a `MIRALL_VERSION_BUILD` number
(scripts/build.ps1 / package.ps1, Stage C/D).

### 2.2 Hard-coded identifiers outside NEXTCLOUD.cmake

| What | Where | Value | Why it matters |
|---|---|---|---|
| URL scheme | `CMakeLists.txt:50` | `nc` | MSI registers `HKLM\Software\Classes\nc` (`admin/win/msi/Nextcloud.wxs:192-203`, ForceDeleteOnUninstall). Both clients fight over `nc://`; uninstalling one breaks the other. → `heycloud` |
| CfApi shell-ext AppID | `CMakeLists.txt:38` | {E314A650-DCA4-416E-974E-18EA37C213EA} | shared HKCU AppID; either client's uninstall deletes it |
| CfApi custom state handler CLSID | `CMakeLists.txt:41` | 1E62D59A-6EA4-476C-B707-4A32E88ED822 | registered per user → last client started wins |
| CfApi thumbnail handler CLSID | `CMakeLists.txt:45` | 6FF9B5B6-389F-444A-9FDD-A286C36EA079 | same |
| Sidebar cleanup | `src/gui/navigationpanehelper.h:34`, `.cpp:71` | `unbrandedApplicationName = "Nextcloud"` | **HeyCloud would delete the official Nextcloud client's Explorer sidebar entries** |
| Server field placeholder | `src/libsync/nextcloudtheme.cpp:28-31` | https://try.nextcloud.com | visible if the field is editable; irrelevant when enforced (field shows our URL) |
| Self-host guide URL | `src/gui/wizard/accountwizardcontroller.cpp:1018-1021` | docs.nextcloud.com | avoided by hiding the button |
| Folder display name | `src/common/utility_win.cpp:191` | "Nextcloud" prefix | cosmetic/behaviour for Nextcloud-named folders only |
| About: commit link | `src/libsync/theme.cpp:664-665` | github.com/nextcloud/desktop/commit/ | points at upstream commits; acceptable (GPL source) |
| Legal notice | `src/gui/legalnotice.cpp:47-50` | © Nextcloud GmbH / ownCloud GmbH | **keep** (copyright notice, GPL) |
| Shell-ext DLL version resources | `src/libsync/vfs/cfapi/shellext/CfApiShellIntegration.rc:37-42`; UTF-16 `shell_integration/windows/NCContextMenu/NCContextMenu.rc:70-76`, `NCOverlays/NCOverlay.rc:83-88`, `NCUtil/NCUtil.rc:70-75` | "Nextcloud GmbH", "Nextcloud shell extension" | visible in file Properties → Details |
| e2ee CSR | `src/libsync/clientsideencryption.cpp:1983` | O=Nextcloud | not user-visible; leave |
| Wizard button colours | `theme/Style/Style.qml:35-37,44-45` | #0076b5, #2b659a, #245783 … | hard-coded blues on the wizard's primary button / radio accents → HeyCloud orange shades |

### 2.3 Icons and images (theme/)

Generated at build time from SVG by Inkscape (`cmake/modules/GenerateIconsUtils.cmake:8-60`). PNGs are written
**into the source tree** next to the SVG and are **skipped if they already exist** (`:41-43`); they are git-ignored
(`.gitignore:191-195`). → After replacing SVGs, delete stale generated PNGs (or use `-Clean` plus a source clean step).

| File (APPLICATION_ICON_NAME = HeyCloud) | Used for | Source in branding/ |
|---|---|---|
| `theme/colored/HeyCloud-icon.svg` | app icon, rendered 16…1024 → `HeyCloud.ico` + .rc (`src/gui/CMakeLists.txt:551-577`); tray (colored); `Theme::applicationIcon()` (`theme.cpp:285`); MSI ARP icon | logo-square.svg |
| `theme/colored/HeyCloud-w10startmenu.svg` | Start menu tile 70/150 px (`src/gui/CMakeLists.txt:546-548`) | logo-square.svg (maybe on #eb6130 background) |
| `theme/colored/icons/HeyCloud-icon-win-folder.svg` | optional folder icon (IDI_ICON2) (`:580-603`) | optional |
| `theme/heycloud.VisualElementsManifest.xml` (+ `heyclouddev.…` for dev builds) | Start menu tile manifest (`src/gui/CMakeLists.txt:686`); references `visualelements\<Name>-w10starttile.png` | copy of nextcloud.VisualElementsManifest.xml with names/colour changed |
| `theme/colored/HeyCloud-w10starttile.png` (tracked PNG today) | referenced by the manifest | render from logo-square.svg |
| `theme/{colored,white,black}/state-*.svg` | tray status icons. A branded build automatically uses the neutral top-level `state-*.svg` instead of `*/nextcloud/state-*` (`src/gui/CMakeLists.txt:20-23`) | none needed (optionally recolour later) |
| `theme/colored/wizard_logo.*`, `wizard-nextcloud.*` | `Theme::wizardApplicationLogo/HeaderLogo` — **no callers in v35** (new QML wizard doesn't show them) | replace anyway for safety (3.17 may still use them) |
| `theme/colored/Nextcloud-*`, `com.nextcloud.desktopclient.*`, `AppIcon.icon` | macOS / Linux / unused on Windows | leave (not built for HeyCloud on Windows) |

The new HeyCloud dev build (`NEXTCLOUD_DEV=ON`) also needs `theme/heyclouddev.VisualElementsManifest.xml`; adding it
also fixes the dev-build `cmake --install` failure noted in CLAUDE.md (upstream ships no `nextclouddev.…` manifest).

### 2.4 Colours

- `NEXTCLOUD_BACKGROUND_COLOR` → `Theme::defaultColor()` (`theme.cpp:1099-1102`) → `Style.ncBlue` (`theme/Style/Style.qml:14`),
  used by ~25 QML places (wizard fields, progress bars, share pages).
- **After login the server's theming colour replaces it** (`account.cpp:759-765`, capabilities `theming.color`).
  So the colour of cloud.heyvalue.com's own theme drives the tray/account UI → make sure the server theme uses #eb6130.
- Hard-coded wizard colours in `theme/Style/Style.qml` (see §2.2) need manual change.

### 2.5 Other URLs

| URL | Source | Plan |
|---|---|---|
| Help menu | APPLICATION_HELP_URL, fallback docs.nextcloud.com | set to HeyValue help page (**TODO: URL**) |
| Conflict help | help URL + `conflicts.html` (`theme.cpp:502-510`) | follows help URL; check it exists on our site |
| Sign up | APPLICATION_SIGNUP_URL, fallback nextcloud.com/sign-up | hide button or HeyValue URL (D5) |
| Crash reporter | `WITH_CRASHREPORTER` forced OFF (`CMakeLists.txt:131`), no libcrashreporter in tree | nothing to do |
| notify_push link in Advanced settings | `src/gui/advancedsettings.ui:210` (github.com/nextcloud/notify_push) | technical link, leave |
| Assistant text "Start a conversation with Nextcloud Assistant." | `src/gui/assistant/qml/AssistantMessageList.qml:50` | refers to the server app's product name; leave or reword (D6) |

## 3. Server URL enforcement and the setup wizard (v35)

How it works today:
- `config.h.in:26-27` → `Theme()` ctor sets `_forceOverrideServerUrl` and `overrideServerUrl` (`theme.cpp:461-466`).
- `AccountWizardController::initialiseAccount` (`src/gui/wizard/accountwizardcontroller.cpp:141-166`): with build-time
  enforcement the server field is **read-only but still visible** (`ServerPage.qml:55-67`, label "Server address" `:196`).
- "Sign up" (`AccountWizardWindow.qml:280-290`) and "Self-host" (`:292-302`) stay visible unless
  `WIZARD_HIDE_SIGNUP_BUTTON` / `WIZARD_HIDE_SELF_HOST_BUTTON` are ON (`theme.cpp:629-637`).
- Login does **not** start automatically with build-time enforcement alone (`:232-239`; only when the
  `overrideServerUrl` key is locked by policy).

**Gaps against the "ONLY cloud.heyvalue.com" rule:**
1. `--overrideserverurl <url>` on the command line (`application.cpp:364-367,1094`) and the `overrideServerUrl`
   config/policy key (`configfile.cpp:889-912`, read at `accountwizardcontroller.cpp:144-152`) can replace the
   enforced URL at runtime.
2. `submitServerUrl()` (`accountwizardcontroller.cpp:729-755`) does not compare the URL with the enforced one;
   the read-only field is the only lock.

**Plan:** CMake-only part (Stage C, no source change): `APPLICATION_SERVER_URL=https://cloud.heyvalue.com`,
ENFORCE ON, both WIZARD_HIDE_* ON. Closing gaps 1–2 needs a small source patch in `src/gui` (D3).

Stage C checklist (from CLAUDE.md): no free-text server field, Sign up / Self-host removed or HeyValue URLs,
no "Nextcloud" text on any wizard page. The unbranded baseline shows "Server address", "Sign up", "Self-host"
(observed by Mircea in Stage A).

## 4. Updater (v35)

Full details and server-side contract: **docs/update-server.md**. Summary:

- **URL setting:** CMake cache `APPLICATION_UPDATE_URL` (`NEXTCLOUD.cmake:22`) → `config.h.in:21` →
  `Updater::updateUrl()` (`src/gui/updater/updater.cpp:47-77`). No other updater URL in C++.
  scripts/build.ps1 / package.ps1 pass `-DAPPLICATION_UPDATE_URL=$UpdateUrl` (default = staging https://updates.heyvaluex.com/cloud/).
- **Request:** `GET <APPLICATION_UPDATE_URL>?version=35.0.3.<build>&platform=win32&osRelease=…&osVersion=…&kernelVersion=…&oem=<APPLICATION_SHORTNAME>&buildArch=x86_64&currentArch=x86_64&versionsuffix=<suffix>&channel=<channel>&msi=true`
  (`updater.cpp:60-108`). Every 10 h (`updateCheckInterval`), first 3 s after start.
- **Response:** XML `<owncloudclient><version/><versionstring/><web/><downloadurl/></owncloudclient>`
  (`updateinfo.cpp:236-288`). Update offered when `version` (4-part, packed) > own `MIRALL_VERSION_FULL`.
  `<owncloudclient/>` = up to date.
- **Windows:** `NSISUpdater` downloads `<downloadurl>` to `%APPDATA%\HeyCloud\<file>.msi` and, on next start
  (after a dialog), runs `msiexec /i <file> /L*V …msi.log` (interactive, not silent) and quits (`ocupdater.cpp:201-234`).
  **No signature/hash verification** — integrity relies on HTTPS (and Authenticode of our MSI, which msiexec shows
  but the client doesn't check).
- **Redirects:** the update check does **not** follow redirects (`accessmanager.cpp:113-118`); the MSI download does
  (`ocupdater.cpp:375-376`, no https→http). → Server must answer the check URL directly with 200.
- **Channels:** branded builds (`APPLICATION_NAME != "Nextcloud"` and not dev) always use **stable**
  (`theme.cpp:147-150`, `configfile.cpp:783-852`). Unbranded/dev builds default to `versionsuffix` → "daily".
- **Runtime overrides for testing:** env `OCC_UPDATE_URL` (dev builds only, `updater.cpp:50-52`);
  config keys `skipUpdateCheck`, `autoUpdateCheck`, `updateCheckInterval`, `updateChannel`;
  policy `HKLM/HKCU\Software\Policies\<APPLICATION_VENDOR>\<APPLICATION_NAME>\skipUpdateCheck`;
  MSI property `SKIPAUTOUPDATE=1` (`admin/win/msi/Nextcloud.wxs:56,185-189`). No command-line override.

### 4.1 Production and staging update servers (decided by Mircea, 2026-11-29)

| | URL | Used by |
|---|---|---|
| **Production** | `https://updates.heyvalue.com/cloud/` | release builds only (`package.ps1 -Release -UpdateUrl https://updates.heyvalue.com/cloud/`) |
| **Staging** | `https://updates.heyvaluex.com/cloud/` | every other build (default of build.ps1, package.ps1, NEXTCLOUD.cmake) = TEST builds |
| Staging, root | `https://updates.heyvaluex.com/` | early test builds 35.0.3.0 and 35.0.3.1 only |

- Both hosts: Cloudflare → plain Nginx serving static feed files (no Worker, no PHP). Feeds, Nginx config and
  deploy docs: separate repo **heyvalue-update-server**. docs/update-server.md keeps the client side only.
- Static files ignore the query string: Nginx must answer `GET /cloud/?version=…` with **200 + XML** directly (no
  redirect: the check does not follow redirects). The trailing slash in the compiled URL is required for that.
- Guards (scripts/update-url.ps1): `-Release` needs `-UpdateUrl` = exactly `https://updates.heyvalue.com/cloud/`
  and fails on any URL containing `heyvaluex`; it also needs a clean tree, `-VersionBuild` 1-89 and no `-SkipBuild`.
  package.ps1 reads the URL back from `heycloud*.exe/dll` after harvesting and fails if it differs from `-UpdateUrl`,
  then writes `build-info.json` (version, commit, tag, release, updateUrl). make-sign-kit.ps1 prints the baked URL;
  with `-Release` it refuses a build whose binaries or build-info are not production/release. Test kits are named
  `…-TEST-sign-kit.zip` and sign-and-build.ps1 shows "TEST … not for distribution".
- **Artifact naming (Mircea, 2026-11-29):** TEST artifacts contain `-TEST` right before the architecture, RELEASE
  artifacts never do — `HeyCloud-<ver>-TEST-x64.msi`, `HeyCloud-<ver>-TEST-x64-sign-kit.zip`, `symbols-<ver>-TEST\`,
  `HeyCloud-<ver>-TEST-x86_64.AppImage`; release: `HeyCloud-<ver>-x64.msi` etc. `Get-HeyCloudArtifactName` /
  `Assert-HeyCloudArtifactName` (scripts/update-url.ps1) are used by package.ps1 (renames the WiX output),
  make-sign-kit.ps1 (test kits from older builds get the `-TEST` MSI name in kit-info.json; `-Release` refuses a
  `-TEST` name) and sign-and-build.ps1 (refuses a kit whose kind and MSI name disagree). The Linux AppImage
  follows the same rule; it is built on branch heyvalue/35.0-linux (WSL, scripts/linux/build-appimage.sh).
- **Build numbers (Mircea, 2026-11-29):** `-VersionBuild` is mandatory; TEST builds 90+
  (35.0.3.90, .91, …), RELEASE builds 1-89 (.2, .3, …). `Assert-HeyCloudVersionBuild` / `Assert-HeyCloudVersionUnused`
  (scripts/update-url.ps1) also refuse a version that already has a `heycloud-<ver>` / `heycloud-<ver>-test` tag
  (so 35.0.3.1 can't be reused). No overwrite: package.ps1 stops before building if an MSI or symbols folder of that
  version exists (a WiX run always gets a new ProductCode, so it can't be identical) and `Assert-HeyCloudNoOverwrite`
  refuses to replace an MSI with a different SHA-256; make-sign-kit.ps1 builds the kit aside and keeps the existing
  zip unless the SHA-256 is identical. make-sign-kit.ps1 requires a TEST build number for test kits.
- Test builds use the tag `heycloud-<ver>-test` (local only, never pushed) — also written into their
  THIRD-PARTY-NOTICES.txt source line.

### 4.2 Runtime override of the update URL: none in release builds

Checked in v35.0.3: `Updater::updateUrl()` (`src/gui/updater/updater.cpp:47-55`) reads env `OCC_UPDATE_URL` **only
inside `#if NEXTCLOUD_DEV`**; release builds always use the compiled `APPLICATION_UPDATE_URL`. There is no config
key, registry policy or command-line option for the URL (`Theme::updateCheckUrl()`, `theme.cpp:608-611`, also
returns the compiled value). The update channel can't be used to switch feeds either: branded builds always send
`channel=stable` (`configfile.cpp:783-868`, `Theme::isBranded()`).
So a **release build cannot be pointed at staging**. To test update flows on staging, use a TEST build (same source,
built without `-Release`, i.e. staging URL) or a dev build with `$env:OCC_UPDATE_URL`. Hosts-file tricks don't work
either: both names are behind Cloudflare, which routes by host name, and the TLS name must match. Release builds can
only be tested against production — e.g. publish a test feed there only once the release is approved.

## 5. Windows identity (GUIDs, registry, side-by-side)

### 5.1 GUIDs to replace (identical in all three branches)

GUIDs generated once on 2026-11-26 (Stage C) and used unchanged in heyvalue/35.0, 4.0 and 3.17. Files: NEXTCLOUD.cmake (rows 1–7), CMakeLists.txt (rows 8–10).

| Name | File:line | Upstream (Nextcloud) value | Legacy HeyValueCloud 3.4.2 value | HeyCloud value |
|---|---|---|---|---|
| WIN_SHELLEXT_CONTEXT_MENU_GUID | NEXTCLOUD.cmake:130 | {BC6988AB-ACE2-4B81-84DC-DC34F9B24401} | {B0D00039-26C8-4D89-A840-85C56D986170} | **{A05BC674-4E70-4347-B819-E2CA21F22AD1}** |
| WIN_SHELLEXT_OVERLAY_GUID_ERROR | NEXTCLOUD.cmake:133 | {E0342B74-7593-4C70-9D61-22F294AAFE05} | {48DBE7FC-EB8B-48E5-8FC2-B2B562163E40} | **{D36CB9EC-8E8E-47BE-AAE8-A80347DBC69C}** |
| WIN_SHELLEXT_OVERLAY_GUID_OK | NEXTCLOUD.cmake:134 | {E1094E94-BE93-4EA2-9639-8475C68F3886} | {0EC387A1-2E5A-46E7-BFF8-13749CD7D536} | **{D99541A8-3415-48D8-8CD6-C9518954D468}** |
| WIN_SHELLEXT_OVERLAY_GUID_OK_SHARED | NEXTCLOUD.cmake:135 | {E243AD85-F71B-496B-B17E-B8091CBE93D2} | {E23F683C-3174-4D14-8A69-727CDB7A9795} | **{9BABAAAF-ED3F-4B49-8313-326415AC90C7}** |
| WIN_SHELLEXT_OVERLAY_GUID_SYNC | NEXTCLOUD.cmake:136 | {E3D6DB20-1D83-4829-B5C9-941B31C0C35A} | {6F80AE1F-6C07-4432-8AC1-2B974973B0B9} | **{6BC860F3-C395-4970-B751-8A5F6F2A6EDA}** |
| WIN_SHELLEXT_OVERLAY_GUID_WARNING | NEXTCLOUD.cmake:137 | {E4977F33-F93A-4A0A-9D3C-83DEA0EE8483} | {6BCF014B-A6B1-4D88-B7D5-E09D0A4638C6} | **{5B04ED11-4D06-4B88-BA27-EB237B54355B}** |
| WIN_MSI_UPGRADE_CODE | NEXTCLOUD.cmake:140 | FD2FCCA9-BB8F-4485-8F70-A0621B84A7F4 | 428A71CC-B73A-49B6-AA18-4CE3B296E0EE | **428A71CC-B73A-49B6-AA18-4CE3B296E0EE** (legacy, D1 = upgrade path) |
| CFAPI_SHELLEXT_APPID_REG | CMakeLists.txt:38 | {E314A650-DCA4-416E-974E-18EA37C213EA} | (not in 3.4.2) | **{D937E0D8-BA35-4F18-B099-991AD50C06AF}** |
| CFAPI_SHELLEXT_CUSTOM_STATE_HANDLER_CLASS_ID | CMakeLists.txt:41 | 1E62D59A-6EA4-476C-B707-4A32E88ED822 | (not in 3.4.2) | **658DDBE1-A207-4E9F-B0BD-02C64EFEB45D** |
| CFAPI_SHELLEXT_THUMBNAIL_HANDLER_CLASS_ID | CMakeLists.txt:45 | 6FF9B5B6-389F-444A-9FDD-A286C36EA079 | (not in 3.4.2) | **28EEE6B2-C31E-4A31-AB22-34B341FF37E0** |

Not to change: MSI ProductCode (new per build, `admin/win/msi/make-msi.bat.in:59`), WiX component GUIDs (`*`),
Explorer navigation-pane CLSIDs (random per sync folder, `navigationpanehelper.cpp:44`),
the Windows system CLSID {0E5AAE11-…} (`navigationpanehelper.cpp:121-122`).

### 5.2 Identity derived from APPLICATION_* (follows the rebrand automatically)

| Item | Value for HeyCloud | Source |
|---|---|---|
| Executable | heycloud.exe, heycloudcmd.exe | `src/gui/CMakeLists.txt:693,715` |
| Config dir / file | `%APPDATA%\HeyCloud\heycloud.cfg` | `configfile.cpp:369`, `theme.cpp:271-274` |
| Autostart | `HKCU\…\CurrentVersion\Run` value "HeyCloud" | `src/common/utility_win.cpp:33,286-294` |
| Settings / policy keys | `HKLM\Software\HeyValue\HeyCloud`, `HKCU/HKLM\Software\Policies\HeyValue\HeyCloud` | `configfile.cpp:1009`, `devicesources.cpp:26-36` |
| Socket API pipe | `\\.\pipe\heycloud-<user>` | `socketapi.cpp:261-264`, `WinShellExtConstants.h.in:36` |
| Overlay handler names | "HeyCloudError/OK/OKShared/Sync/Warning" (leading spaces) | `WinShellExt.wxs.in:34-38` |
| Context menu handler name | HeyCloudContextMenuHandler | `WinShellExt.wxs.in:17,56` |
| Sync root (SyncRootManager) | `HeyCloud!<SID>!<account>!<alias>` | `cfapiwrapper.cpp:46,812`, `folder.cpp:604` |
| Install dir / shortcuts | `Program Files\HeyCloud`, Start Menu + Desktop "HeyCloud" | `Nextcloud.wxs:146,155,163` |
| Single-instance key | from exe name (heycloud) | KDSingleApplication default ctor (`application.h:146`) |

Note: Windows honours only ~15 overlay handlers in total; with both clients installed the icons compete for slots
(not fixable by us; the newer CfApi/VFS mode doesn't use overlays).

## 6. Installer

- **MSI (WiX v3) in-tree:** `admin/win/msi/` — `Nextcloud.wxs` (unconfigured, values from `OEM.wxi.in:9-44`),
  `RegistryCleanup.vbs.in`, `make-msi.bat.in`, `gui/banner.bmp` (493×58), `gui/dialog.bmp` (493×312), `gui/banner.svg`.
  Built with `-DBUILD_WIN_MSI=ON` (needs env `WIX`, builds `NCMsiHelper`, installs everything to `<prefix>/msi/`),
  then `make-msi.bat <harvest dir>` → `HeyCloud-<ver>-x64.msi` (`admin/win/msi/CMakeLists.txt:11`).
  ARP links = `https://<APPLICATION_DOMAIN>/` → https://heyvalue.com/ (`OEM.wxi.in`). No licence page (commented out).
  Hard-coded feature titles "Integration for Windows Explorer", "Start Menu Shortcut" (`Nextcloud.wxs:215,222`) — neutral, keep.
- **Craft `--package nextcloud-client`** builds an **NSIS .exe**, not an MSI, and its blueprint hard-codes
  `appname=nextcloud`, `company=Nextcloud GmbH`, `displayName=Nextcloud`
  (`craft-blueprints-nextcloud/nextcloud-client/nextcloud-client.py:24,84-94`) → registry keys, install dir and
  publisher would collide with the official client. Server-URL blueprint options are registered on macOS only
  (`:12-18`); on Windows use the generic `nextcloud-client.args`. Craft has no WiX packager.
- **WiX is not installed** on this machine (`%WIX%` empty, no WiX Toolset folder).
- **Legacy 3.4.2 shipped an MSI** (WiX 3.11). The upgrade path (D1 a) only works with an MSI.
- **Recommendation for Stage D:** use Craft only to build/collect the client (`--options nextcloud-client.srcDir=…`,
  `args=…`), then produce the **MSI** with the in-tree WiX scripts (`BUILD_WIN_MSI=ON` + make-msi.bat), wrapped in
  `scripts/package.ps1`. Needs WiX Toolset v3.14 installed by Mircea. Alternatively a HeyCloud copy of the Craft
  blueprint for NSIS (D2).
- Branded images needed: `admin/win/msi/gui/banner.bmp` and `dialog.bmp` (needs the HeyCloud wordmark — TODO in CLAUDE.md).
- Code signing: Craft `[CodeSigning]` (CraftSettings.ini, `Enabled=False`) signs collected binaries; the MSI from
  make-msi.bat is not signed — package.ps1 must sign it (certificate: TODO).

## 7. Legacy HeyValueCloud 3.4.2 (C:\heyvalue\ref\build, read-only)

**Reference material (all read-only):**
- `C:\heyvalue\ref\build\HeyValueCloud-3.4.2-Win64-x64.msi` (99,975,168 bytes) — WiX 3.11.2.4516, built 2022-05-31,
  git rev b0791e5, "HeyValueCloud 3.4.2daily-Win64 (build 20220531)". Tables read via WindowsInstaller COM (read-only).
- `C:\heyvalue\ref\build\HeyValueCloud-3.4.2-qt5.15.2-0git.pkg` (104,574,408 bytes) — macOS installer (payload not readable with 7-Zip).
- `C:\heyvalue\ref\src-3.4.2\desktop` — the modified 3.4.2 source tree (no `.git`; `.tag` = b0791e51ce, = upstream tag v3.4.2).
- `C:\heyvalue\ref\src-3.4.2\msi` — files extracted from the 3.4.2 MSI (`PFiles\HeyValueCloud\…`).
- `C:\heyvalue\ref\upstream-3.4.2` — detached git worktree of upstream tag v3.4.2 (created 2026-11-26 for the diff).
- `C:\heyvalue\ref\client-building` — Qt5-era build scripts (built from github.com/mdobra/heyvalue-desktop; those
  branding commits were never pushed, origin has only upstream mirrors).

| Item | Legacy value |
|---|---|
| App name / ProductName / Manufacturer | HeyValueCloud / HeyValueCloud / **HeyValueCloud** (vendor = name) |
| Short name / executable | HeyValueCloud / **heyvaluecloud.exe** (+ heyvaluecloudcmd.exe, heyvaluecloudsync.dll …) |
| Domain (ARPHELPLINK / ARPURLINFOABOUT) | https://heyvaluecloud.com/ |
| Rev domain (= macOS bundle id) | **com.heyvaluecloud.desktopclient** (Linux id `com.heyvaluecloud.desktopclient.heyvaluecloud`) |
| Server URL (enforced) | **https://cloud.heyvalue.com/** (confirmed in heyvaluecloudsync.dll) |
| Help URL | https://www.heyvalue.com/privacy-policy |
| Colours | NEXTCLOUD_BACKGROUND_COLOR **#FE6540**; Start-tile background #151e3d (navy); icon orange #eb6130 |
| Virtual file suffix | .heyvaluecloud |
| **Updater** | **compiled in and checking** (NSISUpdater present in heyvaluecloud.exe, so the build overrode `BUILD_UPDATER=ON`). Compiled update URL: **https://eitpmdvpblcfsr.s3-us-west-1.amazonaws.com/public/deployments/updates/heyvaluecloud.rss** (passed via `-D`; NEXTCLOUD.cmake in the tree says https://cloud.heyvalue.com/cloud-download/). MSI property SKIPAUTOUPDATE=0 by default. **But the feed currently serves a Sparkle RSS, which the Windows updater cannot parse** (it requires an `<owncloudclient>` root, 3.4.2 `updateinfo.cpp:56`) → every check ends in "Could not check for new updates". **With the current feed, legacy Windows clients have never auto-updated.** |
| Code signing | binaries Authenticode-signed with a Sectigo EV code-signing certificate (chain names only; no secrets inspected) |
| ProductVersion | 3.4.2.20220531 |
| **MSI UpgradeCode** | **{428A71CC-B73A-49B6-AA18-4CE3B296E0EE}** (Upgrade table: VersionMin 0, attributes 257) |
| MSI ProductCode | {D71D3A86-7EBA-4DF3-8091-EBF1D4CB591E} |
| Package code | {38427FEE-E331-4C31-BAAF-5C7F6A0A8B2F} |
| Install folder | `C:\Program Files\HeyValueCloud` (ProgramFiles64Folder; ALLUSERS=1, per-machine) |
| Shortcuts | Start Menu + Desktop "HeyValueCloud" → heyvaluecloud.exe |
| Registry | `HKLM\Software\HeyValueCloud\HeyValueCloud` (install dir, Version*, InstallerProductCode, skipUpdateCheck); `HKCU\Software\HeyValueCloud\HeyValueCloud` (installedStartMenuShortcut, installedDesktopShortcut) |
| Context menu CLSID | {B0D00039-26C8-4D89-A840-85C56D986170} "HeyValueCloud context menu handler", `AllFileSystemObjects\shellex\ContextMenuHandlers\HeyValueCloudContextMenuHandler` |
| Overlay CLSIDs | Error {48DBE7FC-EB8B-48E5-8FC2-B2B562163E40}, OK {0EC387A1-2E5A-46E7-BFF8-13749CD7D536}, OKShared {E23F683C-3174-4D14-8A69-727CDB7A9795}, Sync {6F80AE1F-6C07-4432-8AC1-2B974973B0B9}, Warning {6BCF014B-A6B1-4D88-B7D5-E09D0A4638C6}; names "HeyValueCloudError" etc. |
| Explorer navigation pane | created at runtime; MSI custom action `RemoveNavigationPaneEntries "HeyValueCloud"` on uninstall |
| Config folder | `%APPDATA%\HeyValueCloud\heyvaluecloud.cfg` (3.4.2 `configfile.cpp:319-340`: AppDataLocation + app name; sync journals `.sync_*.db` inside each sync folder) |
| Credentials | Windows Credential Manager, keychain service name = app name "HeyValueCloud" |
| Legacy NSIS uninstall lookup | `HKLM\…\Uninstall\HeyValueCloud` (ExecNsisUninstaller custom action) |
| Installed files (extracted MSI) | `heyvaluecloud.exe`, `heyvaluecloudcmd.exe`, `heyvaluecloudsync.dll`, `heyvaluecloudsync_vfs_cfapi.dll`, `heyvaluecloudsync_vfs_suffix.dll`, `heyvaluecloud_csync.dll`, `HeyValueCloud.ico`, `heyvaluecloud.VisualElementsManifest.xml`, `visualelements\{70,150}-HeyValueCloud-w10startmenu.png`, `shellext\NCContextMenu.dll`, `shellext\NCOverlays.dll`, `qt.conf`, `sync-exclude.lst` (identical to upstream). No .cfg ships in the MSI. |

### 7.1 Legacy 3.4.2 source changes (diff of src-3.4.2\desktop vs upstream v3.4.2)

Compared with line endings normalised, ignoring `build/` and `.git`: 52 modified, 56 added, 4 removed files.
Most added files are generated PNGs and helper scripts. Every change, by area:

**Branding values — `NEXTCLOUD.cmake`**
| Setting | Upstream 3.4.2 | Legacy | Why |
|---|---|---|---|
| APPLICATION_NAME / SHORTNAME | Nextcloud | HeyValueCloud | product name |
| APPLICATION_EXECUTABLE | nextcloud | heyvaluecloud | exe / dll names, config file name |
| APPLICATION_DOMAIN | nextcloud.com | heyvaluecloud.com | MSI ARP links |
| APPLICATION_VENDOR | Nextcloud GmbH | HeyValueCloud | publisher, registry keys |
| APPLICATION_UPDATE_URL | updates.nextcloud.org/client/ | https://cloud.heyvalue.com/cloud-download/ in the file, **but the shipped binary uses the S3 `heyvaluecloud.rss` URL** (§7 table) | own update feed |
| APPLICATION_HELP_URL | "" | https://www.heyvalue.com/privacy-policy | Help menu → privacy policy (the conflict-help link becomes `…/privacy-policyconflicts.html`, broken) |
| APPLICATION_ICON_NAME | Nextcloud | HeyValueCloud | icon file names |
| APPLICATION_SERVER_URL | "" | https://cloud.heyvalue.com/ | pre-filled server |
| APPLICATION_SERVER_URL_ENFORCE | ON | ON (unchanged) | lock |
| APPLICATION_REV_DOMAIN | com.nextcloud.desktopclient | com.heyvaluecloud.desktopclient | macOS bundle id |
| APPLICATION_VIRTUALFILE_SUFFIX | nextcloud | heyvaluecloud | placeholder suffix |
| LINUX_PACKAGE_SHORTNAME | nextcloud | heyvaluecloud | — |
| APPLICATION_LOGIN_WITH_SYSTEM_USERNAME | — | OFF (added) | not referenced by 3.4.2 code (no effect) |
| WITH_PROVIDERS | ON | OFF | hide the "providers" sign-up list |
| BUILD_UPDATER | OFF (file) | OFF in the file, but the shipped exe contains the updater → overridden on the command line | — |
| NEXTCLOUD_BACKGROUND_COLOR | #0082c9 | #FE6540 | brand colour |
| Windows GUIDs | Nextcloud's | 6 new shell-extension CLSIDs + new UpgradeCode (old lines kept as comments) | side-by-side / own identity |

`NEXTCLOUD.cmake.bak` is an untouched copy of upstream.

**Server URL lock:** only the upstream mechanism (APPLICATION_SERVER_URL + ENFORCE ON → read-only field).
No code changes. The wizard still contained Nextcloud links: the exe has https://nextcloud.com/register,
https://try.nextcloud.com and the docs.nextcloud.com install link.

**Code changes (3 files):**
| File | Change | Why (inferred) |
|---|---|---|
| `src/gui/legalnotice.cpp` | **Removed the "Copyright 2017-2021 Nextcloud GmbH / 2012-2021 ownCloud GmbH" and GPL licence text** from the Legal notice dialog; links made non-clickable | hide upstream branding. **Not to be repeated:** GPL requires keeping copyright/licence notices (CLAUDE.md rule). |
| `src/gui/generalsettings.cpp` | About label: `setOpenExternalLinks(true)` commented out | links in About not clickable |
| `src/libsync/theme.cpp` | `aboutDetails()`: `gitSHA1()` commented out | hide the "built from Git revision … on GitHub nextcloud/desktop" line |

**Theme / UI assets:**
- New icons `theme/colored/HeyValueCloud-icon.svg`, `HeyValueCloud-w10startmenu.svg`, `HeyValueCloud-sidebar.svg`,
  `HeyValue-icon.svg`, `wizard-heyvaluecloud.svg` — all the **same hand logo** as `branding/logo.svg`
  (viewBox 253.29×250.79, #eb6130 + #666666/#ffffff).
- Upstream Nextcloud icons overwritten with the logo: `Nextcloud-icon.svg`, `Nextcloud-sidebar.svg`,
  `Nextcloud-w10startmenu.svg`, `icons/Nextcloud-icon-win-folder.svg`, `wizard_logo.svg` (white version),
  `wizard-nextcloud.svg` (colored/black/white), wizard-files/groupware/talk PNGs.
- `theme/{colored,black,white}/state-offline.svg` replaced by the full logo (the offline tray icon became the logo).
- `theme/colored/folder.svg`, `theme/white/folder.svg`, `theme/network.svg`, `theme/settings.svg` modified; `theme/external.svg` added.
- `theme/heyvaluecloud.VisualElementsManifest.xml` added (BackgroundColor #151e3d, ForegroundText light, logo PNGs).
- PNGs rendered by hand: `theme/*/batch.bat` (Inkscape commands) and `src/gui/convert.exe` (ImageMagick, binary).
  `theme.qrc` (generated in 3.4.2) was hand-edited to point at `HeyValueCloud-icon*` (`theme.qrc.bak` = original).
- `theme/Style/Style.qml` is an **older upstream version** (missing error-box colours, user-status and
  unified-search constants), not a branding change — probably copied from an older checkout by mistake.

**Installer (Windows):** only `admin/win/msi/gui/banner.bmp` (493×58, plain white) and `dialog.bmp` (493×314,
orange #dd7c0c panel on the left, no logo). No .wxs changes; WiX templates picked up the CMake values.

**macOS:** no source changes beyond the bundle id via APPLICATION_REV_DOMAIN. `admin/osx/sign_app.sh`,
`sign_dmg.sh`, `QtWebEngineProcess.entitlements` are upstream's, unchanged. The Sparkle key
`admin/osx/sparkle/dsa_pub.pem` (`SUPublicDSAKeyFile`) is **identical to upstream v3.4.2's** (content identical
ignoring line endings; SHA-256 differs only because of CRLF; upstream commit 8b96ef53b9 "Add our own dsa_pub.pem" =
Nextcloud's key). So a legacy macOS client would only accept Sparkle updates signed with **Nextcloud's** DSA private
key; the `sparkle:dsaSignature` in our current feed cannot verify — unless the .pkg bundles a different
`dsa_pub.pem` than the source tree (the .pkg payload could not be inspected). **We cannot auto-update legacy macOS clients.**

**Removed:** `.gitignore`, `.gitattributes`, two `doc/_shared_assets/*/.gitignore` (source copied without git metadata).

### 7.2 What to reuse in 35.0

| Legacy item | Reuse? |
|---|---|
| Server URL https://cloud.heyvalue.com + ENFORCE | **Yes** (without trailing slash, per CLAUDE.md) |
| MSI UpgradeCode {428A71CC-…} | **Yes if D1 = (a)** — required for automatic replacement |
| Shell-extension CLSIDs (legacy) | No — new GUIDs (the old ones are unregistered when 3.4.2 is uninstalled by the upgrade) |
| WITH_PROVIDERS OFF | not needed (no effect in v35); use WIZARD_HIDE_* instead |
| Logo artwork | Already in `branding/logo.svg` (same symbol) — no need to copy legacy files |
| Start-tile background #151e3d (navy) | Optional — confirm the tile colour (orange #eb6130 vs navy) |
| Colour #FE6540 | No — #eb6130 already confirmed |
| Hiding the git SHA in About (`theme.cpp`) | Optional, harmless — your call (D7) |
| Removing copyright/GPL text (`legalnotice.cpp`) | **No** — licence violation |
| Non-clickable links in About / Legal notice | No — no need |
| Help URL = privacy policy | No — breaks the conflict-help link; need a real help URL (D6) |
| state-offline = logo, older Style.qml, hand-rendered PNGs + edited theme.qrc | **No** — v35 renders icons at build time |
| Installer bitmaps | Only as a style hint (orange panel); new ones will carry the logo/wordmark |
| Update feed URL (S3 .rss) | Not as HeyCloud's URL. Legacy Windows clients **can** be upgraded through it, but only after its content is replaced by an `<owncloudclient>` XML (today it serves Sparkle RSS, which Windows can't parse) — D1, D2b, docs/update-server.md §7 |

## 8. Decisions (decided by Mircea on 2026-11-26; options kept below for reference)

| # | Decision |
|---|---|
| D1 | **(a) upgrade path.** WIN_MSI_UPGRADE_CODE = legacy `428A71CC-B73A-49B6-AA18-4CE3B296E0EE`. Account migration (upstream unbranded→branded) pointed at HeyValueCloud. All other GUIDs new. |
| D2 | **MSI with WiX v3** (in-tree admin/win/msi). WiX Toolset 3.14.1.8722 installed by Mircea. |
| D2b | Mircea controls the S3 bucket. **Feed is not changed now** — see the feed switch checklist (docs/update-server.md §8). |
| D3 | **Hard lock** (`lock:` commits). |
| D4 | **Yes** (`sidebyside:` commits). |
| D5 | **Hide** Sign up and Self-host. |
| D6 | Help URL **https://help.heyvalue.com/cloud/** |
| D7 | **Hide** the git revision in About; keep all copyright/GPL notices and links. |
| D8 | Rev domain **com.heyvalue.cloud.desktopclient** |
| Colour | Brand/UI colour **#FE6540** (replaces #eb6130 as UI colour; logo artwork keeps its own fill). Start-menu tile background = #FE6540. |
| Version | Suffix cleared → plain "35.0.3" (`MIRALL_VERSION_SUFFIX ""` in NEXTCLOUD.cmake, read before VERSION.cmake). |
| DLL resources | Company "HeyValue", copyright "HeyCloud © HeyValue. Based on Nextcloud, GPL-2.0-or-later" |

### Options as presented

**D1 — Legacy HeyValueCloud: upgrade path or clean break?**

| | (a) Upgrade path | (b) Clean break |
|---|---|---|
| MSI UpgradeCode | reuse legacy {428A71CC-B73A-49B6-AA18-4CE3B296E0EE} | new GUID |
| Installing HeyCloud on a PC with HeyValueCloud | MSI major upgrade **uninstalls HeyValueCloud automatically**, installs HeyCloud | both installed side by side |
| Accounts / sync folders | migrated by upstream's own "unbranded → branded" migration, re-pointed at HeyValueCloud (see "Migration design" below). Without it users re-login and re-choose folders. | user sets up HeyCloud from scratch |
| Legacy clients' auto-updater | 3.4.2 Windows clients poll the S3 feed every 10 h, but today's feed is a Sparkle RSS they can't parse, so **they have never auto-updated**. If we **replace the feed content** with an `<owncloudclient>` XML pointing at the HeyCloud MSI, they can download and run it (`msiexec /passive`, after an OK dialog and a UAC prompt) → UpgradeCode match → HeyValueCloud removed. Only clients with update checks still enabled are reached; no signature check. | Same feed would install HeyCloud **next to** HeyValueCloud → both running → double sync. So with (b) the feed must never offer HeyCloud. |
| Risk | migration bugs; old shell-extension CLSIDs: reuse or new (new is fine — uninstall removes old ones) | **two clients syncing the same folder** if the user points HeyCloud at the old folder while HeyValueCloud still runs → conflicts, duplicate uploads, deletions propagating twice. Users must uninstall HeyValueCloud themselves; many won't. |
| Effort | MSI only (no NSIS); migration code ~1 small function; test on a PC with 3.4.2 installed | none |
| Note | Only works if HeyCloud ships as MSI and ALLUSERS=1 (legacy was per-machine — upstream WiX is also per-machine) | — |

Recommendation (yours to decide): **(a)** with config migration. Correction (2026-11-26): the legacy Windows updater
works, but the feed it polls serves Sparkle RSS, so no legacy Windows client has ever auto-updated. (a) lets us move
existing users **once we change the feed content** (docs/update-server.md §7); each user still confirms an OK dialog
and a UAC prompt, and after the upgrade HeyCloud is not started automatically (see §7 there). Users who installed
the MSI manually also get replaced by (a) when they install HeyCloud. (b)'s double-sync risk remains the worst failure mode. Shell-extension CLSIDs: new GUIDs in both cases. macOS: legacy
clients cannot be auto-updated (upstream Sparkle key), whatever we choose.

Migration design for (a) (needs approval, small source change in migration code — allowed by CLAUDE.md as code
that explicitly refers to the old app):
- 35.0 already migrates accounts, folders and keychain credentials from one "source app" to a branded app.
  The source app is defined by 3 constants: `src/libsync/configfile.h:335` (`unbrandedAppName = "Nextcloud"`) and
  `src/libsync/settings/migration.cpp:21-22` (`/Nextcloud/nextcloud.cfg`, `nextcloud.cfg`); used by
  `accountmanager.cpp:316,701`, `accountstate.cpp:308`, `configfile.cpp:995`, `devicesources.cpp:21`.
- Proposal: a CMake value `APPLICATION_LEGACY_NAME` = "HeyValueCloud" (+ cfg name "heyvaluecloud.cfg") in
  NEXTCLOUD.cmake → config.h → these 3 constants. Result: HeyCloud imports `%APPDATA%\HeyValueCloud\heyvaluecloud.cfg`
  (reading passwords under the old "HeyValueCloud" keychain service), and **no longer imports the official
  Nextcloud client's accounts** — so `DISABLE_ACCOUNT_MIGRATION` stays OFF.
- Same value for `navigationpanehelper.h:34`, so HeyCloud cleans up legacy HeyValueCloud sidebar entries instead of
  deleting the official Nextcloud client's (this also covers part of D4).
- To verify in Stage C with a real 3.4.2 config (re-login may still be needed if the credential key format differs).

**D2 — Installer format:** MSI via in-tree WiX (recommended; needed for D1 a; requires installing WiX Toolset v3.14)
or Craft NSIS with a HeyCloud copy of the blueprint. Legacy 3.4.2 also shipped an MSI (WiX 3.11, per-machine).

**D2b — Legacy update feed:** `https://eitpmdvpblcfsr.s3-us-west-1.amazonaws.com/public/deployments/updates/heyvaluecloud.rss`
today serves a Sparkle RSS (one item, `3.4.2.20220209-daily-Win64-x64` MSI with a DSA signature). Windows 3.4.2
cannot parse it. With D1 (a): replace the object's content with the `<owncloudclient>` XML from
docs/update-server.md §7 (keep the same object key — the URL is compiled into the clients). Legacy macOS clients
poll the same URL; they currently get an RSS that offers an older build (20220209 < 20220531) and an unverifiable
signature, so they already never update; after the switch they'll report "could not check". Nothing is lost.

**D3 — Hard server lock (source patch in src/gui):** ignore `--overrideserverurl` and the `overrideServerUrl`
config key when the build enforces a URL, and reject any other URL in `submitServerUrl()`. ~10 lines in
`src/gui/application.cpp` / `src/gui/wizard/accountwizardcontroller.cpp`. Optionally also start the login flow
automatically so the server page is skipped. Without it, a user can still bypass the lock from the command line.

**D4 — Side-by-side fixes outside the allowed files:** change `CMakeLists.txt:38-50` (3 CfApi GUIDs, URL scheme
`nc` → `heycloud`) and `src/gui/navigationpanehelper.h:34` (stop deleting "Nextcloud" sidebar entries — with D1 (a)
it gets the legacy name, see above). Required for "runs side by side with the official Nextcloud client".
(The legacy 3.4.2 predates CfApi GUIDs and the URL scheme, so it offers nothing to reuse here.)

**D5 — Sign up / Self-host buttons:** hide both (recommended). Legacy 3.4.2 kept Nextcloud's register/try links
in the wizard — HeyCloud should not.

**D6 — Help URL** for the Help menu (APPLICATION_HELP_URL). Legacy used https://www.heyvalue.com/privacy-policy,
which breaks the conflict-help link (client appends `conflicts.html`). Please give a real help page
(or confirm the privacy policy and accept a broken conflict link).

**D7 — About dialog:** hide the "built from Git revision … nextcloud/desktop" line like legacy did
(`theme.cpp` aboutDetails, 1 line)? Copyright/GPL notices stay in any case.

**D8 — APPLICATION_REV_DOMAIN:** legacy used `com.heyvaluecloud.desktopclient`; CLAUDE.md proposes
`com.heyvalue.cloud.desktopclient`. On Windows it only affects internal ids (Linux app id, D-Bus); it matters for a
future macOS build (bundle id → keychain/preferences). Recommendation: `com.heyvalue.cloud.desktopclient`
(new product, matches the mobile apps' `com.heyvalue.cloud`), since legacy macOS clients can't be auto-updated anyway.

Also please confirm: Start-tile background colour (legacy navy #151e3d vs orange #eb6130); whether to rebrand the
shell-extension DLL version resources (§2.2, `.rc` files in shell_integration/ and src/libsync/vfs/cfapi/shellext/).

## 9. Stage C change list (planned, after decisions)

1. `brand: product names, domain, vendor` — NEXTCLOUD.cmake names (prod + dev), DOMAIN, VENDOR, REV_DOMAIN(_DBUS),
   VIRTUALFILE_SUFFIX, LINUX_PACKAGE_SHORTNAME, HELP_URL.
2. `brand: enforce cloud.heyvalue.com, hide sign-up/self-host` — SERVER_URL, ENFORCE, WIZARD_HIDE_*, DISABLE_ACCOUNT_MIGRATION.
   (+ D3 patch as its own commit if approved.)
3. `brand: update server URL` — APPLICATION_UPDATE_URL default; build.ps1 already passes `-UpdateUrl`;
   build.ps1 gets `-VersionSuffix` / `-VersionBuild` for release builds.
4. `brand: colours` — NEXTCLOUD_BACKGROUND_COLOR / wizard header #eb6130; `theme/Style/Style.qml` wizard blues → orange shades.
5. `brand: icons` — `theme/colored/HeyCloud-icon.svg`, `HeyCloud-w10startmenu.svg`, `HeyCloud-w10starttile.png`,
   `theme/heycloud.VisualElementsManifest.xml`, `theme/heyclouddev.VisualElementsManifest.xml`, wizard logos;
   delete stale generated PNGs before building.
6. `brand: Windows GUIDs` — per D1/D4, one set for all versions, recorded in §5.1.
7. `brand: side-by-side fixes` — D4 (CMakeLists.txt GUIDs + URL scheme, navigationpanehelper).
8. `brand: shell extension version resources` (optional).
9. Rebuild `-Clean`, run, check: window title, tray icon, About, wizard (CLAUDE.md checklist), Explorer sidebar,
   Start Menu name; update this file.

## 10. TODO / open items

- Decisions D1–D8 (+ D2b legacy feed) above.
- HeyCloud wordmark (logo + text) for installer images (banner.bmp, dialog.bmp).
- WiX Toolset v3.14 install (Mircea) if D2 = MSI.
- Code-signing certificate for MSI / binaries.
- Craft blueprints checkout is on branch `local-craft-master-fix`, while CLAUDE.md says `master` carries our fixes — confirm which is current.
- Verify every option name again on 4.0 and 3.17 before cherry-picking (Stage E).
- macOS: DEVELOPMENT_TEAM, Sparkle public key (`cmake/modules/MacOSXBundleInfo.plist.in:52-55`) — out of scope for Windows.

## 11. Stage C status (35.0)

### Applied (old → new)

| Area | Where | Change |
|---|---|---|
| Names | NEXTCLOUD.cmake | Nextcloud/nextcloud → **HeyCloud/heycloud** (dev: HeyCloudDev/heyclouddev); vendor Nextcloud GmbH → **HeyValue**; domain nextcloud.com → **heyvalue.com**; rev domain → **com.heyvalue.cloud.desktopclient** (D-Bus desktopclient.cloud.heyvalue.com); VFS suffix → **heycloud**; Linux short name → heycloud; Apple team id cleared |
| Version | NEXTCLOUD.cmake | `MIRALL_VERSION_SUFFIX ""` → "35.0.3" (was "35.0.3daily") |
| URLs | NEXTCLOUD.cmake | update URL default → https://updates.heyvaluex.com/ (`-UpdateUrl`; since 2026-11-29 staging https://updates.heyvaluex.com/cloud/, §4.1); help → https://help.heyvalue.com/cloud/ |
| Server | NEXTCLOUD.cmake | APPLICATION_SERVER_URL → **https://cloud.heyvalue.com** (enforced); WIZARD_HIDE_SIGNUP_BUTTON / WIZARD_HIDE_SELF_HOST_BUTTON → ON |
| Hard lock (D3) | new `src/gui/serverurllock.h`; `application.cpp`, `wizard/accountwizardcontroller.cpp`, `accountsetupcommandlinemanager.cpp` | build-enforced URL can't be replaced by `--overrideserverurl` or the `overrideServerUrl` config key; wizard and `--serverurl` reject other hosts |
| Colours | NEXTCLOUD.cmake, theme/Style/Style.qml | #0082c9 → **#FE6540**; wizard selection/radio/info-box blues → orange shades; primary button #2b659a → #c9401a (white text 4.96:1) |
| Icons | theme/colored/HeyCloud-icon.svg (= branding/logo-square.svg), HeyCloud-w10startmenu.svg (white logo, 18% padding) | app icon + Start tile |
| Tray / state icons | theme/{colored,white,black}/heycloud/state-*.svg, src/gui/CMakeLists.txt (STATE_SUBDIR heycloud/) | idle = HeyCloud logo + check badge, paused = grey logo + pause, offline = grey logo; sync/warning/error/info = neutral symbols (was: neutral green check when idle) |
| File properties | src/gui/version.rc.in, shell-extension .rc files | Company HeyValue, copyright "HeyCloud © HeyValue. Based on Nextcloud, GPL-2.0-or-later" |
| Start tile | theme/heycloud.VisualElementsManifest.xml, heyclouddev.… | background #FE6540, light text, 70/150 px PNGs |
| GUIDs | NEXTCLOUD.cmake, CMakeLists.txt | §5.1 (6 shell-ext + 3 CfApi new; UpgradeCode = legacy) |
| Migration (D1) | NEXTCLOUD.cmake (APPLICATION_LEGACY_NAME/CONFIG_NAME), config.h.in, src/libsync/configfile.h, src/libsync/settings/migration.cpp | upstream unbranded→branded migration now reads `%APPDATA%\HeyValueCloud\heyvaluecloud.cfg`; official Nextcloud config is no longer imported |
| Sidebar (D4) | src/gui/navigationpanehelper.h | cleanup targets "HeyValueCloud" entries instead of "Nextcloud" |
| About (D7) | src/libsync/theme.cpp | "Built from Git revision … nextcloud/desktop" line removed; copyright/GPL notices unchanged |

### Tested (build `scripts\build.ps1 -Version 35.0 -NoDev -Clean`, exit 0; client run from C:\heyvalue\build\35.0-install\bin)

| Check | Result |
|---|---|
| Window title / icon | "HeyCloud", HeyCloud logo |
| Setup wizard | "Log in to HeyCloud", server field pre-filled https://cloud.heyvalue.com and not editable, orange Log in button, no Sign up / Self-host, no "Nextcloud" text |
| `heycloud.exe --overrideserverurl https://example.com` | exit 1, "--overrideserverurl cannot be used: this client only connects to https://cloud.heyvalue.com", nothing saved |
| `heycloud.exe --userid test --apppassword x --serverurl https://example.com` | exit 1, "serverurl not allowed: this client only connects to https://cloud.heyvalue.com" |
| `overrideServerUrl=https://example.com` written into heycloud.cfg by hand | ignored, wizard still shows https://cloud.heyvalue.com |
| Config | `%APPDATA%\HeyCloud\heycloud.cfg`, clientVersion=35.0.3, updateChannel=stable |
| Installed files | heycloud.exe, heycloudcmd.exe, heycloudsync*.dll, heycloud_csync.dll, heycloud.VisualElementsManifest.xml, visualelements\{70,150}-HeyCloud-w10startmenu.png |
| Compiled URLs | cloud.heyvalue.com, help.heyvalue.com/cloud/, updates.heyvaluex.com. Remaining nextcloud URLs only in hidden paths: Sign up fallback, Self-host docs link (buttons hidden), try.nextcloud.com placeholder (field never empty) |

### Not yet checked (need a login or the installer)

- Login to cloud.heyvalue.com: **OK** (tested by Mircea, 2026-11-26). Still to check after the tray-icon change: tray icon when idle, About dialog, Explorer sidebar entry.
- Start Menu name/tile and Explorer integration (needs the Stage D MSI).
- Legacy migration with a real HeyValueCloud 3.4.2 config (Stage D Windows Sandbox test).

### Open

- URL scheme: **stays `nc`** (Mircea, 2026-11-26). Nextcloud's web UI opens "Edit locally" via `nc://open/…`; `heycloud://` would break that. Accepted trade-off: on a PC with both clients, `nc://` goes to the last one registered, and uninstalling either removes the registration.
- Shell-extension DLL version resources: **done** (Mircea, 2026-11-26). CfApiShellExtensions.dll, NCContextMenu.dll, NCOverlays.dll (+ NCUtil) → Company "HeyValue", Copyright "HeyCloud © HeyValue. Based on Nextcloud, GPL-2.0-or-later", Product "HeyCloud shell extension". CfApiShellIntegration.rc got `#pragma code_page(65001)` (UTF-8 source); the three shell_integration .rc files stay UTF-16. heycloud.exe already shows Company "HeyValue" (APPLICATION_VENDOR), copyright "(c) 2026" from upstream version.rc.in.
- `.clang-format` needs clang-format ≥ 21 (`EnumTrailingComma`); the pre-commit hook installed by CMake fails with 20.1.7. The 4 Stage C C++ commits were made with `--no-verify` (approved by Mircea once; lines checked with clang-format 20). Future C++ commits: ask again, or install clang-format ≥ 21.

## 12. Stage D — installer (35.0)

### How it is built (`scripts/package.ps1`)

```powershell
powershell -File scripts\package.ps1 -Version 35.0                          # build + collect + MSI
powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 90         # TEST 35.0.3.90 (TEST 90+, next .91, ...)
powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 2 -Release -UpdateUrl https://updates.heyvalue.com/cloud/   # release (§4.1)
powershell -File scripts\package.ps1 -Version 35.0 -SkipBuild               # re-package last Craft build
powershell -File scripts\package.ps1 -Version 35.0 -CertThumbprint <sha1>   # + Authenticode signing
```

1. Craft `--configure/--make/--install nextcloud-client` with `srcDir` = the worktree and
   `-DBUILD_WIN_MSI=ON -DBUILD_TESTING=OFF -DAPPLICATION_UPDATE_URL=… -DMIRALL_VERSION_BUILD=…` (no NEXTCLOUD_DEV).
   Nothing is merged into C:\CraftRoot (no `--qmerge`).
2. Craft `--package` with `[Packager]PackageType=CreateArchivePackager` → `C:\CraftRoot\build\nextcloud-client\archive`
   (client + every runtime dependency, Qt plugins/QML moved into bin).
3. Harvest dir `C:\heyvalue\build\35.0-package\harvest` = `archive\bin\*` + `archive\i18n` + `sync-exclude.lst`
   (the Windows client reads it next to the exe) + `HeyCloud.ico` (from the Craft build dir).
4. `make-msi.bat` (WiX 3.14.1.8722, `%WIX%`) in `…\35.0-package\msi-work` → `…\35.0-package\HeyCloud-35.0.3.<build>-x64.msi`.
   English only (WISUBSTG not set).

Blueprint fixes needed (craft-blueprints-nextcloud master, local commits b543b92 and fa357d5, **not pushed**):
`blacklist.txt` kept only nextcloud*.exe (heycloud.exe was dropped); `nextcloud-client.py` lacked `import os`
(`craft --package` failed with NameError on current Craft).

### Installer changes (admin/win/msi)

| What | Where | Detail |
|---|---|---|
| Images | gui/banner.bmp, gui/dialog.bmp (sources branding/installer/*.svg) | HeyCloud logo, #FE6540 panel; wordmark version later |
| Identity | via CMake (OEM.wxi) | ProductName HeyCloud, Manufacturer HeyValue, `Program Files\HeyCloud`, shortcuts "HeyCloud", ARP links https://heyvalue.com/, UpgradeCode = legacy |
| Unsupported Windows | Nextcloud.wxs LaunchCondition, OEM.wxi.in `MinWindowsBuild` | `Installed OR (WINDOWSBUILD >= 17763)` from HKLM\…\Windows NT\CurrentVersion\CurrentBuildNumber; message "HeyCloud requires 64-bit Windows 10 version 1809 (build 17763) or later." Checked before any change. 32-bit Windows is refused by Windows Installer itself (x64 package). |
| Legacy restart gap | Nextcloud.wxs, LegacyMigration.js | AppSearch (before RemoveExistingProducts) finds `HKLM\Software\HeyValueCloud\HeyValueCloud` (32-bit view) and `HKCU\…\Run\HeyValueCloud`. After InstallFinalize, as the installing user: `MigrateLegacyAutostart` removes Run\HeyValueCloud and writes Run\HeyCloud = `<INSTALLDIR>heycloud.exe` (client's own format); `LaunchApplication` starts HeyCloud when upgrading from the legacy product with UILevel < 5 (the 3.4.2 updater uses `msiexec /passive`). `LAUNCH=0` disables the start. Not tied to a component, so later HeyCloud upgrades don't remove the autostart. |
| File name | msi/CMakeLists.txt | empty version suffix no longer gives `HeyCloud-35.0.3.0--x64.msi` |

### Tested (2026-11-27, on the dev PC, nothing installed)

| Test | Result |
|---|---|
| `powershell -File scripts\package.ps1 -Version 35.0` (full run) | exit 0 → `HeyCloud-35.0.3.0-x64.msi`, 75.6 MB, ProductName HeyCloud, Manufacturer HeyValue, ProductVersion 35.0.3.0, UpgradeCode {428A71CC-B73A-49B6-AA18-4CE3B296E0EE}, 2065 files, NotSigned |
| MSI tables (read-only) | LaunchCondition, Upgrade (legacy code), RegLocators, custom actions and their sequence (Migrate/Launch after InstallFinalize), shortcuts, HKLM keys, 6 new shell-extension CLSIDs and HeyCloud overlay names — as designed |
| Launch condition semantics (Installer.OpenPackage + AppSearch + EvaluateCondition, no install) | WINDOWSBUILD=26200 → allowed; condition with 99999 → refused; WINDOWSBUILD=9600 → refused (integer comparison, not string) |
| `msiexec /a` (admin extract to scratch, nothing registered) + start `heycloud.exe` with PATH = System32 only, no Qt/Craft variables, scratch `--confdir` | client runs, 81 modules loaded from the app dir, none from C:\CraftRoot; QML wizard renders. `heycloudcmd --version` → "HeyCloud version 35.0.3". Note: with the empty scratch config the wizard went straight to "Switch to your browser" (login flow started) — check in the Sandbox run. |

### Sandbox test results (Mircea, reported 2026-11-28) — HeyCloud 35.0.3.0 MSI

| Test | Result |
|---|---|
| Upgrade HeyValueCloud 3.4.2 → HeyCloud 35.0.3 | **PASS** — HeyValueCloud removed; the existing profile (account) was imported into HeyCloud |
| HeyCloud next to the official Nextcloud 35.0.3 client | **PASS** — both installed and running side by side |

Source: Mircea's report; the result files were not copied to `C:\heyvalue\build\35.0-package\sandbox-results`
on the dev PC. Not covered by this report: the actual refusal on an unsupported Windows build (launch-condition
semantics verified, see above).

Size: HeyCloud installs 247.7 MB vs 156.9 MB for the official 35.0.3 MSI — analysis and recommendations in
docs/size-comparison-35.0.3.md (≈70 MB unused files from the Craft collection, linker flags, missing Qt translations
and qt.conf, no third-party notices; official installer UI also in de/fr/it/es).

### Sandbox test kit (for re-runs)

`scripts/sandbox/heycloud-test.wsb` + `scripts/sandbox/sandbox-test.ps1` (syntax-checked, **not yet run**):
- phase `auto`: fresh install/run/uninstall; side by side with the latest official Nextcloud MSI (downloaded in the
  sandbox); HeyValueCloud 3.4.2 → HeyCloud with `msiexec /passive` (legacy removed, autostart moved, HeyCloud started).
- phases `legacy-manual` / `legacy-upgrade`: same upgrade with a real login + sync in 3.4.2 (account and folder preserved).
- Not covered automatically: the actual refusal on an old Windows (semantics verified above).

### Open

- Code signing: no certificate/token on the build PC. Two ways:
  - token on the build PC: `scripts\package.ps1 -CertThumbprint <sha1>` (written, untested).
  - **remote signer (sign kit)**: `powershell -File scripts\sign-kit\make-sign-kit.ps1 -Version 35.0` after package.ps1 →
    `C:\heyvalue\build\35.0-package\sign-kit\HeyCloud-<ver>-x64-sign-kit.zip` (89.5 MB for 35.0.3.0). The signer runs
    `sign-and-build.ps1 -CertThumbprint <sha1>` or `-SignCommand '<tool … {file}>'` (instructions in the kit's README.md):
    signs our 10 binaries (heycloud*.exe/dll, 3 shell-extension DLLs, NCMsiHelper64.dll) → links the MSI with WiX 3.14
    (new ProductCode) → signs the MSI → refuses to finish unless every signature is Valid → returns `out\` (MSI,
    SHA256SUMS.txt, sign-log.txt). Tested here without a certificate: `-DryRun` builds an MSI identical in identity and
    file count (2065) to package.ps1's; `-SignCommand` passes quoted paths and the safety check stops on unsigned files.
    Every signature is timestamped (default http://timestamp.digicert.com, alternative http://time.certum.pl via `-TimestampUrl`); the final check rejects
    unsigned or untimestamped files. `make-sign-kit.ps1` prints the zip's SHA-256 (also `<zip>.sha256` next to the zip)
    — send it to the signer separately (phone/Signal); the README makes them check it before unzipping, and the script
    lists the files to sign and asks for `YES`. Certificate: Certum EV (Hey Value Tech SRL, thumbprint
    4BFC5940B0E0411A63FD7F384D8971212E72CE06, valid until 2028-09-29; card or SimplySign). Before `YES`, sign-and-build.ps1
    looks up `-CertThumbprint` in `Cert:\CurrentUser\My` (also required with `-SignCommand`), shows Subject/Issuer/
    Thumbprint/NotAfter and stops if it is missing, expired/not yet valid, not code signing, or — RELEASE kits — the
    Subject lacks "Hey Value Tech SRL" or the EV policy 2.23.140.1.3 is missing (no skip option; the known thumbprint is
    shown as information only). Step 4 also requires every signature to come from that certificate.
    Tested 2026-12-01 with `-DryRun -CertThumbprint` (public certificates imported temporarily): the expired Sectigo
    certificate (legacy 3.4.2) is rejected; the Certum certificate passes. Not yet tested with real signing.
- Wordmark installer images.
- Size / packaging decisions 1-6 (Mircea, 2026-11-28): Qt translations + qt.conf, exclude list (scripts/package-exclude.txt) with a dependency gate, release link flags (scripts/release-flags.cmake) + per-release symbols, installer languages de/fr/it/es (no ro-RO for now), THIRD-PARTY-NOTICES.txt (scripts/third-party/). Details and implementation: docs/size-comparison-35.0.3.md.
## 13. TEST build 35.0.3.1 (2026-11-28) — not for distribution

**RETIRED (Mircea, 2026-11-29):** 35.0.3.1 is no longer used — its sign kit is not sent. The real test over 3.4.2, the signing rehearsal and the staging update test use the TEST build **35.0.3.90** (§14). The record below is kept for history.

**35.0.3.1 is a TEST build** (decided 2026-11-29): update URL `https://updates.heyvaluex.com/` (staging root), built
before the `-Release` switch existed. It will be installed over 3.4.2 in the Sandbox and signed by the colleague as a
**rehearsal of the signing process only** — the signed MSI must not be distributed or published in any feed.
The first release will be **35.0.3.2** (`-Release -UpdateUrl https://updates.heyvalue.com/cloud/`, CLAUDE.md
"Release checklist"). Its THIRD-PARTY-NOTICES.txt names the tag `heycloud-35.0.3.1`, which was renamed to the local
tag `heycloud-35.0.3.1-test` (never pushed) — irrelevant because the build is never distributed.

| Item | Value |
|---|---|
| Source commit | `969e7337c36a940770c8450957d6809a2d3a3502` (clean tree), local tag `heycloud-35.0.3.1-test` (renamed from `heycloud-35.0.3.1`; never pushed) |
| Command | `powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 1` → exit 0 |
| MSI | `C:\heyvalue\build\35.0-package\HeyCloud-35.0.3.1-x64.msi`, 63.2 MB, NotSigned |
| Identity | HeyCloud / HeyValue, ProductVersion 35.0.3.1, UpgradeCode {428A71CC-B73A-49B6-AA18-4CE3B296E0EE}, description "HeyCloud 35.0.3 (Git revision 969e733)" |
| Installer languages | x64;1033,1031,1036,1040,3082 (en-US + de/fr/it/es transforms) |
| Installed | 1938 files, 168.1 MB (was 247.7 MB; official Nextcloud 156.9 MB); no .pdb; qt.conf; 91 Qt/QtKeychain translation files; THIRD-PARTY-NOTICES.txt (21 components, source line with tag + commit) |
| Our binaries | /OPT:REF /OPT:ICF, no incremental linking: heycloud.exe 12.4 → 6.6 MB, heycloudcmd 7.8 → 3.5, heycloudsync 5.7 → 2.6, CfApiShellExtensions 1.7 → 0.4 MB |
| Update URL | https://updates.heyvaluex.com/ = staging root, TEST build (no updates.nextcloud.org) |
| Symbols | `C:\heyvalue\build\35.0-package\symbols-35.0.3.1\` (10 PDBs + BUILD-INFO.txt) |
| Checks on the dev PC | dependency gate passed; all 170 DLLs load from the payload; `msiexec /a` extract started with PATH = System32 only and language=de: German wizard, locked to cloud.heyvalue.com, Qt catalog loaded |
| Sign kit (TEST, for the signing rehearsal) | `C:\heyvalue\build\35.0-package\sign-kit\HeyCloud-35.0.3.1-x64-TEST-sign-kit.zip`, 62.6 MB, SHA-256 `1d54f8b0b49b3a166d73acabb92b944b66d01e6f373c037e44391c07342f2d84` (regenerated 2026-11-29 with the make-sign-kit.ps1 from commit 016f72d005: kind=test, update URL https://updates.heyvaluex.com/; dry run from the unzipped kit reproduces the same MSI). The earlier kit `HeyCloud-35.0.3.1-x64-sign-kit.zip` (SHA-256 c0e88b48…) was deleted, do not use it. |
| Still to do | Sandbox run (`heycloud-test.wsb`, phases auto + manual-checks), real signing via the kit, feed switch checklist |

## 14. TEST build 35.0.3.90 (2026-11-29) — not for distribution

Used for the real test over 3.4.2 (Sandbox), the signing rehearsal with the colleague and the staging update test.

| Item | Value |
|---|---|
| Source commit | `30e9f9fee9f4bc4b94f7151b2d61384fbd625714` (clean tree), local tag `heycloud-35.0.3.90-test` (never pushed) |
| Command | `powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 90` → exit 0 |
| MSI | `C:\heyvalue\build\35.0-package\HeyCloud-35.0.3.90-TEST-x64.msi`, 63.2 MB (66,297,856 bytes), NotSigned |
| Identity | HeyCloud / HeyValue, ProductVersion 35.0.3.90, UpgradeCode {428A71CC-B73A-49B6-AA18-4CE3B296E0EE}, ProductCode {D7D1E4CA-1332-40ED-9B80-52B71BEE54A6}, description "HeyCloud 35.0.3 (Git revision 30e9f9f)" |
| Installer languages | x64;1033,1031,1036,1040,3082 |
| Installed | 1938 files, 168.1 MB; no .pdb; qt.conf; 91 translation files; THIRD-PARTY-NOTICES.txt (tag heycloud-35.0.3.90-test + commit) |
| Update URL | `https://updates.heyvaluex.com/cloud/` (staging) — the only update URL in heycloud.exe, heycloudcmd.exe, heycloudsync.dll; build-info.json `release: false` |
| `heycloudcmd --version` | "HeyCloud version 35.0.3 (build 90) Git revision 30e9f9fee9f4…" |
| Symbols | `C:\heyvalue\build\35.0-package\symbols-35.0.3.90-TEST\` (11 files) |
| Sign kit | `C:\heyvalue\build\35.0-package\sign-kit\HeyCloud-35.0.3.90-TEST-x64-sign-kit.zip`, 62.6 MB, SHA-256 `9c61cc36ef41b6b2bdda2c23b6c98e16959179d7edd1fd6495fda0c4d289a346`; kind=test; signer's MSI = `HeyCloud-35.0.3.90-TEST-x64.msi`. Dry run from the unzipped kit reproduces the MSI (same size). Re-running make-sign-kit.ps1 refuses to overwrite it (tested). |

## 15. Linux AppImage (branch heyvalue/35.0-linux, Stage L)

Branch `heyvalue/35.0-linux` = heyvalue/35.0 + `linux:` commits. Windows-only files are untouched. Shared files
(NEXTCLOUD.cmake, mirall.desktop.in, theme/) change only inside `if(LINUX)` or in ways that don't affect Windows.
Output: AppImage only (Flatpak / .deb later).

### 15.1 How it is built

```bash
scripts/linux/build-appimage.sh                 # committed HEAD -> ~/heyvalue/build/35.0-linux/out
scripts/linux/build-appimage.sh --clean         # wipe the build dir first (tool cache ~/heyvalue/build/linux-tools kept)
scripts/linux/build-appimage.sh --worktree      # include uncommitted changes (dev only, revision marked -dirty)
scripts/linux/build-appimage.sh --update-url https://updates.heyvalue.com/ --build-number 1
```

- Upstream's own pipeline: the container and `admin/linux/build-appimage.sh` from `.github/workflows/linux-appimage.yml`.
  The wrapper copies the source (git archive of HEAD; `.tag` = commit) into `<build dir>/src`, touching only changed
  files so a kept build dir builds incrementally, then runs the upstream script in the container with
  `APPNAME=HeyCloud EXECUTABLE_NAME=heycloud BUILD_UPDATER=ON VERSION_SUFFIX= BUILDNR=<n>` and
  `-DAPPLICATION_UPDATE_URL=<url> -DNEXTCLOUD_DEV=OFF`.
- Output in `<build dir>/out`: `HeyCloud-35.0.3.<n>-TEST-x86_64.AppImage` (TEST, default) or
  `HeyCloud-35.0.3.<n>-x86_64.AppImage` (`--release`; never contains `-TEST`), `SHA256SUMS`, `BUILD-INFO.txt` (commit, image
  digest, tool URLs + hashes, update URL), `THIRD-PARTY-NOTICES.txt`, `appdir-files.txt` (AppDir inventory);
  build log in `<build dir>/logs/`.
- **Pinned inputs** (in `scripts/linux/build-appimage.sh`; update together):

| Input | Pin |
|---|---|
| Build image | `ghcr.io/nextcloud/continuous-integration-client-appimage-qt6@sha256:24966737e70a4d815aac38e8964e034aa3e3bc39a1cfaa60894c09629fcc151f` (= tag `client-appimage-el9-6.11.2-5`, the tag v35.0.3's workflow uses) |
| linuxdeploy | release `1-alpha-20251107-1`, SHA-256 `c20cd71e3a4e3b80c3483cef793cda3f4e990aca14014d23c544ca3ce1270b4d` |
| linuxdeploy-plugin-qt | release `1-alpha-20250213-1` (newest tag; deploys Qt 6.11.2 fine), SHA-256 `15106be885c1c48a021198e7e1e9a48ce9d02a86dd0a1848f00bdbf3c1c92724` |
| appimagetool | release `1.9.1`, SHA-256 `ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0` |

  Tools are verified on the host and again inside the container. Upstream downloads all three from "continuous"
  without checks.
- **Upstream script patch** (commit `linux: build-appimage.sh - …`, opt-in, unchanged behaviour without the env vars):
  `fetch_tool` with `*_URL` / `*_SHA256` / `TOOLS_DIR`, `CMAKE_EXTRA_ARGS`, `APPDIR_HOOK` (runs on the extracted
  AppDir before the final repack), `mkdir -p build-client`.
- `scripts/linux/build-appimage.sh` is matched by upstream's `.gitignore` pattern `build*` (like scripts/build.ps1);
  it was added with `git add -f` — changes to it are tracked normally.
- Build environment differs from Windows: **Qt 6.11.2** (from the upstream image) vs Qt 6.12 on Windows; KF6 6.29,
  QtKeychain 0.16.0, ICU 78.1, OpenSSL 3.6.5. Base = AlmaLinux 9 → **minimum glibc 2.34** → Ubuntu 22.04+,
  Debian 12+, Fedora 35+, RHEL/Alma/Rocky 9+. Needs FUSE (fusermount/fusermount3) or `--appimage-extract-and-run`.
- Bundled: the client, Qt + QML, KF6Archive/DBusAddons, QtKeychain + libsecret, OpenSSL, OpenVFS (`openvfs` FUSE
  driver + plugin) and the xcb/GL libraries upstream bundles. **No Wayland platform plugin** (same as upstream) → runs
  via XWayland on Wayland desktops. The Nautilus/Nemo/Caja extensions and Dolphin plugins are removed by upstream's
  script (an AppImage can't install them).

### 15.2 Third-party notices

`scripts/linux/appdir-hook.sh` → `scripts/linux/make-notices.py` (inside the build image) writes
`usr/share/doc/heycloud/THIRD-PARTY-NOTICES.txt` (+ a copy at the AppDir root and in `out/`). The build fails if any
ELF file in the AppDir is not covered:
- Craft libraries (`/root/linux-gcc-x86_64`) → `scripts/linux/components.json`; versions checked against the image's
  Craft `install.db`. Texts: `scripts/linux/licenses/` (fetched 2026-11-29 from each project's tag of the shipped
  version), else reused from `scripts/third-party/licenses/` when byte-identical to the Windows copy (Qt, KArchive,
  QtKeychain, Brotli, OpenSSL, bzip2, libb2, PCRE2, libpng, FreeType, HarfBuzz, libp11, zstd, KDSingleApplication),
  or the copy Craft installed with that version (ICU 78.1, xz 5.2.3, libjpeg-turbo 3.0.3).
- AlmaLinux 9 system libraries (xcb-*, libglvnd, libdrm, mesa-libgbm, libxkbcommon, libXau/libXext, fuse3-libs,
  libselinux, libgomp) → `rpm -qf`, grouped by source RPM, texts from installed `%license` files; for six RPMs that
  carry no license file, `components.json` → `systemTexts` (`licenses/rpm/`, keyed by source RPM + version, so an
  image update with other RPM versions fails until the texts are refreshed).
- A library name that exists in the Craft root must be in components.json even if EL9 has an RPM of the same name
  (linuxdeploy takes the Craft copy first).
- Result for 35.0.3: 170 ELF files, 31 components + 16 EL9 source packages (47 entries).
- **OpenVFS is GPL-3.0-only.** The client is GPL-2.0-or-later, so the AppImage as a whole is distributed under GPLv3
  terms (noted in the notices). Upstream's Nextcloud AppImage ships the same.

### 15.3 Linux identity (does not collide with the official Nextcloud client)

| Item | Nextcloud | HeyCloud |
|---|---|---|
| Application ID / .desktop / hicolor icon | `com.nextcloud.desktopclient.nextcloud` | `com.heyvalue.cloud.desktopclient` (`LINUX_APPLICATION_ID` = rev domain, NEXTCLOUD.cmake) |
| Icon source | `theme/colored/com.nextcloud.desktopclient.nextcloud-icon.svg` | `theme/colored/com.heyvalue.cloud.desktopclient-icon.svg` (= HeyCloud-icon.svg) |
| Executable / data dir | `nextcloud`, `share/nextcloud` | `heycloud`, `share/heycloud` |
| Config dir | `~/.config/Nextcloud/nextcloud.cfg` | `~/.config/HeyCloud/heycloud.cfg` |
| Autostart | `~/.config/autostart/Nextcloud.desktop` | `~/.config/autostart/HeyCloud.desktop` (`Exec="<path of the AppImage>" --background`) |
| systemd user unit (distro packages only) | `com.nextcloud.desktopclient.nextcloud.service` | `com.heyvalue.cloud.desktopclient.service` |
| D-Bus org domain (single instance, KDBusService) | `desktopclient.nextcloud.com` | `desktopclient.cloud.heyvalue.com` |
| Socket API | `$XDG_RUNTIME_DIR/Nextcloud/socket` | `$XDG_RUNTIME_DIR/HeyCloud/socket` |
| Nautilus/Nemo/Caja extension | `syncstate-Nextcloud.py` | `syncstate-HeyCloud.py` (class names renamed by setappname.sh) |
| Dolphin plugins | `nextclouddolphin*` | `heyclouddolphin*` |
| Keychain service (libsecret) | `Nextcloud` | `HeyCloud` (`Theme::appName()`) |
| Shell emblem icons | `Nextcloud_ok.png` … | `HeyCloud_ok.png` … |
| URL scheme | `nc` | `nc` (decided, unchanged) |
| Libraries / VFS plugins | `libnextcloudsync`, `nextcloudsync_vfs_*` | `libheycloudsync`, `heycloudsync_vfs_*` |

Other changes:
- `.desktop` "Quit" action now uses the application icon (upstream pointed at a non-existent `<executable>` icon).
- **No account import on Linux**: `DISABLE_ACCOUNT_MIGRATION ON` inside `if(LINUX)` (NEXTCLOUD.cmake). Neither the
  official Nextcloud client (`~/.config/Nextcloud`) nor ownCloud 2.x configs are read. Windows keeps D1.
- Same as Windows: name/vendor/colours, enforced server URL + D3 lock patch, Sign up / Self-host hidden, help URL,
  update URL, plain version 35.0.3, About without the git revision (D7).

### 15.4 Updater on Linux (decided: keep upstream behaviour)

`PassiveUpdateNotifier`: same request as Windows with `platform=linux` (no `msi`, plus `client=<base64 lsb_release>`
when available), same XML; only `version`/`versionstring`/`web` are used. A newer version → one notification +
a link in Settings → Info; nothing is downloaded or installed. Server contract and test procedure:
docs/update-server.md §9. Observed request (WSL test):
`https://updates.heyvaluex.com/?client=…&version=35.0.3.0&platform=linux&osRelease=ubuntu&osVersion=24.04&kernelVersion=6.18.58.1-microsoft-standard-WSL2&oem=HeyCloud&buildArch=x86_64&currentArch=x86_64&versionsuffix=&channel=stable`.

### 15.5 Tests (WSL2 Ubuntu 24.04 + WSLg, 2026-11-29)

AppImage run with throw-away `XDG_CONFIG_HOME`/`XDG_DATA_HOME`/`XDG_CACHE_HOME` (nothing written to the real home),
`--logdebug --logfile`. Screenshots via PowerShell PrintWindow; clicks via xdotool in a throw-away container on the
WSLg X socket. Without a tray (WSLg), starting the AppImage a second time opens Settings in the running instance.

| Check | Result |
|---|---|
| AppImage starts (FUSE via fusermount3) | OK, X11/XWayland (no Wayland plugin, as upstream) |
| Window title / wizard | "HeyCloud"; page "Log in to HeyCloud", server field pre-filled `https://cloud.heyvalue.com`, read-only; no Sign up / Self-host; no "Nextcloud" text |
| Login | Login Flow v2 against cloud.heyvalue.com succeeded (app password for user `cloudadmin`); stopped at the sync-options page, no folder synced |
| Hosts contacted (whole log) | only `cloud.heyvalue.com` and `updates.heyvaluex.com` |
| `--overrideserverurl https://example.com` | refused: "--overrideserverurl cannot be used: this client only connects to https://cloud.heyvalue.com", exit |
| Account import | "is migration disabled? 1", no import |
| German UI (`LANG=de_DE.UTF-8`) | "Anmelden bei HeyCloud", "Serveradresse", "Proxy-Einstellungen" |
| Settings → Info / Legal notice | "HeyCloud Desktop Client Version 35.0.3" (no git revision); legal notice keeps Nextcloud/ownCloud copyright + GPL, "supplied by HeyValue" |
| Autostart | `HeyCloud.desktop`, Exec = AppImage path, Icon = application ID; rewritten after a version change (`applyMigrationDefaults`) |
| Update check, newer version | test build (`--build-dir ~/heyvalue/build/35.0-linux-updtest --update-url http://127.0.0.1:8080/`), local server answering `<version>35.0.4.0</version>` + `<web>`: log "Client is on older version", Settings → Info "New HeyCloud 35.0.4 is available. Please open https://heyvalue.com/heycloud/download#linux to download the update." |
| Update check, up to date | server answering `<owncloudclient/>`, "Check Now": log "Client is on latest version!", "No updates available. Your installation is the latest version." |
| Release build | `scripts/linux/build-appimage.sh --clean` from commit 84f48b934f → exit 0 in 3 min 38 s; `HeyCloud-35.0.3.0-x86_64.AppImage` 63.1 MB, SHA-256 `1c03f18db02d88a4ec24ce983b71403d41c03222e5c5c60d7cb8af9f58db635f` (`sha256sum -c SHA256SUMS` OK); notices inside the AppImage |
| AppImage contents | `com.heyvalue.cloud.desktopclient.desktop` + icon; no `nextcloud.com` / `updates.nextcloud.org` in heycloud / libheycloudsync; 64 client + 74 Qt translations |

Harmless log line at every start: "Parsing array of server urls from APPLICATION_SERVER_URL failed" (upstream debug
output: the URL is first tried as a JSON list).

### 15.6 Open (Linux)

- **Needs a real Linux desktop VM** (GNOME + KDE): tray icon, notifications, autostart at login, Nautilus/Dolphin/Caja/
  Nemo integration (only with distro packages — the AppImage doesn't ship it), keychain (libsecret / KWallet),
  side by side with the official Nextcloud AppImage (both running, separate config/socket/D-Bus).
- **updates.heyvaluex.com answers with a 301 to itself** (Cloudflare redirect loop, seen 2026-11-29); the client
  doesn't follow redirects for the check → "Could not check for updates" on all platforms until the server answers
  200 + XML (docs/update-server.md).
- Only the 512 px icon is inside the AppImage (upstream linuxdeploy behaviour).
- AppImage not signed (no GPG signature / no zsync update info) — by decision.
- Flatpak / .deb: later. Then fix upstream's `shell_integration/nautilus/setappname.sh`: it replaces every
  "Nextcloud" in syncstate.py, including the SPDX copyright line ("Nextcloud GmbH" → "HeyCloud GmbH"). Not relevant
  for the AppImage (extensions not shipped).
- Revoke the test app password created during the WSL login test (cloud.heyvalue.com → Settings → Security →
  Devices & sessions, entry for the HeyCloud WSL client).

## 16. RELEASE 35.0.3.2 (2026-12-01) — sent for signing

First release build (production update URL). Windows MSI and Linux AppImage come from the same release source.

| Item | Value |
|---|---|
| Release tag (not created yet) | `heycloud-35.0.3.2` → **`5e4b6f1f809068619cb932c32a5eff749a8a33c9`** = merge of `f45eec3` (heyvalue/35.0) + heyvalue/35.0-linux. Created only after the signed MSI is verified (CLAUDE.md "Release checklist", steps 8–9) |
| MSI source commit | `f45eec345703bbebe2b89b966ade5ffe807205a9` = first (direct) parent of `5e4b6f1`; clean tree; Windows-equivalent to `5e4b6f1` (below) |
| Command | `powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 2 -Release -UpdateUrl https://updates.heyvalue.com/cloud/` → exit 0 |
| MSI (unsigned) | `C:\heyvalue\build\35.0-package\HeyCloud-35.0.3.2-x64.msi`, 66,297,856 bytes, SHA-256 `8c9c91cc6332a4dc961fd0fb4618256d658ed2d2211aefd748a9ac4df92e0172`. The signer re-links the MSI from the kit (new ProductCode), so the signed MSI has its own SHA-256 (`out\SHA256SUMS.txt`) |
| Identity | HeyCloud / HeyValue, ProductVersion 35.0.3.2, UpgradeCode {428A71CC-B73A-49B6-AA18-4CE3B296E0EE} (legacy, D1), ProductCode {2628BEF7-BF51-415C-9D15-F45F80398714} (unsigned MSI), description "HeyCloud 35.0.3 (Git revision f45eec3)" |
| Installer languages | x64;1033,1031,1036,1040,3082 |
| Installed | 1938 files, 168.1 MB; no .pdb; qt.conf; 91 translation files; THIRD-PARTY-NOTICES.txt (tag heycloud-35.0.3.2 + commit f45eec3) |
| Update URL | `https://updates.heyvalue.com/cloud/` (production) — the only update URL in every heycloud*.exe/dll; build-info.json `release: true`; no `heyvaluex` and no `-TEST` in any harvested binary |
| `heycloudcmd --version` | "HeyCloud version 35.0.3 (build 2) Git revision f45eec345703…" |
| Symbols | `C:\heyvalue\build\35.0-package\symbols-35.0.3.2\` (11 files) |
| Sign kit (RELEASE) | `C:\heyvalue\build\35.0-package\sign-kit\HeyCloud-35.0.3.2-x64-sign-kit.zip`, 65,665,990 bytes, SHA-256 `01a02820bf2f720dffa4049212fd32cd216bc7fbd7a0c9059cc93e2a3e2004f4`; kind=release; signer's MSI = `HeyCloud-35.0.3.2-x64.msi`; certificate checks: Certum EV, Hey Value Tech SRL (§12 Open). Sent for signing |
| AppImage | built in WSL from `5e4b6f1`, SHA-256 `74eeb6d869d44be959dcd8929b7c4c995873d98bb696f25d9a2bbae28534831f` (details: heyvalue/35.0-linux session, §15) |
| Still to do | signed MSI back → signature checks, Sandbox run over 3.4.2, tag `heycloud-35.0.3.2` on `5e4b6f1`, push the tag (ask first), production feed |

**Why the MSI from `f45eec3` stands for `5e4b6f1` (checked 2026-12-01).** `git diff f45eec3 5e4b6f1` without `*.md`,
`scripts/linux/` and `admin/linux/` touches only:
- `NEXTCLOUD.cmake`: `DISABLE_ACCOUNT_MIGRATION ON` and `APPLICATION_ICON_NAME` are inside `if(LINUX)`.
  `LINUX_APPLICATION_ID` (`com.heyvalue.cloud.desktopclient.heycloud` → `com.heyvalue.cloud.desktopclient`) is set
  **outside** `if(LINUX)`. On Windows it only reaches `QGuiApplication::setDesktopFileName()` (src/gui/application.cpp:273),
  which Windows does not read: no binary in the Windows harvest (incl. platforms\qwindows.dll) imports
  `QGuiApplication::desktopFileName`; its other uses (systemd unit, `.desktop` file, FDO notifications,
  utility_unix.cpp) are Linux-only.
- `mirall.desktop.in`: configured only when `NOT WIN32` (src/gui/CMakeLists.txt:886).
- `theme/colored/com.heyvalue.cloud.desktopclient-icon.svg`: used only when `APPLICATION_ICON_NAME` is the rev domain
  (Linux); Windows uses `HeyCloud-icon.svg` (theme.qrc.in, src/gui/CMakeLists.txt globs `*-HeyCloud-icon*`).

So a Windows build from `5e4b6f1` behaves identically. It is not byte-identical: heycloud.exe would contain the
other desktop-file-name string and Git revision `5e4b6f1` (and every MSI gets a new ProductCode anyway).
`5e4b6f1..c9e5f2d` is docs only (BRANDING.md, docs/update-server.md).

---

## 17. macOS (branch heyvalue/35.0-macos, stages MA–ME)

Rules, identifiers and stages: CLAUDE.md "macOS". Shared-file changes waiting for the merge:
docs/macos-pending-shared.md. Test checklist (Intel Mac x86_64 + arm64 VM): docs/macos-test-checklist.md.
Build Mac: Mac mini M4, macOS 26.7.2, Xcode 27.1, Swift 6.4. Build output on /Volumes/DATA/heyvalue-build/35.0-macos.

### 17.1 Legacy HeyValueCloud 3.4.2 on macOS (inventory 2026-12-01, read-only)

| Item | Value |
|---|---|
| pkg | `~/heyvalue/ref/build/HeyValueCloud-3.4.2-qt5.15.2-0git.pkg` (Packages 1.2.10), signed Developer ID Installer 55XVMNHV6T, notarized |
| pkg identifier / bundle ID | `com.heyvaluecloud.desktopclient` (version 3.4.2.0), payload `/Applications/HeyValueCloud.app` only |
| Executable | `HeyValueCloud` (x86_64 only), `heyvaluecloudcmd`; Qt 5.15.2 |
| Signing | Developer ID Application 55XVMNHV6T, hardened runtime; entitlements only disable-library-validation + disable-executable-page-protection; **not sandboxed, no app group** |
| Updater | none (BUILD_UPDATER OFF, no Sparkle). Passive notifier asks `https://cloud.heyvalue.com/cloud-download/` (old XML format) |
| Finder extension | `com.heyvaluecloud.desktopclient.FinderSyncExt` — shipped **without executable** (never worked) |
| Socket | `com.heyvaluecloud.desktopclient.socketApi` (QLocalServer, no group container) |
| Config | `~/Library/Preferences/HeyValueCloud/heyvaluecloud.cfg` (+ cookies0.db, sync-exclude.lst, logs/) |
| Credentials | login keychain, service `HeyValueCloud` |
| Login item | LSSharedFileList session login item (no LaunchAgent) |
| Other | `~/Library/Application Support/HeyValueCloud`, `~/Library/Caches/HeyValueCloud`, Finder sidebar favourite of the sync folder |
| Scripts | preinstall: `killall heyvaluecloud HeyValueCloud`; postinstall: pluginkit -a / -e use for the appex |

Legacy source `~/heyvalue/ref/src-3.4.2/desktop` (plain copy, not git): no macOS-specific source changes vs upstream
v3.4.2 (only NEXTCLOUD.cmake values, theme icons, installer background, About/legal text edits — see §7.1).

### 17.2 macOS identity (built and checked, see 17.4)

| | Upstream 35.0.3 | HeyCloud |
|---|---|---|
| App bundle ID | com.nextcloud.desktopclient | com.heyvalue.cloud.desktopclient |
| Finder extension | com.nextcloud.desktopclient.FinderSyncExt | com.heyvalue.cloud.desktopclient.FinderSyncExt |
| FinderSync broker (login item) | NKUJUXUJ3B.com.nextcloud.desktopclient.FinderSyncBroker | 55XVMNHV6T.com.heyvalue.cloud.desktopclient.FinderSyncBroker |
| App group | NKUJUXUJ3B.com.nextcloud.desktopclient | 55XVMNHV6T.com.heyvalue.cloud.desktopclient |
| DEVELOPMENT_TEAM | NKUJUXUJ3B | 55XVMNHV6T (NEXTCLOUD.cmake, Apple only) |
| SUPublicEDKey | c3RcfDWD…tU= (Nextcloud) | 6A/mVDxnRqAc2zxyrKJLv/vvvInBis1FM+qG7D5JqFo= (`SPARKLE_PUBLIC_ED_KEY`) |
| SUPublicDSAKeyFile / dsa_pub.pem | present | removed |
| App icon | AppIcon.icon (Nextcloud) | AppIcon.icon = #FE6540 + logo-white.svg (Icon Composer; AppIcon.icns fallback) |
| File Provider ext. | — (module OFF) | reserved .FileProviderExt / .FileProviderUIExt, module OFF (decided) |

Not changed (internal, process-local, not visible): QML module URI `com.nextcloud.desktopclient`, logging categories
`com.nextcloud.*`, dispatch queue label `com.nextcloud.FinderSync.XPCQueue`. Same as on Windows.

### 17.3 Stage MC commits (2026-12-01)

| Commit | Change |
|---|---|
| d569546e6a | HeyCloud Icon Composer app icon, used for HeyCloud and HeyCloudDev (no Nextcloud fallback) |
| 6761aa983a | DEVELOPMENT_TEAM 55XVMNHV6T; SUPublicEDKey from SPARKLE_PUBLIC_ED_KEY; no dsa_pub.pem; NSLocalNetworkUsageDescription without "Nextcloud" (app + File Provider) |
| 8f156d10ab | Legacy replacement: pre_install quits/unregisters/removes HeyValueCloud + forgets receipt; container-migration.plist moves `~/Library/Preferences/HeyValueCloud`; post_install starts HeyCloud as the console user |
| 3df4fcab01 | Installer background from branding/installer/macos-background.svg |
| 899a982799 | Sparkle public key |
| 1e81612a7a | pkg scripts log user-context pluginkit/open results (launchctl asuser + sudo -u, never root) |

Legacy migration path (sandboxed HeyCloud): first launch → macOS moves `~/Library/Preferences/HeyValueCloud` into
`~/Library/Containers/com.heyvalue.cloud.desktopclient/Data/Library/Preferences/HeyValueCloud` → the D1 migration
(migration.cpp, `<config dir>/../HeyValueCloud/heyvaluecloud.cfg`) imports account + folders (localPath, journalPath)
→ the user re-approves each sync folder once (security-scoped bookmark). Expected: one browser re-login (keychain item
of the old app). To be confirmed by the VM/Intel tests.

### 17.4 Stage MA / MC builds (2026-12-01, arm64, `--dev`, unsigned / ad-hoc)

Command: scratch helper `stage-ma.sh <arch>` (now `scripts/macos/build-app.sh --dev`) = `swift run mac-crafter build <src> --build-path <build>/<label>-<arch>
--arch <arch> --dev [--app-name HeyCloud] --kde-blueprints-git-ref stable-35.0
--client-blueprints-git-url https://github.com/mdobra/heyvalue-craft-blueprints.git --client-blueprints-git-ref heyvalue/stable-35.0`,
Python 3.12 (Homebrew, arm64), watchdog stops the build below 20 GB free on /Volumes/DATA.
Craft pinned by craftmaster.ini (Qt 6.11.2, Nextcloud binary cache): ~8 min per build, 4.4 GB per build root.

| Build | Source | Result | App | Zip (SHA-256) |
|---|---|---|---|---|
| baseline-arm64 | v35.0.3 (809fadb791), worktree ~/heyvalue/desktop-35.0-baseline | exit 0, 20:56–21:04 | product/NextcloudDev.app, 177 MB, arm64 | NextcloudDev-35.0.3-baseline-arm64.zip, 63 MB, e56d055f…88e3f4 |
| branded-arm64 | heyvalue/35.0-macos 1e81612a7a | exit 0, –21:13 | product/HeyCloudDev.app, 177 MB, arm64 | HeyCloudDev-35.0.3-branded-1e81612-arm64.zip, 64 MB, 274854ef…e3c142 |

Checked in the branded bundle: identifiers and key per 17.2, CFBundleVersion 35.0.3.0, LSMinimumSystemVersion 13.0,
container-migration.plist = [HeyCloudDev, HeyValueCloud], no `NKUJUXUJ3B`, no Nextcloud Sparkle key, no dsa_pub.pem,
`codesign --verify --deep --strict` OK (ad-hoc). Not launched on the build Mac (decided); window / wizard / icon checks
run in the VM and on the Intel Mac (checklist §1).

Deviations / notes for Stage MD:
- mac-crafter `--dev` returns early after the dSYM step (extension dSYMs are looked up in `…/MacOSX/RelWithDebInfo`,
  xcodebuild writes `Debug`) and never copies the app to `product/` although it exits 0. The app is taken from
  `<build>/macos-clang-arm64/build/nextcloud-client/image-RelWithDebInfo-master/` instead (copied with `ditto`).
- The main binary keeps two absolute LC_RPATHs into the build root; remove them (`install_name_tool -delete_rpath`)
  before signing.
- `macdeployqt` "Cannot resolve rpath" and one "codesign verification error" on the intermediate `work/build/bin` app
  appear in upstream's baseline too; the installed app resolves everything via `@loader_path/../Frameworks`.
- CFBundleVersion is `35.0.3.0`: TEST/RELEASE builds must set the build number (35.0.3.N) — it is also the
  appcast's `sparkle:version`.

x86_64 builds (same helper, `arch -x86_64`, python.org Python 3.12.10 universal2 by absolute path, only on the build
process's PATH; the default `python3` stays Homebrew 3.15):

| Build | Source | Result | Build root |
|---|---|---|---|
| baseline-x86_64 | v35.0.3 (809fadb791) | exit 0, 22:14–22:30 (Rosetta, ~2× arm64) | 4.3 GB |
| branded-x86_64 | heyvalue/35.0-macos 716096f5c9 (= 1e81612a7a + docs) | exit 0, 22:30–22:52 | 4.5 GB |

Universal merge (now `scripts/macos/make-universal.sh --adhoc`: `admin/osx/make_universal.py <x86_64.app> <arm64.app> <out>`, then: every Mach-O checked with
`lipo -archs`, ad-hoc re-sign inside-out for the test copies, `codesign --verify --deep --strict`, zip):

| Universal app | Size | Mach-O | Zip (SHA-256) |
|---|---|---|---|
| universal/baseline/NextcloudDev.app | 329 MB | 145, all x86_64+arm64 | NextcloudDev-35.0.3-baseline-universal.zip, 129 MB, 38a36a6d…84e6c7 |
| universal/branded/HeyCloudDev.app | 329 MB | 145, all x86_64+arm64 | HeyCloudDev-35.0.3-branded-universal.zip, 128 MB, 6a2441ba…d85dea |

Total on /Volumes/DATA: 19 GB for 4 build roots + universal; 446 GB free.

More notes for Stage MD:
- make_universal.py only *prints* "Could not merge" and continues. The 5 Sparkle.framework binaries (Autoupdate,
  Sparkle, Updater, Downloader.xpc, Installer.xpc) always "fail" because the Sparkle release is already universal
  (`lipo: same architectures`); the copied arm64-build file is correct. Any other failure must stop the build:
  check every Mach-O with `lipo -archs` afterwards.
- After the merge the main binary has 4 absolute LC_RPATHs (2 per architecture build root) + `@loader_path/../Frameworks`;
  remove the absolute ones before signing.
- lipo invalidates the bundle seal: sign after merging (inside-out), never before.
- xcodebuild (FinderSync targets) writes ~500 MB per source tree to `~/Library/Developer/Xcode/DerivedData`
  (`NextcloudIntegration-*`) on the internal disk; upstream CMake passes no `-derivedDataPath`.

### 17.5 Stage MD — scripts/macos/build-pkg.sh (written 2026-12-02, dry run only; nothing signed/notarized yet)

Blocked only by the Developer ID certificates (PLA accepted 2026-12-01; Application certificate to be issued from a
CSR made on the build Mac, Installer certificate likewise). Packages is installed (/usr/local/bin/packagesbuild).

| Step | What |
|---|---|
| preflight | build number (TEST 90+ / RELEASE 1–89), update URL rules, clean + pushed tree (RELEASE), no tag `heycloud-<ver>-macos[-test]`, no existing work/out/export dir, tools, both signing identities in the keychain (names only), ≥ 20 GB free |
| 1 build | `build-app.sh --pkg` arm64 + x86_64 with `-DMIRALL_VERSION_BUILD=N -DAPPLICATION_UPDATE_URL=URL` (Craft `nextcloud-client.args`) |
| 2 check + merge | CFBundleVersion = a.b.c.N, bundle ID, exactly one baked update URL = the expected one; `make-universal.sh` (unsigned) |
| 3 load paths | drop the unused `Contents/MacOS/lib*sync*` copies (install name in Frameworks; they reference build-root libcrypto/ssl/KF6Archive/libp11), delete absolute LC_RPATHs per slice, absolute install names → `@rpath/<name>` (liblzma), then every dependency must be /usr/lib, /System or resolve in the bundle |
| 4 entitlements | CMake-generated app / FinderSyncExt / FinderSyncBroker entitlements: lint, no get-task-allow, sandbox on, app group 55XVMNHV6T.com.heyvalue.cloud.desktopclient; only FinderSyncExt.appex allowed (File Provider OFF) |
| 5 sign | inside-out, `codesign --force --timestamp --options runtime`, no `--deep`: loose Mach-O (dylibs, Qt plugins, heycloudcmd, Sparkle Autoupdate) → nested bundles deepest first (Sparkle XPC/Updater preserve their entitlements, broker + appex with theirs, frameworks) → app with app entitlements |
| 6 verify | `codesign --verify --deep --strict`, per Mach-O: universal, TeamIdentifier 55XVMNHV6T, timestamp, runtime flag, Developer ID authority |
| 7 pkg | packagesbuild (`-F` stage dir as payload reference, like upstream) → productsign (Installer identity) → `pkgutil --check-signature` |
| 8 notarize | `notarytool submit --keychain-profile heycloud-notary --wait`, require Accepted, save log → `stapler staple` + `validate` |
| 9 verify pkg | `spctl -a -t install` = Notarized Developer ID; expand the pkg and repeat step 6 + `spctl -a -t exec` on the app inside |
| 10 outputs | `<pkg>.tbz` (tar -cjf, relative name), `sign_update --account heycloud` only with `--sparkle-sign` (keychain dialog possible) else printed, SHA256SUMS.txt, BUILD-INFO.txt |
| 11 tag/export | TEST: local tag `heycloud-<ver>-macos-test`; RELEASE: tag command printed only (after the tests); `--export` → ~/heyvalue/releases/macos/<ver>[-TEST]/ |

Tested without certificates: dry runs (TEST .90: 2 expected problems = missing identities); 10 guard-rail cases
rejected (TEST number < 90, RELEASE ≥ 90, RELEASE without / with staging / without trailing slash URL, TEST with
production URL, `--skip-build` on RELEASE, missing build number, unknown version, RELEASE from a dirty tree);
step 3 run on a copy of the branded universal dev app: 145 → 143 Mach-O, no absolute rpaths / install names left,
all dependencies resolve, all still universal.

Open: certificates → first TEST pkg 35.0.3.90, VM/Intel tests (checklist), installer texts in macosx.pkgproj
(check in the first pkg), Sparkle update test .90 → .91.
