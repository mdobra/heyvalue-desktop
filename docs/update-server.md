# HeyCloud update server — client-side contract

This file describes only what the **clients** send and expect. The servers themselves (feed files, Nginx config,
Cloudflare, deploy docs) live in the separate repository **heyvalue-update-server**.

| | Base URL compiled into the client | Built with |
|---|---|---|
| **Production** | `https://updates.heyvalue.com/cloud/` | `scripts\package.ps1 -Release -UpdateUrl https://updates.heyvalue.com/cloud/` (only these builds are distributed) |
| **Staging** | `https://updates.heyvaluex.com/cloud/` | default of build.ps1 / package.ps1 / NEXTCLOUD.cmake = TEST builds |
| Staging, root | `https://updates.heyvaluex.com/` | early TEST builds 35.0.3.0 and 35.0.3.1 |

Both hosts: Cloudflare in front of plain Nginx serving static files (decided by Mircea 2026-11-29). Guards and the
release checklist: BRANDING.md §4.1, CLAUDE.md "Release checklist". A release build has **no runtime override** of the
URL (BRANDING.md §4.2).

Status: written in Stage B from the **v35.0.3** client source (branch heyvalue/35.0). The 4.0 and 3.17 clients
have not been inspected yet; this file gets a per-version section in Stage E. Line numbers are v35.0.3.

## 1. What the client sends

Base URL = CMake cache `APPLICATION_UPDATE_URL` (`-UpdateUrl`, see the table above). The client appends a query
string (`src/gui/updater/updater.cpp:60-108`) directly to the base URL — so the base must end in `/`
(`…/cloud/?version=…`; `…/cloud?version=…` would get a 301 from Nginx, which the check does not follow):

```
GET https://updates.heyvalue.com/cloud/?version=35.0.3.2&platform=win32&osRelease=windows&osVersion=11
    &kernelVersion=10.0.26200&oem=HeyCloud&buildArch=x86_64&currentArch=x86_64
    &versionsuffix=&channel=stable&msi=true
```

| Parameter | Meaning | Values to expect |
|---|---|---|
| `version` | client version, 4 parts `MAJOR.MINOR.PATCH.BUILD` (`VERSION.cmake:51`) | `35.0.3.0`, `4.0.10.0`, `3.17.5.0` (BUILD = `MIRALL_VERSION_BUILD`, 0 unless set) |
| `platform` | OS family | `win32`, `macos`, `linux` |
| `osRelease`, `osVersion`, `kernelVersion` | `QSysInfo` values | e.g. `windows`, `11`, `10.0.26200` |
| `oem` | `APPLICATION_SHORTNAME` | `HeyCloud` (`HeyCloudDev` for dev builds) |
| `buildArch`, `currentArch` | CPU architecture | `x86_64`, `arm64` |
| `versionsuffix` | `MIRALL_VERSION_SUFFIX` | empty for releases; upstream default is `daily` |
| `channel` | update channel | **always `stable` for branded builds** (`configfile.cpp:783-852`) |
| `msi` | Windows only | `true` |
| `sparkle`, `fileprovider` | macOS only | `true` |
| `client` | Linux only: base64 of `lsb_release -a` | — |

Headers: `User-Agent: Mozilla/5.0 (Windows) mirall/35.0.3 (HeyCloud, windows-10.0.26200 ClientArchitecture: x86_64 OsArchitecture: x86_64)`,
`Accept: */*`, `X-Request-ID: <uuid>`. Plain GET, no credentials, 30 s timeout.
Frequency: 3 s after start, then every 10 h (`updateCheckInterval`).

## 2. What the server must answer

HTTP **200** with XML, root `<owncloudclient>` (`src/gui/updater/updateinfo.cpp:236-288`):

**Update available** (Windows):
```xml
<?xml version="1.0" encoding="UTF-8"?>
<owncloudclient>
  <version>35.0.4.1</version>
  <versionstring>HeyCloud 35.0.4</versionstring>
  <web>https://heyvalue.com/heycloud/download</web>
  <downloadurl>https://updates.heyvalue.com/cloud/files/HeyCloud-35.0.4.1-x64.msi</downloadurl>
</owncloudclient>
```

**Up to date:**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<owncloudclient/>
```

Rules:
- `version` is compared numerically, 4 parts packed (`updater.cpp:154-174`). An update is offered only when it is
  **greater** than the client's own `version` parameter. Missing parts count as 0.
- `version` must equal the **real** 4-part version of the MSI being offered. After installing, the client compares
  its new version with `version`; if lower, it shows "Update Failed" on every start (`ocupdater.cpp:512-535`).
- `downloadurl`: path must end in `/<filename>.msi`, **no query string or fragment** — the client saves the file
  under the last path segment (`ocupdater.cpp:297-341`). Redirects for the download are followed (https only).
  If `downloadurl` is empty the client only shows "New version available" with a button that opens `web`.
- `web`: page opened by "Get update" / shown when the download fails.
- `versionstring`: text shown to the user.
- Unknown elements (e.g. `<signature>`) are ignored. **The client does not verify any signature or hash** of the
  downloaded MSI — use HTTPS and Authenticode-sign the MSI.
- **The check request must not be redirected** — the client does not follow redirects for it
  (`src/libsync/accessmanager.cpp:113-118`) and treats the result as "could not check for updates".
- Empty body, invalid XML or a network error → "Could not check for new updates." (not an error dialog).

## 3. What the feed must decide (implemented in heyvalue-update-server)

Inputs worth using: `platform`, `oem`, `version`, `msi`. Everything else is informational. Branded clients always
send `channel=stable`, so channels can't separate audiences — staging vs. production is the host name.

```
if oem != HeyCloud                    -> <owncloudclient/>
if platform == win32                  -> update XML for the newest MSI if its version > client version, else <owncloudclient/>
macOS (sparkle=true)                  -> out of scope (Sparkle appcast, needs our own EdDSA key)
linux                                 -> web-only answer, see §9 (the AppImage never downloads or installs)
```

With static files the server cannot compare versions: it always returns the same XML for a path, and the **client**
decides (offers the update only if `<version>` is greater than its own). That is enough as long as each feed file
names one MSI. All three lines (35.0 / 4.0 / 3.17) share the MSI UpgradeCode, so any newer MSI upgrades in place;
which line a client should move to is a server-side decision (open, ask Mircea).
## 4. Testing without the real server

1. Serve a static file locally, e.g. `python -m http.server 8080` in a folder with `index.html` containing the XML
   above (the client calls `http://127.0.0.1:8080/?version=…`; a static server ignores the query and returns
   `index.html`). Use the Craft Python (`C:\Python312-x64`), not the system Python.
2. Dev build: `$env:OCC_UPDATE_URL = "http://127.0.0.1:8080/"` before starting the client (works only for
   `NEXTCLOUD_DEV` builds, `updater.cpp:50-52`). Non-dev build: `scripts\build.ps1 -NoDev -UpdateUrl http://127.0.0.1:8080/` (a TEST build; `-Release` refuses this URL).
3. Settings → About/Info → "Check for updates". Expect "update available" with `version` higher than the build,
   "No updates available…" with `<owncloudclient/>`.

## 5. Upstream reference implementation

Nextcloud's own updater server is **github.com/nextcloud/client_updater_server** (PHP; referenced in
`src/libsync/configfile.h:219`). We don't use it (static Nginx feeds instead); it remains a reference for the
response format.

## 6. Hosts and migration

- The URL is compiled in; a client asks the same URL forever. Only `-Release` builds (production URL) are
  distributed, so production clients never need a host migration.
- Staging must keep answering at `https://updates.heyvaluex.com/` (root) only while the early TEST builds
  35.0.3.0 / 35.0.3.1 are still installed somewhere for testing; all later test builds use `/cloud/`.
- If a host ever changes again: the **check** does not follow redirects (a 301 makes the client report "Could not
  check for new updates"), so the old host must answer with XML itself, pointing to a bridge release built with the
  new URL. Downloads (`downloadurl`) do follow redirects (https only).
## 7. Legacy HeyValueCloud 3.4.2 clients (third feed)

Verified against the legacy source `C:\heyvalue\ref\src-3.4.2\desktop` (Windows code path only). File:line refs
below are in that tree.

### 7.1 Updater class and request

- Class: **`NSISUpdater`** (handles both .exe and .msi) — `src/gui/updater/updater.cpp:146-148`
  (`#elif defined(Q_OS_WIN32) return new NSISUpdater(url)`). Created only if the URL is valid (`:137-142`).
- Schedule: first check 3 s after start, then every `updateCheckInterval` (10 h default); skipped if
  `skipUpdateCheck=true` or `autoUpdateCheck=false` in `heyvaluecloud.cfg` (`ocupdater.cpp:53-79`).
  Re-checks only in states Unknown / UpToDate / DownloadFailed / DownloadTimedOut (`:125-142`).
- Request: plain `GET` (`ocupdater.cpp:237`), 30 s watchdog (`:239`). Redirects are **not** followed for the check
  (no redirect attribute; 3.4.2 `src/libsync/accessmanager.cpp` sets none, Qt 5 default = manual).
  URL = compiled base + query (`updater.cpp:47-114`):

```
GET https://eitpmdvpblcfsr.s3-us-west-1.amazonaws.com/public/deployments/updates/heyvaluecloud.rss
    ?version=<MIRALL_VERSION_FULL>&platform=win32&osRelease=windows&osVersion=10&kernelVersion=10.0.xxxxx
    &oem=HeyValueCloud&buildArch=x86_64&currentArch=x86_64&versionsuffix=daily&channel=beta
    &updatesegment=<0-99>&msi=true
```

  - `channel` is sent only when it isn't "stable" (`:103-106`). The legacy build's suffix is "daily"
    (MSI summary "3.4.2daily"), so the default channel is **beta** (`src/libsync/configfile.cpp:655-668`).
  - `version` is `MIRALL_VERSION_FULL`. In the legacy `VERSION.cmake` it is defined as
    `"${MIRALL_VERSION_FULL}.${MIRALL_VERSION_BUILD}"` (self-reference) → **inferred** value ".20220531".
    Irrelevant for a static file. The **comparison** uses `MIRALL_VERSION_MAJOR.MINOR.PATCH.BUILD` =
    **3.4.2.20220531** (`updater.cpp:161-165`; build number from the MSI ProductVersion).
  - A static S3 object ignores these query parameters (**to verify once** with a real request that S3 returns
    the object, not an error, when `?version=…&platform=…` is appended).

### 7.2 Response format — today's feed cannot work

- Parsed with `QDomDocument`; the root element **must be `<owncloudclient>`**, otherwise
  "Expected 'owncloudclient', got 'rss'" (`src/gui/updater/updateinfo.cpp:54-58, 85-101`).
  Children read: `version`, `versionstring`, `web`, `downloadurl` (`:68-75`); anything else ignored.
- Parse failure → "Could not parse update information." → state **DownloadTimedOut** = UI text
  "Could not check for new updates." (`ocupdater.cpp:271-280`).
- **The current feed (Sparkle RSS, root `<rss>`) therefore fails on every Windows check. With this feed content,
  no legacy Windows client has ever auto-updated.** (Its only item is also older: 3.4.2.20220209 < 3.4.2.20220531.)

### 7.3 Exact response to serve (Windows, D1 = upgrade path)

Only a **release** build may be offered here (35.0.3.2 or later, built with `-Release`; never the TEST build 35.0.3.1).
The `downloadurl` may also point to `https://updates.heyvalue.com/cloud/…` once that host serves files.
Replace the content of the **same S3 object key** (`…/updates/heyvaluecloud.rss`; the key is compiled into the
clients) with:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<owncloudclient>
  <version>35.0.3.2</version>
  <versionstring>HeyCloud 35.0.3</versionstring>
  <web>https://heyvalue.com/heycloud/download</web>
  <downloadurl>https://eitpmdvpblcfsr.s3-us-west-1.amazonaws.com/public/deployments/updates/HeyCloud-35.0.3.2-x64.msi</downloadurl>
</owncloudclient>
```

Rules for this file (from `ocupdater.cpp:345-389`):
- `version`: the HeyCloud MSI's real 4-part version. Offered when it is **>** 3.4.2.20220531 **and >** the
  user's "skipped" version (`Updater/seenVersion`, set by "Skip this version"). Any 35.x version qualifies.
- `downloadurl`: direct HTTPS link ending in `/<file>.msi`, no query string (file name = text after the last `/`,
  saved as `%APPDATA%\HeyValueCloud\<file>.msi`, `:373`). Redirects are followed for the download
  (`NoLessSafeRedirectPolicy`, `:378`). Must end in `.msi`, or the installer is never started (`:209-231`).
  If the file already exists locally it is reused without re-downloading (`:374-375`).
- Empty `downloadurl` → only a dialog with a link to `web` (`:370-371`).
- `web`: used by that dialog / on failure. `versionstring`: shown in status text and dialogs.
- Keep it UTF-8; content type doesn't matter. `<owncloudclient/>` = "up to date".

### 7.4 What the user sees, and signature checks

1. Background check finds the update → downloads the MSI → tray notification "Update Check" and status
   "HeyCloud 35.0.3 available. Restart application to start the update." (`ocupdater.cpp:154-155,196`).
2. On the **next start** of HeyValueCloud (`handleStartup`, `:503-532`): dialog "New HeyValueCloud update ready —
   … The updater may ask for additional privileges …" with **OK** only (`performUpdate`, `:100-123`).
3. OK → PowerShell runs `msiexec /promptrestart /passive /i '<file>.msi' /L*V '%APPDATA%\HeyValueCloud\msi.log'`,
   then tries to start the **old** exe path; the client quits (`slotStartInstaller`, `:200-233`).
   `/passive` = progress bar, no questions; a per-machine MSI triggers a **UAC prompt** (users without admin rights
   cannot complete it — inferred).
4. MSI major upgrade (same UpgradeCode, D1 a) removes HeyValueCloud and installs HeyCloud.
5. The old exe path no longer exists → **HeyCloud is not started automatically**, and the old autostart entry
   (`HKCU\…\Run\HeyValueCloud`) points to a deleted exe. → Stage D must handle this (e.g. MSI launches HeyCloud
   after an upgrade from HeyValueCloud, and HeyCloud sets its own autostart on first run after migration).
6. If the install fails, HeyValueCloud stays; on its next start it shows the "update failed" dialog (`:519-525`).

**Signature / hash verification: none.** The Windows path never checks a signature or hash of the downloaded file
(no such code in `ocupdater.cpp` / `updateinfo.cpp`; a `<signature>` element would be ignored). Protection = HTTPS
to S3 + Authenticode signature on our MSI (shown by Windows/UAC, not checked by the client).

### 7.5 macOS legacy clients

- Same URL; they expect a Sparkle appcast. Sparkle verifies the DSA signature with the bundled `dsa_pub.pem`.
- The legacy source's `admin/osx/sparkle/dsa_pub.pem` is **identical to upstream v3.4.2's** (same content, line
  endings differ; upstream commit 8b96ef53b9 "Add our own dsa_pub.pem" = Nextcloud's public key). Unless the
  shipped .pkg contains a different key (not inspectable here), the `sparkle:dsaSignature` in today's feed can only
  verify if it was made with **Nextcloud's** private key — so it cannot verify, and the item is older than 3.4.2.20220531
  anyway. Legacy macOS clients have never auto-updated either; replacing the feed with the Windows XML costs nothing
  (they report "could not check").

### 7.6 Rules

- Only publish a HeyCloud MSI in this feed if D1 = (a) (same UpgradeCode). With (b) it would install HeyCloud next
  to HeyValueCloud → two clients syncing the same folder.
- Keep this object online for as long as HeyValueCloud installs may exist.

## 8. Legacy feed switch checklist (decision D2b)

Mircea controls the S3 bucket. **Do not change `heyvaluecloud.rss` until every item below is checked.**
Replacing it is the moment every legacy Windows client starts downloading HeyCloud.

- [ ] **MSI signed**: the HeyCloud MSI (and the binaries inside) carry a valid Authenticode signature
      (`Get-AuthenticodeSignature HeyCloud-<ver>-x64.msi` → Status `Valid`). The client does no other check.
- [ ] **Sandbox upgrade test passed** (CLAUDE.md Stage D): Windows Sandbox → install
      `HeyValueCloud-3.4.2-Win64-x64.msi` → log in to cloud.heyvalue.com and sync a folder → let the **3.4.2
      updater** pick up the new XML from a test copy of the feed (env `OCC_UPDATE_URL` or a test object) and install
      the HeyCloud MSI → HeyValueCloud removed, account and sync folder preserved in HeyCloud, no re-download of files.
- [ ] **Restart gap fixed** (CLAUDE.md Stage D): after the upgrade the old autostart entry
      (`HKCU\…\Run\HeyValueCloud`) is gone, HeyCloud's autostart is set, and HeyCloud starts by itself.
- [ ] **Download page live**: the `<web>` URL in the XML returns 200 and describes HeyCloud.
- [ ] **Test request with query params returns 200**: e.g.
      `curl -s -o NUL -w "%{http_code} %{content_type}\n" "https://eitpmdvpblcfsr.s3-us-west-1.amazonaws.com/public/deployments/updates/<test-object>?version=.20220531&platform=win32&osRelease=windows&osVersion=10&kernelVersion=10.0.19045&oem=HeyValueCloud&buildArch=x86_64&currentArch=x86_64&versionsuffix=daily&channel=beta&updatesegment=42&msi=true"`
      → `200`, body = the XML (test on a separate object key first, then the real one right after the switch).
- [ ] `<downloadurl>` returns 200 for the MSI (no query string, ends in `.msi`), size matches the signed MSI.
- [ ] `<version>` equals the MSI's real 4-part ProductVersion.
- [ ] Rollback ready: a copy of today's `heyvaluecloud.rss` saved, to restore if something goes wrong.

## 9. Linux AppImage (branch heyvalue/35.0-linux)

Verified in the v35.0.3 source. Decision (Mircea, 2026-11-29): keep upstream's Linux behaviour — notification +
`<web>` link, no self-update.

**Client side.** Built with `BUILD_UPDATER=ON` (scripts/linux/build-appimage.sh). `Updater::create()` returns a
`PassiveUpdateNotifier` on Linux (`src/gui/updater/updater.cpp:129-150`). Same schedule as Windows (3 s after start,
then every 10 h; Settings → "Check for updates"), same XML parser, same "no redirects for the check" rule.

**Request** — same base URL and parameters as §1, with:
- `platform=linux`, `osRelease` = distribution id from `QSysInfo::productType()` (`ubuntu`, `debian`, `fedora`, …),
  `osVersion` = e.g. `24.04`, `kernelVersion` = e.g. `6.8.0-48-generic`;
- no `msi`; `client=<base64 of "lsb_release -a">` is added only when `lsb_release` exists on the user's system
  (`updater.cpp:110-125`). The base64 value is not URL-encoded, so a `+` in it may arrive as a space — the server
  must not rely on this parameter (it is informational only).

Example: `GET https://updates.heyvaluex.com/?version=35.0.3.0&platform=linux&osRelease=ubuntu&osVersion=24.04&kernelVersion=6.8.0-48-generic&oem=HeyCloud&buildArch=x86_64&currentArch=x86_64&versionsuffix=&channel=stable`

**Response.** Same XML root. Only `version`, `versionstring` and `web` are used; `downloadurl` is ignored on Linux
(`ocupdater.cpp:548-560`):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<owncloudclient>
  <version>35.0.4.0</version>
  <versionstring>HeyCloud 35.0.4</versionstring>
  <web>https://heyvalue.com/heycloud/download#linux</web>
</owncloudclient>
```

Up to date → `<owncloudclient/>` (same as Windows).

**What the user sees** when `version` > own version: one desktop notification "Update Check" — "New HeyCloud 35.0.4
is available. Please open https://… to download the update." — and the same text with a clickable link in
Settings → General (`ocupdater.cpp:158-162,193-198`). The notification is shown once per state change, not on every
check. Nothing is downloaded; the user downloads the new AppImage from `web` and replaces the old file themselves.

**Server rules for Linux:**
- `web` must be a page (or direct link) for the **Linux AppImage**, not the Windows MSI — the server must branch on
  `platform=linux`. Publish `SHA256SUMS` next to the AppImage on that page.
- Offer a version only if an AppImage with exactly that 4-part version exists (`HeyCloud-<version>-x86_64.AppImage`,
  the client compares the packed 4-part version, §2).
- Answer `<owncloudclient/>` for `platform=linux` with `buildArch` other than `x86_64` (no arm64 AppImage).
- Minimum system: glibc 2.34 (EL9 build base) → Ubuntu 22.04+, Debian 12+, Fedora 35+, RHEL/Alma/Rocky 9+. Users on
  older systems can't run a newer AppImage either; no special answer needed today.

**Server status seen on 2026-11-29:** `https://updates.heyvaluex.com/?…` answers **HTTP 301 with
`Location:` the same URL** (Cloudflare, `server: cloudflare`) — a redirect loop. The client does not follow redirects
for the check, so every client (all platforms) currently reports "Could not check for new updates". Fix on the server:
answer the check URL directly with 200 + XML (see §2).

**Not implemented (by decision):** AppImage self-update (AppImageUpdate/zsync, embedded update information) and any
signature check. If wanted later, it is a separate project (zsync file + `--updateinformation` in appimagetool).

**Testing (Linux).** Release builds ignore `OCC_UPDATE_URL`, so build a separate test AppImage pointed at a local
server (http is accepted only for 127.0.0.1/localhost):

```bash
scripts/linux/build-appimage.sh --build-dir ~/heyvalue/build/35.0-linux-updtest --update-url http://127.0.0.1:8080/
mkdir -p /tmp/upd && cd /tmp/upd && cp <answer>.xml index.html && python3 -m http.server 8080 --bind 127.0.0.1
```
