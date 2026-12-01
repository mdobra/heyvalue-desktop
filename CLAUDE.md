# HeyCloud Desktop — white-label build of the Nextcloud desktop client

This repo is `mdobra/heyvalue-desktop`, a fork of `nextcloud/desktop`.
Goal: build branded Windows clients named **HeyCloud** that connect ONLY to
https://cloud.heyvalue.com, for three upstream versions, one at a time.

The product was previously shipped as **HeyValueCloud** (desktop v3.4.2 for Windows/macOS, plus mobile apps).
The new name is **HeyCloud** — see "Legacy HeyValueCloud" below before choosing any identifier.

---

## Versions (git worktrees, one branch per version)

| Version | Branch          | Upstream tag | Source folder                    | Build dir                   |
|---------|-----------------|--------------|----------------------------------|-----------------------------|
| 35.0.3  | heyvalue/35.0   | v35.0.3      | C:\heyvalue\heyvalue-desktop     | C:\heyvalue\build\35.0      |
| 4.0.10  | heyvalue/4.0    | v4.0.10      | C:\heyvalue\desktop-4.0          | C:\heyvalue\build\4.0       |
| 3.17.5  | heyvalue/3.17   | v3.17.5      | C:\heyvalue\desktop-3.17         | C:\heyvalue\build\3.17      |

- 35.0 is the PRIMARY branch. All branding is designed, committed and tested here first.
- 4.0 and 3.17 receive branding by `git cherry-pick` of the branding commits from heyvalue/35.0.
  Resolve conflicts by adapting to that version's files — never by copying whole files across versions.
- 3.17 is older than our Qt 6.12 / KF6 dependencies. Compatibility fixes are allowed ONLY on heyvalue/3.17,
  each in its own commit prefixed `compat:`. If fixes become large, stop and report instead of continuing.
- Never share build dirs between versions. Install dir = `<build dir>-install`.

---

## Environment (Windows 11)

- Always work from a Craft shell (Start Menu → "Craft CraftRoot", or `C:\CraftRoot\craft\craftenv.ps1`).
  It provides MSVC 2022 x64, CMake, Ninja and Qt 6 / KF6 from `C:\CraftRoot`.
- Craft uses Python `C:\Python312-x64`. Never use the system `python` (3.15) for Craft.
- Craft blueprints: `C:\CraftRoot\etc\blueprints\locations\craft-blueprints-nextcloud`
  (origin = mdobra/heyvalue-craft-blueprints, upstream = nextcloud). Its `master` carries our fixes for
  Craft-master API changes (`compiler.platform.isX`, `compiler.compiler.isMSVC`, libp11 x86_64 detection).
  Do not reset or rebase it.
- Inkscape must be on PATH (`C:\Program Files\Inkscape\bin`) — the build renders icons from SVG.
- To run a built client, put `C:\CraftRoot\bin` and `<install dir>\bin` on PATH (Qt/KF6 DLLs).
- `C:\heyvalue\ref\client-building` is a LEGACY reference (Qt5-era scripts). Read it for ideas on signing /
  installer / upload only. Never run its scripts.

---

## Brand

```
APPLICATION_NAME            = HeyCloud
APPLICATION_SHORTNAME       = HeyCloud
APPLICATION_EXECUTABLE      = heycloud
APPLICATION_VENDOR          = HeyValue
APPLICATION_DOMAIN          = heyvalue.com
APPLICATION_REV_DOMAIN      = com.heyvalue.cloud.desktopclient   (decided D8; legacy was com.heyvaluecloud.desktopclient)
APPLICATION_SERVER_URL      = https://cloud.heyvalue.com   (hard lock, D3)
APPLICATION_HELP_URL        = https://help.heyvalue.com/cloud/   (D6)
Version suffix              = none (plain 35.0.3, MIRALL_VERSION_SUFFIX "")
Brand / UI color            = #FE6540   (decided by Mircea 2026-11-26; also Start-menu tile background)
Logo artwork color          = #eb6130   (fill inside branding/logo.svg — artwork unchanged)
Logo (color)                = branding/logo.svg
Logo (white / monochrome)   = branding/logo-white.svg   (tray icon, dark backgrounds)
Logo (square, padded)       = branding/logo-square.svg  (source for app/tray icons; 8% transparent padding)
Wordmark (logo + text)      = TODO: "HeyCloud" wordmark still needed for installer images (ask Mircea)
Updater                     = ENABLED, own update server (see "Updater" below)
Update URL PRODUCTION       = https://updates.heyvalue.com/cloud/    (release builds only: package.ps1 -Release)
Update URL STAGING          = https://updates.heyvaluex.com/cloud/   (default for every other build = TEST build)
                              staging also answers at https://updates.heyvaluex.com/ for the early test builds
                              (35.0.3.0, 35.0.3.1)
```

### Updater — own update server (decided by Mircea 2026-11-29)

- Two hosts, same path `/cloud/`: **production** `https://updates.heyvalue.com/cloud/`, **staging**
  `https://updates.heyvaluex.com/cloud/`. Both are Cloudflare in front of plain Nginx serving static feed files
  (no Worker, no PHP). Feeds, Nginx config and deploy docs live in the separate repo **heyvalue-update-server**;
  docs/update-server.md here keeps only the client side (what each client version sends / expects).
- The client must check for updates ONLY at our server, never at updates.nextcloud.org.
- The update URL is a single build-time setting: CMake cache `APPLICATION_UPDATE_URL` (verify the name in EACH
  version), default = staging. scripts/build.ps1 and scripts/package.ps1 pass it via `-UpdateUrl`; the URLs and
  checks are in scripts/update-url.ps1. No hard-coded URLs in C++. Keep the trailing slash (the update check does
  not follow redirects, so `.../cloud?version=…` → 301 would fail).
- **Only `-Release` builds may be distributed.** `-Release` requires `-UpdateUrl https://updates.heyvalue.com/cloud/`
  exactly and fails on any URL containing `heyvaluex`. Every build without `-Release` is a TEST build (staging URL,
  tag `heycloud-<ver>-test`, never pushed, never distributed). make-sign-kit.ps1 prints the baked URL and refuses
  `-Release` for a staging build.
- **Artifact naming (enforced):** TEST artifacts have `-TEST` right before the architecture, RELEASE artifacts never
  contain `-TEST`: `HeyCloud-35.0.3.90-TEST-x64.msi`, `HeyCloud-35.0.3.90-TEST-x64-sign-kit.zip`,
  `HeyCloud-35.0.3.90-TEST-x86_64.AppImage` vs. `HeyCloud-35.0.3.2-x64.msi`. Rule in scripts/update-url.ps1
  (`Get-HeyCloudArtifactName`), applied by package.ps1 / make-sign-kit.ps1 (`-Release`), checked again by
  sign-and-build.ps1. Linux follows the same rules on its own branch (see "Linux" below).
- **Linux builds are done in WSL on heyvalue/35.0-linux. On heyvalue/35.0 never edit admin/linux/* or Linux build
  scripts.** (The AppImage script is scripts/linux/build-appimage.sh on that branch.)
- Release builds have **no runtime override** for the update URL (env `OCC_UPDATE_URL` works only in NEXTCLOUD_DEV
  builds). To test against staging, build a TEST build (default URL); see BRANDING.md §4.
- In Stage B, document in BRANDING.md exactly how the updater works in each version:
  the request URL format and query parameters the client sends (version, platform, OS, channel…),
  the response format it expects (XML/JSON fields), how Windows updates are downloaded and run (MSI/EXE),
  whether signatures/hashes are verified, update channels (stable/beta), and any runtime override
  (config file key or environment variable) useful for testing.
- `docs/update-server.md`: client-side contract only (request parameters, expected XML, redirects, per version);
  server implementation → heyvalue-update-server repo.
- Installed clients keep asking their compiled URL forever. Since only `-Release` builds (production URL) are
  distributed, no migration is needed for them; staging must keep answering at `/` only as long as the early
  test builds (35.0.3.0/35.0.3.1, URL https://updates.heyvaluex.com/) are still installed for testing.
- Test: point a dev build at a local/test update response (or the real server once it exists) and confirm
  the client shows "update available" for a higher version and "up to date" otherwise.

### Server URL is ENFORCED

The client must only ever connect to `https://cloud.heyvalue.com`:
- Pre-fill the server URL AND enforce it, so the user cannot type another server in the setup wizard
  (in current Nextcloud sources this is `APPLICATION_SERVER_URL` + `APPLICATION_SERVER_URL_ENFORCE ON`
  in NEXTCLOUD.cmake — verify the exact option names in EACH version's source before relying on them).
- If a version lacks an enforce option, implement the smallest possible equivalent in that version and
  document it in BRANDING.md.
- Verify by running the client: the wizard must not offer a free-text server field (or must reject other URLs),
  and login must go to cloud.heyvalue.com.

### Legacy HeyValueCloud (v3.4.2) — reference build in C:\heyvalue\ref\build

Mircea built and shipped "HeyValueCloud" v3.4.2 for Windows and macOS a few years ago. Existing users may
still have it installed. Mobile apps (separate repos, not this one) use the id `com.heyvalue.cloud`:
iOS https://apps.apple.com/ro/app/heyvalue-cloud/id1608902802 ·
Android https://play.google.com/store/apps/details?id=com.heyvalue.cloud

`C:\heyvalue\ref\build` is READ-ONLY reference. Never modify, build or run anything from it.
In Stage B, inventory it and record in BRANDING.md (section "Legacy 3.4.2"):
- What it contains (source tree? built binaries? installer .msi/.exe?)
- Old values: app name, short name, executable, vendor, domain, rev domain, server URL, colors
- Old Windows identity: MSI UpgradeCode / ProductCode, shell-extension CLSIDs, registry keys,
  install folder, config folder (%APPDATA% / %LOCALAPPDATA%), Explorer navigation-pane entry
  (for an .msi, read properties with PowerShell/WindowsInstaller COM; don't install it)
- Any custom code changes made back then (diff against upstream v3.4.2 if it is a source tree)
- Reusable assets (icons, installer images, logos)

Then present a DECISION to Mircea before Stage C — do not choose yourself:
- (a) **Upgrade path**: reuse the legacy MSI UpgradeCode so installing HeyCloud replaces HeyValueCloud
  (plus optional migration of the old config folder so accounts/sync folders survive the rename), or
- (b) **Clean break**: all-new GUIDs; HeyCloud installs separately and users uninstall HeyValueCloud themselves.
Explain the consequences of each (two clients syncing the same folder is the main risk with (b)).
Record the decision in BRANDING.md. "HeyValueCloud" must not appear anywhere user-visible in HeyCloud,
except in migration code/strings that explicitly refer to the old app.

**DECIDED (Mircea, 2026-11-26) — see BRANDING.md §8 for D1–D8:**
- D1 = (a) upgrade path: MSI UpgradeCode = legacy `{428A71CC-B73A-49B6-AA18-4CE3B296E0EE}`; account migration
  (upstream unbranded→branded migration) pointed at HeyValueCloud (`%APPDATA%\HeyValueCloud\heyvaluecloud.cfg`).
  All other GUIDs are new (same in all three branches).
- D2 = MSI with WiX (in-tree admin/win/msi). D2b = legacy S3 feed: do NOT change it; see the feed switch
  checklist in docs/update-server.md. D3 = hard server lock. D4 = side-by-side fixes. D5 = hide Sign up + Self-host.
  D6 = help URL above. D7 = hide the git revision in About; keep all copyright/GPL notices and links. D8 = rev domain above.

### Windows identity — same for ALL versions

Unless the legacy decision says to reuse specific legacy GUIDs, generate new GUIDs ONCE and reuse them in
all three branches so installers upgrade each other:
- MSI upgrade code (`WIN_MSI_UPGRADE_CODE` or equivalent)
- Every shell-extension / overlay / context-menu / cloud-provider CLSID or GUID
- Any other GUID found in NEXTCLOUD.cmake, shell_integration/windows, admin/win
Never reuse a Nextcloud GUID. Record every GUID (name, old value, new value, file) in BRANDING.md.
The branded client must install and run side by side with the official Nextcloud client without conflicts.

---

## Rules

- Branding changes only in: NEXTCLOUD.cmake (or an OEM theme dir, if supported), theme/, admin/win/,
  installer resources, shell_integration GUIDs/names, and new files under branding/ and scripts/.
- Don't change sync logic (src/libsync, src/csync, src/common) unless a task explicitly asks.
- Replace every user-visible "Nextcloud" name and logo. Keep upstream copyright/license notices (GPL).
- Keep BRANDING.md current: what changed, where, old → new, and anything still TODO.
- Small, logical commits on heyvalue/* branches. Commit messages start with `brand:`, `build:`, `compat:`, `docs:`,
  `lock:` (hard server-URL lock, D3) or `sidebyside:` (coexistence with the official client, D4).
  On heyvalue/35.0-linux all commits are prefixed `linux:`.
- Never push to `upstream`. Never force-push. Never rewrite heyvalue/* history. Ask before any `git push`.
- Before saying a build works: actually run it, and report the exact command and the result.
- Don't install software or change system settings; tell Mircea what is needed instead.

---

## Build & run

```powershell
powershell -File scripts\build.ps1 -Version 35.0            # configure + build + install
powershell -File scripts\build.ps1 -Version 35.0 -Clean     # wipe build dir first
powershell -File scripts\build.ps1 -Version 35.0 -Run       # build, then launch the client
powershell -File scripts\build.ps1 -Version 35.0 -NoDev     # NEXTCLOUD_DEV=OFF, full install works
```

Dev builds install normally on heyvalue/* branches (theme/heyclouddev.VisualElementsManifest.xml). On an unbranded
baseline `cmake --install` fails (upstream lacks `nextclouddev.VisualElementsManifest.xml`); build.ps1 then warns and
runs the client from `<build dir>\bin`.

Installer (Stage D, see BRANDING.md §12):

```powershell
powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 90              # TEST build 35.0.3.90 (staging URL)
powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 91 -SkipBuild   # re-package the last Craft build (TEST only;
                                                                                 # fails unless that build was compiled as .91)
powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 92 -CertThumbprint <sha1>   # token on this PC
powershell -File scripts\sign-kit\make-sign-kit.ps1 -Version 35.0   # TEST kit for the remote signer (token abroad)
```

**Build numbers (enforced, Mircea 2026-11-29):** `-VersionBuild` is mandatory. TEST builds use
**90 and up** (35.0.3.90, .91, …), RELEASE builds **1–89** (.2, .3, …; .1 is taken by the retired early test build,
tag `heycloud-35.0.3.1-test`). A version that already has a `heycloud-<ver>` or `heycloud-<ver>-test` tag is refused.
package.ps1 refuses a version whose MSI or symbols folder already exists in `<version>-package` (each WiX run
creates a new ProductCode, so a rebuild is never byte-identical), and never replaces an MSI with a different SHA-256.
make-sign-kit.ps1 never replaces an existing kit zip with a different SHA-256.
So every rebuild gets the next number.

### Release checklist (first release: 35.0.3.2 — built and sent for signing, record in BRANDING.md §16)

**35.0.3.2:** MSI built from `f45eec3` (unsigned SHA-256 `8c9c91cc…`, kit `01a02820…`, sent for signing); AppImage from
`5e4b6f1` (SHA-256 `74eeb6d8…`). The tag `heycloud-35.0.3.2` goes on the merge **`5e4b6f1f809068619cb932c32a5eff749a8a33c9`**
(f45eec3 + heyvalue/35.0-linux; Windows-equivalent to f45eec3, BRANDING.md §16), not on the step-1 commit.

1. Clean tree on heyvalue/35.0, everything committed and pushed: `git status` → clean; note `git rev-parse HEAD`.
2. Build: `powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 2 -Release -UpdateUrl https://updates.heyvalue.com/cloud/`
   (fails on a dirty tree, `-SkipBuild`, `-VersionBuild 0` or any other URL).
3. Verify the baked URL: the package report line `Build kind  RELEASE  update URL https://updates.heyvalue.com/cloud/`,
   `C:\heyvalue\build\35.0-package\build-info.json` (`"release": true`), and independently
   `Select-String -Path C:\heyvalue\build\35.0-package\harvest\heycloud*.exe,C:\heyvalue\build\35.0-package\harvest\heycloudsync.dll -Pattern 'https://updates\.[a-z.]+/[!-~]*' -AllMatches | % { $_.Matches.Value } | sort -u`
   → only `https://updates.heyvalue.com/cloud/`. Plus the usual RC checks (BRANDING.md §13).
4. Kit: `powershell -File scripts\sign-kit\make-sign-kit.ps1 -Version 35.0 -Release` → zip `HeyCloud-35.0.3.2-x64-sign-kit.zip`
   (no `-TEST`); send the printed SHA-256 separately (phone/Signal).
5. Colleague signs (`sign-and-build.ps1`, README) and sends back the `out` folder.
6. Verify signatures on the returned MSI: `Get-AuthenticodeSignature <msi>` → Valid, signer = HeyValue certificate,
   `TimeStamperCertificate` present; SHA-256 equals `out\SHA256SUMS.txt`; extract with `msiexec /a` into a temp dir
   (no install) and check every `heycloud*.exe/dll`, `NCContextMenu.dll`, `NCOverlays.dll`, `CfApiShellExtensions.dll`
   is Valid + timestamped and the baked URL is still production.
7. Sandbox test with the signed MSI (`scripts\sandbox\heycloud-test.wsb`, phases auto + manual-checks; 3.4.2 upgrade).
8. Tag: `git tag -a heycloud-<ver> <commit from step 1> -m "HeyCloud <ver> release"` — for 35.0.3.2:
   `git tag -a heycloud-35.0.3.2 5e4b6f1f809068619cb932c32a5eff749a8a33c9 -m "HeyCloud 35.0.3.2 release"` (see above).
9. Push the tag (ask Mircea first): `git push origin heycloud-35.0.3.2`. Never push `*-test` tags.

Output: `C:\heyvalue\build\<version>-package\HeyCloud-<ver>-TEST-x64.msi` (TEST) or `HeyCloud-<ver>-x64.msi` (`-Release`).
Linux: built in WSL on branch heyvalue/35.0-linux (scripts/linux/build-appimage.sh there), not on this branch.
Install tests only in Windows Sandbox:
double-click `scripts\sandbox\heycloud-test.wsb` (results in `<version>-package\sandbox-results`). Never install
test MSIs on the dev PC.

`-Version` is one of `35.0`, `4.0`, `3.17`. The script loads craftenv.ps1 itself if MSVC isn't loaded.
Dev builds use `-DNEXTCLOUD_DEV=ON` (separate config dir, can run next to an installed client).
Release/installer builds must NOT use NEXTCLOUD_DEV.

---

## Linux (branch heyvalue/35.0-linux, WSL2 Ubuntu 24.04 + Docker)

- Branch `heyvalue/35.0-linux` was created from `heyvalue/35.0`. Windows work continues separately on heyvalue/35.0:
  on the Linux branch **do not touch Windows-only files** (`admin/win/`, `scripts/*.ps1`, `scripts/sign-kit/`,
  `scripts/sandbox/`) and never push heyvalue/35.0 from here. Shared files (NEXTCLOUD.cmake, theme/, BRANDING.md)
  may change, but keep Windows behaviour identical (guard Linux-only settings with `if(LINUX)` / `#ifdef Q_OS_LINUX`).
- Source: `~/heyvalue/heyvalue-desktop`. Build dir: `~/heyvalue/build/35.0-linux` (never inside the source tree).
- Output: **AppImage only** for now. Flatpak and .deb come later — don't start them.
- Build = upstream's own AppImage pipeline: the container image and `admin/linux/build-appimage.sh` used by
  `.github/workflows/linux-appimage.yml` (35.0.3: `ghcr.io/nextcloud/continuous-integration-client-appimage-qt6:client-appimage-el9-6.11.2-5`),
  driven by our one-command wrapper `scripts/linux/build-appimage.sh`. Adapt for branding via env/CMake options;
  patch the upstream script only where unavoidable (small, documented in BRANDING.md).
- Same brand values as Windows: server lock (`APPLICATION_SERVER_URL_ENFORCE`, D3 lock patch), Sign up/Self-host
  hidden, `APPLICATION_UPDATE_URL` as a build-time setting (wrapper option `--update-url`), plain version `35.0.3`.
- Update server (decided 2026-11-29): PRODUCTION `https://updates.heyvalue.com/cloud/`, STAGING
  `https://updates.heyvaluex.com/cloud/`. Linux clients only get a notification + `<web>` link (upstream behaviour).
  - TEST build (default): staging URL unless `--update-url` is given. Never publish a TEST build.
  - RELEASE build (`--release`): `--update-url` mandatory and must be exactly the production URL; the script fails on
    "heyvaluex", on any other URL and on `--worktree`. It also verifies the URL baked into the finished AppImage.
  - BUILD-INFO.txt and the script output state TEST/RELEASE and the baked-in update URL.
  - `--export` copies AppImage, SHA256SUMS, BUILD-INFO.txt, THIRD-PARTY-NOTICES.txt to
    `C:\heyvalue\releases\linux\<version>\` (RELEASE, never overwritten) or `<version>-TEST\` (TEST).
  - Naming (decided 2026-11-29, same rule as Windows): TEST artifacts carry `-TEST` in the file name
    (`HeyCloud-<ver>-TEST-x86_64.AppImage`), RELEASE artifacts never do (`HeyCloud-<ver>-x86_64.AppImage`). The script
    enforces it from `--release`. TEST files go to staging only, release names are reserved for production.
  - Build numbers (decided 2026-11-29): `--build-number` is mandatory. TEST builds use 90+ (35.0.3.90, .91, …);
    RELEASE numbers stay small and sequential (.2, .3, …; 1–89, higher than any existing Linux release of the version).
    Test builds never overwrite each other: the script refuses to build when the artifact name already exists in
    `out/` or the export folder, and refuses to export over a file with a different SHA-256. Each build has its own
    folder `out/<version>[-TEST]/`; `--clean` keeps `out/`. `--dry-run` shows the name and suggests the next free number.
  - The first AppImage `HeyCloud-35.0.3.0` (SHA-256 1c03f18d…, built 2026-11-29 with `https://updates.heyvaluex.com/`,
    no `/cloud/`) is a **TEST build** — don't publish it.
- Linux identity (must not collide with the official Nextcloud client):
  application ID / .desktop file / hicolor icon name `com.heyvalue.cloud.desktopclient`, icons generated from
  `branding/*.svg`, autostart entry `~/.config/autostart/<id>.desktop`, file-manager integration names
  (Nautilus/Nemo/Caja python extensions, Dolphin plugins), socket dir, D-Bus names, keychain service name.
  URL scheme stays `nc` (decided).
- Legacy HeyValueCloud never existed on Linux: no migration needed, and importing accounts from the official
  Nextcloud client must stay disabled.
- Run the AppImage under WSLg (GUI works on Windows 11). Tray icon and file-manager integration can't be judged in
  WSLg — they need a real Linux desktop VM (open item). Use throw-away `XDG_CONFIG_HOME`/`XDG_DATA_HOME`/
  `XDG_CACHE_HOME` dirs; starting the AppImage a second time opens Settings (no tray in WSLg). Screenshots go to
  `~/heyvalue/build/35.0-linux/screenshots/`; don't leave helper scripts or images under `C:\Users\Public`.

```bash
scripts/linux/build-appimage.sh --build-number 90 --dry-run   # check name / next free number, build nothing
scripts/linux/build-appimage.sh --build-number 90 --export     # TEST build (staging URL) -> <version>-TEST
scripts/linux/build-appimage.sh --build-number 91 --clean --export
scripts/linux/build-appimage.sh --release --update-url https://updates.heyvalue.com/cloud/ --build-number 2 --export
```

---

## macOS (branch heyvalue/35.0-macos, Mac mini M4, Apple Silicon)

- Branch `heyvalue/35.0-macos` was created from `heyvalue/35.0`. Later: `heyvalue/4.0-macos` and `heyvalue/3.17-macos`
  (from heyvalue/4.0 / heyvalue/3.17 once those carry the branding), each in its own git worktree.
  All commits on *-macos branches are prefixed `macos:`. Ask before any push.
- **Do not touch** Windows/Linux files: `admin/win/`, `admin/linux/`, `scripts/*.ps1`, `scripts/linux/`,
  `scripts/sign-kit/`, `scripts/sandbox/`. **Do not edit** the shared "Brand" section of this file or
  `docs/update-server.md` — tell Mircea what should change there instead. Shared files (NEXTCLOUD.cmake, theme/,
  cmake/modules/MacOSXBundleInfo.plist.in, BRANDING.md) may change, but guard macOS-only settings with `if(APPLE)` /
  `#ifdef Q_OS_MACOS` so Windows and Linux builds stay identical.
- Never run `sudo`, `sfltool`, `osascript` to System Events, keychain dumps, or anything that opens an authorization
  dialog without first telling Mircea the exact command and why. Never ask for or print passwords; notarization uses
  only `--keychain-profile heycloud-notary`.
- Shared-file changes (Brand section here, `docs/update-server.md`) are NOT made on heyvalue/35.0: write them to
  `docs/macos-pending-shared.md` on the -macos branch; Mircea applies them at merge time.

**Decided (Mircea, 2026-12-01):**
- File Provider module **OFF** for 35.0.3 (`BUILD_FILE_PROVIDER_MODULE=OFF`): classic sync, reuses `~/HeyValueCloud`.
- Blueprints: branch `heyvalue/stable-35.0` in mdobra/heyvalue-craft-blueprints, created from upstream
  `nextcloud/craft-blueprints-nextcloud` `stable-35.0`. Its `master` is never touched.
- **This Mac (M4) only builds.** No test installs and no launching of test builds here. Install / upgrade tests run on
  the reinstalled old Intel Mac (x86_64 native) and in a macOS VM on this Mac (arm64); checklist in
  `docs/macos-test-checklist.md`.
- Developer ID signing / notarization is **blocked** until the Konibit Account Holder accepts the new Program License
  Agreement. Until then: Stage MA (unsigned baseline) and Stage MC (branding, unsigned / ad-hoc). Stage MD waits.
- The Sparkle EdDSA key pair is generated by Mircea; only the public key is given to Claude.

| Version | Branch              | Source (worktree)                     | Build root                          |
|---------|---------------------|---------------------------------------|-------------------------------------|
| 35.0.3  | heyvalue/35.0-macos | ~/heyvalue/heyvalue-desktop           | /Volumes/DATA/heyvalue-build/35.0-macos |
| 4.0.10  | heyvalue/4.0-macos  | ~/heyvalue/desktop-4.0-macos (later)  | /Volumes/DATA/heyvalue-build/4.0-macos  |
| 3.17.5  | heyvalue/3.17-macos | ~/heyvalue/desktop-3.17-macos (later) | /Volumes/DATA/heyvalue-build/3.17-macos |

Inside a build root: `<label>-arm64/`, `<label>-x86_64/` (one mac-crafter/Craft root per label and architecture,
label = baseline | branded; the app is in `<…>/macos-clang-arm64|macos-64-clang/build/nextcloud-client/image-RelWithDebInfo-master/`),
`universal/<label>/` (merged .app), `logs/`, later `package/` (pkg, receipts, notarization logs) and
`out/<version>[-TEST]/` (final artifacts). Never inside the source tree,
never shared between versions. The old `~/CraftRoot` (KDE-only blueprints, unpinned) is not used.
All macOS build output lives on the external SSD **/Volumes/DATA** (APFS, ownership enabled, dedicated to builds);
the internal disk is nearly full. Builds run with a watchdog that stops them below 20 GB free on DATA.
Stage MA baseline source: detached worktree `~/heyvalue/desktop-35.0-baseline` (tag v35.0.3).

### Build (upstream tooling)

- Upstream's own tooling: `admin/osx/mac-crafter` (Swift; drives Craft via CraftMaster + the repo's `craftmaster.ini`,
  which pins Craft, Qt and the blueprint branches), `admin/osx/make_universal.py` (lipo-merges the arm64 and x86_64
  .app), `admin/osx/macosx.pkgproj` (Packages/`packagesbuild`), `pre_install.sh` / `post_install.sh`.
- Blueprints: our fork **mdobra/heyvalue-craft-blueprints** (fork of nextcloud/craft-blueprints-nextcloud), branch
  `heyvalue/stable-35.0` (from upstream `stable-35.0`, the branch `craftmaster.ini` pins). Its `master` (Craft-master
  fixes for Windows) is never touched.
- Universal = two single-arch builds (`arm64` natively, `x86_64` under Rosetta 2 with `arch -x86_64`), merged with
  make_universal.py, then signed once as a whole.
- Our scripts (`scripts/macos/`, bash 3.2, rules shared in `lib.sh`):
  - `build-app.sh` — one architecture. `--dev`: `mac-crafter build --dev` (Stage MA/MC test builds).
    `--pkg --build-number N --update-url URL`: mac-crafter only sets up the Craft root once; the client is built with
    the same CraftMaster command plus `nextcloud-client.args=-DMIRALL_VERSION_BUILD=N -DAPPLICATION_UPDATE_URL=URL`
    (mac-crafter can't pass CMake arguments). 20 GB watchdog on /Volumes/DATA.
  - `make-universal.sh` — upstream make_universal.py + every Mach-O checked with lipo (`--adhoc` only for test copies).
  - `build-pkg.sh` — Stage MD, one command: both builds → universal → load-path fixes → inside-out signing →
    packagesbuild → productsign → notarytool → stapler → verification → Sparkle .pkg.tbz → SHA256SUMS/BUILD-INFO.
    `-n` = dry run (read-only checks, every other step printed). mac-crafter's own signing/notarizing is not used
    (it passes the Apple password and the Sparkle key on the command line).

```bash
scripts/macos/build-app.sh --version 35.0 --arch arm64 --dev                 # branded dev build (HeyCloudDev.app)
scripts/macos/build-pkg.sh --version 35.0 --build-number 90 -n               # TEST dry run (nothing built/signed)
scripts/macos/build-pkg.sh --version 35.0 --build-number 90 --export         # TEST pkg 35.0.3.90 (staging URL)
scripts/macos/build-pkg.sh --version 35.0 --build-number 3 --release \
    --update-url https://updates.heyvalue.com/cloud/ --export                  # RELEASE pkg 35.0.3.3
```
- Unprivileged tools only; whatever must be installed (Packages, Python 3.12 universal2, …) → tell Mircea.

### Identity (team 55XVMNHV6T, decision D8)

```
App                     com.heyvalue.cloud.desktopclient                     (/Applications/HeyCloud.app)
FinderSync extension    com.heyvalue.cloud.desktopclient.FinderSyncExt
File Provider ext.      com.heyvalue.cloud.desktopclient.FileProviderExt      (reserved; module OFF in 35.0.3)
File Provider UI ext.   com.heyvalue.cloud.desktopclient.FileProviderUIExt    (reserved; module OFF in 35.0.3)
FinderSync broker       55XVMNHV6T.com.heyvalue.cloud.desktopclient.FinderSyncBroker   (login item, SMAppService)
App group               55XVMNHV6T.com.heyvalue.cloud.desktopclient
Sparkle Mach names      com.heyvalue.cloud.desktopclient-spks / -spki
pkg identifier          com.heyvalue.cloud.desktopclient   (APPLICATION_REV_DOMAIN_INSTALLER, defaults to REV_DOMAIN)
DEVELOPMENT_TEAM        55XVMNHV6T   (CMake cache; never Nextcloud's NKUJUXUJ3B)
```
Verify every value from the built bundle (`codesign -d --entitlements :-`, `plutil -p Info.plist`) — never assume.
None may equal an official Nextcloud value (`com.nextcloud.*`, team NKUJUXUJ3B): HeyCloud must run side by side with
the official Nextcloud client.

### Signing, notarization, verification

- Identities (login keychain): `Developer ID Application: Konibit Technologies SRL (55XVMNHV6T)` for code,
  `Developer ID Installer: Konibit Technologies SRL (55XVMNHV6T)` for the pkg.
- **Inside-out codesign, never `--deep`**: dylibs/frameworks (incl. Sparkle's XPC services, Autoupdate, Updater.app),
  helper executables, appex's and the login item each with their own entitlements, the main app last. Always
  `--options runtime --timestamp`. Entitlements = the CMake-generated files (macosx.entitlements,
  FinderSyncExt/FinderSyncBroker/FileProvider*Ext.entitlements) — no `get-task-allow` in any distributed build.
- pkg: `productsign --timestamp --sign "Developer ID Installer: …"`, then
  `xcrun notarytool submit <pkg> --keychain-profile heycloud-notary --wait` (save the JSON log), `xcrun stapler staple`.
- Verify before export: `codesign --verify --strict --deep --verbose=2 HeyCloud.app` (verification only),
  `spctl -a -vv -t exec HeyCloud.app`, `spctl -a -vv -t install <pkg>`, `pkgutil --check-signature <pkg>`,
  `xcrun stapler validate <pkg>`, `lipo -archs` = `x86_64 arm64` for every Mach-O, team ID = 55XVMNHV6T everywhere.
- **Output: signed + notarized + stapled `.pkg` only** (no dmg). Naming as Windows/Linux:
  TEST `HeyCloud-<ver>-TEST-universal.pkg`, RELEASE `HeyCloud-<ver>-universal.pkg`; Sparkle archive
  `<pkg name>.tbz` next to it.

### TEST / RELEASE, build numbers, update URL (same rules as Windows/Linux)

- `--build-number` mandatory. TEST builds 90+ (35.0.3.90, .91, …), RELEASE 1–89, sequential, higher than any existing
  macOS release of that version. A number that already has a tag or an artifact is refused; nothing is ever overwritten.
- TEST (default): staging URL `https://updates.heyvaluex.com/cloud/`, `-TEST` in every artifact name, never published,
  tag `heycloud-<ver>-macos-test` is local only.
- RELEASE (`--release`): requires a clean tree, `--update-url https://updates.heyvalue.com/cloud/` exactly; fails on
  `heyvaluex` or any other URL. After the build, the script greps the baked URL out of the universal binary and the
  Info.plist and fails unless it is exactly the expected one. BUILD-INFO.txt records TEST/RELEASE, URL, commit, SHA-256s.
- Export: `~/heyvalue/releases/macos/<version>/` (RELEASE, never overwritten) or `<version>-TEST/`.

### Updates (Sparkle)

- Sparkle 2 with **our own EdDSA key pair** generated by Mircea (`generate_keys`, private key in Mircea's login
  keychain + an offline backup; never in the repo, never on the command line). The public key goes into
  `SUPublicEDKey` via a CMake setting; Nextcloud's EdDSA key and `dsa_pub.pem` must not be in our bundle.
- The client asks `APPLICATION_UPDATE_URL?…&platform=macos&sparkle=true` (+ `fileprovider=true` if built) and expects
  a Sparkle appcast (RSS). The archive to serve is the notarized pkg wrapped as `.pkg.tbz`, signed with
  `sign_update` (EdDSA). Server side lives in heyvalue-update-server; here only the client contract.

### Legacy HeyValueCloud 3.4.2 on macOS (read-only references)

- `~/heyvalue/ref/src-3.4.2/desktop` (source) and `~/heyvalue/ref/build/HeyValueCloud-3.4.2-qt5.15.2-0git.pkg`.
  Never modify, build, run or install them. 3.4.2 facts (inventory 2026-12-01): bundle ID / pkg identifier
  `com.heyvaluecloud.desktopclient`, executable `HeyValueCloud` (x86_64 only), team 55XVMNHV6T, not sandboxed, no app
  group, no Sparkle (BUILD_UPDATER OFF), FinderSync appex shipped without executable, login item via LSSharedFileList
  (no LaunchAgent), config `~/Library/Preferences/HeyValueCloud/heyvaluecloud.cfg`, keychain service `HeyValueCloud`.
- This Mac has real data of the legacy app (receipt, config, keychain item, sync folder `~/HeyValueCloud`; the app
  itself is no longer installed) and a running official Nextcloud 4.0.6. Never install a test pkg here, never start a
  non-dev HeyCloud build here, never touch their config, LaunchAgents, login items or keychain items.
  Install tests run only on the test Intel Mac and in the arm64 VM (snapshot: 3.4.2 installed + logged in + synced).
- The HeyCloud pkg must: quit HeyValueCloud, remove HeyValueCloud.app, unregister its FinderSync extension, forget
  its pkg receipt, and migrate the config (account + sync folders) into HeyCloud so the same folder is never synced by
  two clients. HeyCloud 35 is sandboxed: migration goes through `container-migration.plist` (move
  `~/Library/Preferences/HeyValueCloud`) + the D1 account migration (`APPLICATION_LEGACY_NAME`), keeping `localPath` and
  `journalPath` (no re-download); sync folders are re-approved once (security-scoped bookmark). Details and test
  results → BRANDING.md "macOS".

---

## Work stages (Mircea will say "do Stage X")

**Stage A — unbranded baseline (per version).** Build the current branch unmodified with scripts/build.ps1,
fix environment/script problems only (not source), launch it, confirm the window opens. Report.

**Stage B — branding inventory (35.0, plan only).** Find every place that defines product name, executable,
icons/logos, colors, URLs (server, help, updater, crash reporter), Windows GUIDs/CLSIDs/upgrade codes,
installer texts/images, and the server-URL enforcement options. Check whether an OEM theme dir
(e.g. OEM_THEME_DIR) can keep branding outside upstream files. Write it all to BRANDING.md with a recommended
approach. Change nothing else.

**Stage C — apply branding (35.0).** Apply the Brand section following BRANDING.md: names, executable,
icons generated from branding/*.svg, colors, enforced server URL, updater pointed at our update URL
(configurable via -UpdateUrl), GUIDs per the legacy decision.
Commit in logical `brand:` commits. Rebuild with -Clean, run, and check: window title, tray icon, About dialog,
setup wizard (server enforced), Explorer sidebar/navigation entry, Start Menu name.
Setup wizard / login screen checklist (the unbranded 35.0 build shows "Server address", "Sign up", "Self-host"):
- No free-text server address field: login is locked to https://cloud.heyvalue.com.
- "Sign up" and "Self-host" buttons are removed, or point to HeyValue URLs (never nextcloud.com).
- No "Nextcloud" text on any wizard page.

**Stage D — installer (35.0).** Produce a Windows installer for HeyCloud using Craft packaging
(`craft --package nextcloud-client` pointed at our source; check `craft --help` and the blueprint for options).
Branded installer images/texts, no NEXTCLOUD_DEV. Document exact commands in scripts/package.ps1.
Test: install, run, uninstall; install next to official Nextcloud client.
Decided: MSI via WiX v3 (in-tree admin/win/msi, `BUILD_WIN_MSI=ON` + make-msi.bat); Craft only builds/collects.
Also in Stage D:
- Fix the legacy restart gap: when upgrading from HeyValueCloud, remove the old `heyvaluecloud` autostart entry
  (`HKCU\Software\Microsoft\Windows\CurrentVersion\Run\HeyValueCloud`), add the HeyCloud autostart, and launch
  HeyCloud after the install.
- Block the install cleanly (clear message, no half install) on unsupported Windows versions.
- Windows Sandbox test: install the 3.4.2 MSI → log in and sync → install the HeyCloud MSI →
  account and sync folder preserved, HeyValueCloud removed, HeyCloud running.

**Stage E — port to 4.0, then 3.17.** In that version's worktree: Stage A first, then cherry-pick the
`brand:` commits from heyvalue/35.0, fix conflicts, `compat:` fixes if needed, then Stage C checks and Stage D.
Same GUIDs everywhere.

**Stage L — Linux AppImage (35.0, branch heyvalue/35.0-linux).** See "Linux" above.
1. Write `scripts/linux/build-appimage.sh` (one command: pulls the upstream CI image, runs
   `admin/linux/build-appimage.sh` inside it with HeyCloud settings, output to `~/heyvalue/build/35.0-linux`).
2. Linux branding: application ID `com.heyvalue.cloud.desktopclient`, .desktop file, hicolor icons from
   branding/*.svg, autostart entry, Nautilus/Dolphin/Caja/Nemo integration names, keychain service name, D-Bus names —
   none may collide with the official Nextcloud client. URL scheme stays `nc`. Import from official Nextcloud disabled.
3. Updater: find out how the Linux/AppImage updater works (request, response, what the user sees) and **report
   before changing anything there**.
4. Test in WSLg: window opens, wizard locked to https://cloud.heyvalue.com (no Sign up / Self-host / Nextcloud text),
   About dialog, translations. Report exact commands and results.
   Open (needs a real Linux desktop VM): tray icon, Nautilus/Dolphin/Caja/Nemo integration, autostart at login,
   side by side with the official Nextcloud AppImage.
5. Record everything in BRANDING.md (new "Linux" section). Commits prefixed `linux:`. Ask before any push.

**macOS stages (branch heyvalue/35.0-macos; later 4.0 / 3.17 in their own -macos worktrees).** See "macOS" above.
Commits prefixed `macos:`. Report exact commands and results after each stage.

**Stage MA — unbranded baseline.** In a scratch worktree of upstream tag v35.0.3 (not the branded branch), build with
mac-crafter + `craftmaster.ini` for arm64, `--dev`, unsigned. Note: upstream's dev build still uses bundle ID
`com.nextcloud.desktopclient` (same as the installed official client), so it is **not launched on this Mac**: copy the
.app to the arm64 VM / Intel Mac and check there that the window opens and the wizard is shown. Fix environment/script
problems only. Then x86_64 under Rosetta and a make_universal.py merge (`lipo -archs` check). List anything Mircea
must install.

**Stage MB — macOS inventory (plan only).** Legacy 3.4.2 inventory (pkg + source, read-only, unprivileged reads only);
every macOS identifier, entitlement, plist string, icon pipeline (.icon / .icns), installer text/image, pkg scripts,
Sparkle settings; what the 35.0 Windows branding already covers on macOS. Write BRANDING.md "macOS". Change nothing else.

**Stage MC — apply branding (35.0).** DEVELOPMENT_TEAM 55XVMNHV6T, Sparkle public key + no Nextcloud keys,
plist strings, macOS app icon from branding/*.svg, installer background/texts, pkg pre/post scripts (legacy removal),
container migration of the HeyValueCloud config. Build `--dev` and signed non-dev; checks: menu-bar icon, About,
wizard locked to https://cloud.heyvalue.com (no Sign up / Self-host / Nextcloud text), Finder integration, login item
name in System Settings, no `com.nextcloud` / NKUJUXUJ3B anywhere in the bundle (grep).

**Stage MD — pkg (35.0).** `scripts/macos/build-pkg.sh`: universal build, inside-out signing, pkg, notarize, staple,
verify, TEST/RELEASE rules, export. Tests (Intel Mac + arm64 VM, docs/macos-test-checklist.md): clean install; 3.4.2 → HeyCloud upgrade (account + sync folder kept,
HeyValueCloud gone, no double sync, HeyCloud starts at login); side by side with official Nextcloud; uninstall;
Sparkle update TEST .90 → .91 against staging.

**Stage ME — port to 4.0, then 3.17.** Stage MA first for that version (its own craftmaster.ini pins), then
cherry-pick the `macos:` commits, adapt, same identifiers everywhere.

---

## Definition of done (per version)

- Clean build + installer produced without NEXTCLOUD_DEV
- No visible "Nextcloud" name or logo in UI, tray, installer, Start Menu, Explorer integration
- Setup wizard locked to https://cloud.heyvalue.com, login works
- Runs side by side with official Nextcloud client
- BRANDING.md and scripts/ up to date; all work committed on heyvalue/<version>
