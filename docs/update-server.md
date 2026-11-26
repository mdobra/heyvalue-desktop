# HeyCloud update server — what updates.heyvaluex.com must serve

Status: written in Stage B from the **v35.0.3** client source (branch heyvalue/35.0). The 4.0 and 3.17 clients
have not been inspected yet; this file gets a per-version section in Stage E. Line numbers are v35.0.3.

## 1. What the client sends

Base URL = CMake cache `APPLICATION_UPDATE_URL` (scripts/build.ps1 `-UpdateUrl`, default
`https://updates.heyvaluex.com/`). The client appends a query string (`src/gui/updater/updater.cpp:60-108`):

```
GET https://updates.heyvaluex.com/?version=35.0.3.0&platform=win32&osRelease=windows&osVersion=11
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
  <version>35.0.4.0</version>
  <versionstring>HeyCloud 35.0.4</versionstring>
  <web>https://heyvalue.com/heycloud/download</web>
  <downloadurl>https://updates.heyvaluex.com/files/HeyCloud-35.0.4.0-x64.msi</downloadurl>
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

## 3. Decision logic the server should implement

```
if oem not in {HeyCloud}            -> <owncloudclient/>
if platform == win32:
    latest = newest released HeyCloud MSI for the client's major line policy (see below)
    if latest.version > version     -> update XML for latest
    else                            -> <owncloudclient/>
macOS (sparkle=true)                -> Sparkle appcast (out of scope; needs our own EdDSA key)
linux                               -> <owncloudclient/> or a web-only answer (no auto-install on Linux)
```

Per client line (to confirm with Mircea — which line should each installed client move to?):

| Client sends `version` | Suggested answer |
|---|---|
| `35.0.x.y` | newest 35.0 MSI |
| `4.0.x.y` | newest 4.0 MSI, or 35.0 if those users should move up |
| `3.17.x.y` | newest 3.17 MSI, or a newer line |

Because all three lines share the same MSI UpgradeCode, any newer MSI upgrades an older install in place.

## 4. Testing without the real server

1. Serve a static file locally, e.g. `python -m http.server 8080` in a folder with `index.html` containing the XML
   above (the client calls `http://127.0.0.1:8080/?version=…`; a static server ignores the query and returns
   `index.html`). Use the Craft Python (`C:\Python312-x64`), not the system Python.
2. Dev build: `$env:OCC_UPDATE_URL = "http://127.0.0.1:8080/"` before starting the client (works only for
   `NEXTCLOUD_DEV` builds, `updater.cpp:50-52`). Release build: `scripts\build.ps1 -UpdateUrl http://127.0.0.1:8080/`.
3. Settings → About/Info → "Check for updates". Expect "update available" with `version` higher than the build,
   "No updates available…" with `<owncloudclient/>`.

## 5. Upstream reference implementation

The client source references **github.com/nextcloud/client_updater_server** (`src/libsync/configfile.h:219`).
That is Nextcloud's own updater server (PHP), which maps `platform`/`channel`/`oem`/`version` to the XML above
(and Sparkle appcasts for macOS). It has not been reviewed yet; it is a good starting point for our server.
**TODO:** review that project before implementing ours.

## 6. URL migration plan (updates.heyvaluex.com → updates.heyvalue.com)

- The update URL is compiled into each client. Clients built with the old URL keep asking **updates.heyvaluex.com forever**.
- The update **check** does not follow HTTP redirects, so a 301 from the old host does **not** work for the check
  (the client reports "Could not check for new updates"). The old host must answer with XML directly.
- Plan:
  1. Build a "bridge" release with `-UpdateUrl https://updates.heyvalue.com/`.
  2. Serve that bridge release from **updates.heyvaluex.com** (the old host answers old clients with it).
  3. Serve future releases from updates.heyvalue.com.
  4. Keep updates.heyvaluex.com online (it can proxy/serve the same XML) until logs show almost no requests from
     old versions; only then retire it. The `downloadurl` may point to the new host (downloads follow redirects).

## 7. Legacy HeyValueCloud 3.4.2 clients (third feed)

Installed HeyValueCloud 3.4.2 (Windows) clients have the updater compiled in and poll every 10 h:

```
GET https://eitpmdvpblcfsr.s3-us-west-1.amazonaws.com/public/deployments/updates/heyvaluecloud.rss
    ?version=3.4.2.20220531&platform=win32&osRelease=…&osVersion=…&kernelVersion=…&oem=HeyValueCloud
    &buildArch=x86_64&currentArch=x86_64&versionsuffix=daily&channel=…&updatesegment=…&msi=true
```

(3.4.2 `src/gui/updater/updater.cpp:49-111`; version from the legacy MSI ProductVersion 3.4.2.20220531, suffix
"daily" from the legacy build string.) The response format is the same `<owncloudclient>` XML as in §2, and 3.4.2
also downloads `<downloadurl>` and runs it: `.msi` → `msiexec /promptrestart /passive /i …` (3.4.2 `ocupdater.cpp:209-230`).

- A static S3 object ignores the query string, so every client gets the same answer. That's fine for Windows.
  The legacy macOS client uses the same URL with `sparkle=true` and expects a Sparkle appcast; it will report
  "could not check" if the object is our XML (it can't install our updates anyway — upstream DSA key).
- Only publish a HeyCloud MSI there if D1 = (a) (same UpgradeCode → HeyValueCloud is removed during the install).
  With (b) it would install HeyCloud next to HeyValueCloud → two clients syncing the same folder.
- `version` in the answer must be the HeyCloud MSI's 4-part version (> 3.4.2.20220531, e.g. 35.0.3.1).
- Status of that S3 object today: unknown (to be checked by Mircea).
