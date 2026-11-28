# Size comparison: HeyCloud 35.0.3 vs official Nextcloud 35.0.3 (Windows x64)

Analysis only (2026-11-28); nothing changed in the build yet. Inputs (read-only, `C:\heyvalue\ref\work\`):
`HeyCloud.zip` (installed HeyCloud folder), `Nextcloud.zip` (installed Nextcloud folder), `Nextcloud-35.0.3-x64.msi`.
Both zips were unpacked into a scratch folder; the official MSI was only read through the Windows Installer
database API (nothing installed or extracted from it).

## Decisions (Mircea, 2026-11-28) and implementation

| # | Decision | Implemented in |
|---|---|---|
| 1 | Ship Qt translations + `qt.conf` | `package.ps1`: `qt.conf` (from `admin/win/nsi/qt.conf`) and `translations\` with `qt_<l>.qm` + its dependencies `qtbase_<l>.qm`, `qtmultimedia_<l>.qm` (QM dependency section of `qt_<l>.qm`) and `qtkeychain_<l>.qm`, for every client language and its base language (Qt covers 42 of the 64 client languages; not e.g. ro, el, et, id, th). The client only loads `qt_` and `qtkeychain_` catalogs (application.cpp:1316-1331), so Qt QML module strings (`qtdeclarative_*`) stay untranslated — would need a client change. |
| 2 | Remove duplicate ICU, unused libraries and other unused files via the packaging exclude list; conservative with Qt plugins | `scripts/package-exclude.txt` (applied by `package.ps1`); Qt plugin folders and QML module plugins are never listed. Safety gate in `package.ps1`: after filtering, every EXE/DLL must find all its imports in the app folder or Windows, else the build fails. |
| 3 | Release link flags `/OPT:REF /OPT:ICF`, no `/INCREMENTAL`; PDBs out of the MSI, archived per release | `scripts/release-flags.cmake` (`cmake -C`, keeps `/debug`); `package.ps1` copies Craft's `archive-dbg` to `C:\heyvalue\build\35.0-package\symbols-<version>\` (+ BUILD-INFO.txt) and fails if a `.pdb` is in the harvest dir. |
| 4 | Installer languages de/fr/it/es; **no ro-RO for now** (Mircea) | `package.ps1` sets `WISUBSTG`/`WILANGID` to the Windows SDK scripts (`Windows Kits\10\bin\<ver>\x64\`); our own installer texts (Windows-version message, progress texts) stay English. |
| 5 | `THIRD-PARTY-NOTICES.txt` with all shipped components and a GPL "Source code" line | `scripts/third-party/` (components.json, license texts fetched from each project's tag, make-notices.ps1, README.md); generated into the app folder by `package.ps1` with repo URL, release tag `heycloud-<version>` and commit. Fails if a shipped EXE/DLL is not covered or a version differs from Craft's install.db. |
| 6 | Push to heyvalue/35.0 after asking; blueprint fork changes pushed too | — (no blueprint changes were needed: the exclude list lives in this repo) |
## Headline

| | HeyCloud 35.0.3.0 | Nextcloud 35.0.3 (official) |
|---|---|---|
| Installed folder as copied | 2065 files, **247.7 MB** | 1568 files, 336.0 MB |
| What the MSI installs (File table) | 2065 files, 247.7 MB | **1559 files, 156.9 MB** |
| MSI file | 75.6 MB | 59.9 MB |
| Qt | **6.12.0** | 6.11.2 |

**The ~350 MB of the copied Nextcloud folder is misleading.** 179.1 MB of it are 9 `.pdb` debug-symbol files that are
**not in the official MSI** (its File table has 0 `.pdb`) and are dated 2026-03-23, while `nextcloud.exe` is from
2026-11-04: leftovers of an earlier Nextcloud install on the machine the folder was copied from (an MSI upgrade
does not delete files it never installed). What the official installer really installs is **156.9 MB**, so
**HeyCloud is ~91 MB larger**, not smaller.

Where our extra ~91 MB comes from (details below):

| Cause | Extra size |
|---|---|
| ICU shipped twice (unversioned copies of icudt/icuin/icuuc/… next to the versioned *78 files) | 38.5 MB |
| GLib / Cairo / gettext / libxml2 / turbojpeg … family pulled in by Craft (harfbuzz build deps), never loaded | 19.4 MB |
| Our own binaries ~2× bigger: linked `/debug /INCREMENTAL` (CMake RelWithDebInfo default), no `/OPT:REF /OPT:ICF` | ~15 MB |
| Other unused files: Qt modules, QML dev tools, gettext `data\`, build scripts, vcamp140, pkcs11 engine | ~11 MB |
| Qt 6.12 vs 6.11 module layout (styles split into modules, `.qml`/`.png` sources) | ~+8 MB net, version difference |
| Missing on our side: Qt translations (−7.3 MB), qmltooling (−1.0), plugins.qmltypes (−1.4) | −9.7 MB |

## Method

- File-by-file comparison with normalised names (lower case, `nextcloud` ↔ `heycloud`, the official client's `qml\`
  prefix removed — Craft merges QML modules into the app root for HeyCloud). 2065 vs 1568 files; 582 only in
  HeyCloud (86.5 MB), 83 only in the Nextcloud folder (incl. the 9 stale PDBs).
- **Dependency closure** (`dumpbin /dependents`, recursive) starting from everything the client loads: the two
  `.exe`, our DLLs (VFS plugins are loaded at runtime), the shell extensions, every Qt plugin and every QML plugin
  DLL. Root-folder DLLs never reached are unused. Result: **HeyCloud 53 of 150 root DLLs unused (64.2 MB)** when the
  developer QML modules (qmlls, QtTest) are not counted as roots; **official Nextcloud: 4 of 74 unused (0.7 MB)** —
  only VC++ runtime extras that both ship.
- Limitation: DLLs loaded by name at runtime (LoadLibrary) don't appear as imports. Checked by hand for the relevant
  candidates (OpenSSL modules, PKCS#11 engine, Qt plugins, VFS plugins) — see "needed?".

## By category (installed sizes)

| Category | HeyCloud MB | Nextcloud folder MB | only HC / only NC (files) | Notes |
|---|---:|---:|---|---|
| Debug symbols (.pdb) | 0.0 | 179.1 | 0 / 9 | NC: stale, not from the MSI |
| Qt modules (Qt6*.dll) | 77.1* | 54.9 | 36 / 0 | Qt 6.12 vs 6.11; 9 unused modules on our side |
| ICU | 76.7 | 37.6 | 7 / 0 | duplicates on our side |
| Client binaries (exe/dll, ours) | 29.6 | 14.3 | 0 / 0 | linker flags |
| Other (3rd-party libs, scripts) | 29.4 | 8.8 | 57 / 1 | GLib/Cairo/gettext family, build scripts |
| Client translations (i18n) | 9.4 | 9.4 | 0 / 0 | identical |
| QML modules | 7.2 | 10.8 | 340 / 31 | layout differs by Qt version; NC has `plugins.qmltypes` |
| OpenSSL | 8.0 | 8.1 | 0 / 0 | both 3.6.5, no `ossl-modules` in either |
| Qt/KF translations (qt_*.qm) | 0.0 | 7.3 | 0 / 32 | **missing on our side** |
| `data\` (gettext locale, ICU license, qlogging) | 4.4 | — | 138 / 0 | not needed |
| VC++ runtime (app-local) | 1.8 | 1.7 | 1 / 0 | 14.44 vs 14.38; `vcamp140.dll` extra |
| Shell extensions | 2.5 | 0.7 | 0 / 0 | linker flags |
| Qt plugins: platforms | 2.1 | 0.9 | 3 / 0 | `qdirect2d.dll` etc. (Qt 6.12) |
| Qt plugins: qmltooling | 0.0 | 1.0 | 0 / 12 | QML debugger |
| KDE/KF6 | 1.1 | 0.6 | 47 / 0 | KArchive translations |
| Qt plugins: tls, styles, imageformats, sqldrivers, iconengines, generic, networkinformation | ≈1.2 | ≈1.4 | 0 / 0 | same set |
| QtWebEngine | 0 | 0 | — | neither ships it |
| Icons/themes | ~0 | ~0 | — | in the binaries / `visualelements\` |

\* includes Qt modules that are unused (4.2 MB) and Qt-6.12-only modules.

## Item table

| Item | Size | Where | Needed? | Recommendation |
|---|---:|---|---|---|
| `.pdb` debug symbols (nextcloud.pdb, nextcloudsync.pdb, CfApiShellExtensions.pdb, …) | 179.1 MB | NC folder only (not in NC MSI) | No — crash analysis only | **Irrelevant** for the comparison. Don't ship; keep Craft's `archive-dbg` symbols for crash analysis. |
| ICU unversioned copies `icudt.dll`, `icuin.dll`, `icuuc.dll`, `icuio.dll`, `icutu.dll`, `icutest.dll` | 38.5 MB | HC only | No — byte-identical to the *78 files, imported by nothing | **Leave out** (collection exclude). |
| ICU `icuio78`, `icutu78`, `icutest78` | 0.7 MB | HC only | No — Qt uses icuuc/icuin/icudt only | **Leave out**. |
| GLib/Cairo/gettext family: glib, gio, gobject, girepository, gmodule, gthread, ffi, pcre2-8/-32/-posix, intl, iconv, gettext*, textstyle, unistring, asprintf, libxml2, cairo*, pixman, harfbuzz-subset/-cairo/-icu, turbojpeg, spng, brotlienc (29 DLLs) | 19.4 MB | HC only | No — none is imported by anything the client loads (they come in as Craft runtime deps of harfbuzz/gettext) | **Leave out**. |
| `pkcs11.dll` (libp11 OpenSSL engine) | 0.3 MB | HC only | No — the client calls libp11's API directly (`libp11.dll`, shipped by both); NC doesn't ship it | **Leave out**. |
| Unused Qt modules: Qt6DBus, Qt6PrintSupport, Qt6QuickWidgets, Qt6OpenGLWidgets, Qt6SvgWidgets, Qt6Concurrent, Qt6QmlCompiler, Qt6Test, Qt6QuickTest | 4.2 MB | HC only | No (QmlCompiler/Test only used by qmlls/QtTest) | **Leave out**. |
| QML dev tools: `qmlls\` (language server), `QtTest\` (QML test module), `QmlTime\` | 1.5 MB | HC only | No | **Leave out**. |
| `data\` (gettext `locale\*.mo`, gettext-1.0, ICU data dir with LICENSE, qlogging-categories6) | 4.4 MB | HC only | No (ICU license text should go into a notices file instead) | **Leave out**. |
| Build/dev scripts in the app root: `qt-cmake*.bat`, `qt-configure-module.bat`, `qt-internal-*.bat`, `qt_cyclonedx_generator.py`, `qt-android-runner.py`, `*-config`, `gettextize`, `autopoint`, `glib-*`, `gdbus-codegen`, `c_rehash.pl`, `po-fetch`, `spit` … | 0.3 MB | HC only | No | **Leave out** (blueprint blacklist only strips `.exe`). |
| `vcamp140.dll` (C++ AMP) | 0.4 MB | HC only | No | **Leave out**. Other unused VC++ files (vccorlib140, concrt140, vcruntime140_threads, msvcp140_codecvt_ids) ship in both — irrelevant. |
| Our binaries: heycloud.exe 12.4 MB (NC 7.0), heycloudcmd 7.8 (3.6), heycloudsync 5.7 (2.6), CfApiShellExtensions 1.7 (0.4), … | 29.6 vs 14.3 MB | both | Yes | **Change link flags** for package builds: `/INCREMENTAL:NO /OPT:REF /OPT:ICF` (keep `/debug` → separate PDBs). Craft uses CMake's RelWithDebInfo default `/debug /INCREMENTAL`; `.text` of heycloud.exe is 7.1 MB vs 2.8 MB. Expect ~−15 MB. Needs a build + regression test. |
| Qt translations `translations\qt_*.qm` (32 languages) | 7.3 MB | NC only | **Yes, for non-English users**: `Application::setupTranslations` loads `qt_<lang>`, `qtbase_<lang>`, `qtkeychain_<lang>` from `QLibraryInfo::TranslationsPath` (application.cpp:1316-1328). Without them Qt's own texts (standard OK/Cancel/Yes/No buttons, file and message dialogs, QML dialogs) stay English while the client's texts are translated. | **Add**: dropped by the blueprint blacklist line `translations/.*`; ship `translations\qt_*.qm` (+ `qtbase_*.qm`, `qtkeychain_*.qm` if present in C:\CraftRoot\translations, 314 files there) together with `qt.conf` (next row). Verify with a German Windows UI in Sandbox. |
| `qt.conf` (`[Paths] Prefix = .`, Plugins/Imports/Qml2Imports = .) | 0.1 KB | NC only | Yes together with the translations: without it `QLibraryInfo::TranslationsPath` is not the app folder (plugins/QML still work because Qt also searches the app dir) | **Add** (blueprint blacklists `bin/qt\.conf`; upstream has `admin/win/nsi/qt.conf` with the same content the legacy build used). |
| `qmltooling\qmldbg_*.dll` (QML debugger/profiler, 12 files) | 1.0 MB | NC only (also in legacy 3.4.2) | No — only used when a QML debugging connector is explicitly enabled | **Leave out** (and better not ship debugger hooks in release builds). |
| `plugins.qmltypes` (~30 files) | 1.4 MB | NC only | No — type metadata for tooling, not loaded at runtime | **Leave out** / irrelevant. |
| Qt 6.12-only modules and files: `Qt6QuickControls2FluentWinUI3.dll` (style moved out of the plugin, 3.5 MB; NC has a 3.2 MB plugin instead), `Qt6QuickNativeStyle`, `Qt6QuickDialogs2QuickImpl`, `Qt6LabsStyleKit*`, `Qt6QuickVectorImage*`, `platforms\qdirect2d.dll`, 131 `.qml` + 90 `.png` under `QtQuick\` | ≈ +8 MB net | HC only | Yes/partly — reached from QML plugins we ship | **Irrelevant** (Qt version difference). Optional later: trim unused QtQuick.Controls styles (Material/Universal/Imagine/Fusion/FluentWinUI3) if the client only uses one — needs a runtime check, not size-critical. |
| QtWebEngine | 0 | neither | No — 35.0 doesn't use it although the blueprint option `buildWithWebEngine` defaults to True | **Irrelevant**. |
| OpenSSL 3.6.5 (`libcrypto`, `libssl`) | 8.0 MB | both | Yes | Same. No `ossl-modules\legacy.dll` in either (legacy algorithms unavailable in both). |
| KF6Archive + KArchive translations (`karchive6_qt.qm`, 47 files) | +0.5 MB | HC only (translations) | Yes (localised archive errors) | **Keep**. |
| Client translations `i18n\client_*.qm` (64) | 9.4 MB | both | Yes | Same. |
| VC++ runtime (msvcp140*, vcruntime140*, …) app-local | 1.8 MB | both | Yes | Same approach (app-local, no vc_redist). |

**If all "leave out" items and the link flags are applied: ≈ 247.7 − 70 − 15 ≈ 163 MB; adding Qt translations +
qt.conf: ≈ 170 MB** — in line with the official 156.9 MB (Qt 6.12 is a bit larger). All of this belongs in the
collection step (blueprint blacklist or a HeyCloud filter in `scripts/package.ps1`) and the CMake/Craft link flags —
no client source changes. Every removal must be followed by the dependency-closure check and a Sandbox run.

## Installer properties

| Property | HeyCloud MSI | Official Nextcloud MSI |
|---|---|---|
| Technology | WiX 3.14, same in-tree templates | WiX (same templates) |
| Scope | per-machine (`ALLUSERS=1`, `InstallScope=perMachine`) | per-machine (`ALLUSERS=1`) |
| Install folder | `Program Files\HeyCloud` | `Program Files\Nextcloud` |
| Version | 35.0.3.0 | 35.0.3.20261104 (build number = date) |
| UpgradeCode | legacy HeyValueCloud `{428A71CC-…}` | Nextcloud `{FD2FCCA9-…}` |
| Upgrade rule | any version (`VersionMin 0`, downgrades allowed) | same |
| VC++ redistributable | not included (app-local CRT DLLs) | not included (app-local CRT DLLs) |
| Features | Client (required), Integration for Windows Explorer, Start Menu Shortcut, Desktop Shortcut | same |
| UI | WixUI_FeatureTree, no license page | same |
| Launch condition | Windows build ≥ 17763 (Windows 10 1809) | **none** |
| Extra custom actions | legacy autostart migration, launch after legacy upgrade | — |
| ARP links | https://heyvalue.com/ | https://nextcloud.com/ |
| Payload | 2065 files, 247.7 MB → 75.6 MB MSI | 1559 files, 156.9 MB → 59.9 MB MSI |
| Installer UI languages | **English only** (`make-msi.bat` builds only en-us because `WISUBSTG`/`WILANGID` are not set) | English + **German, French, Italian, Spanish** (embedded transforms 1031/1036/1040/3082, template `x64;1033,1031,1036,1040,3082`) |

Note: the official version uses `MIRALL_VERSION_BUILD` = build date (20261104). Our `-VersionBuild` should likewise
be raised for every release (feed comparisons use all 4 parts).

## Licensing (third-party notices)

- **Official Nextcloud ships no license/notice files at all** (none in the MSI File table, none in the installed
  folder). The client's Legal notice shows only the GPL text and copyright (legalnotice.cpp).
- **HeyCloud ships one by accident**: `data\icu\78.3\LICENSE` (Unicode License v3) inside the gettext/ICU `data\` folder
  that we want to remove.
- Several bundled components require their license/notice text to accompany binary distributions, e.g. Qt and KF6
  (LGPL-3.0/2.1: license text + how to obtain the source), OpenSSL 3 (Apache-2.0: LICENSE/NOTICE), ICU (Unicode
  License v3), libp11 (LGPL-2.1), qtkeychain (BSD-2-Clause), KDSingleApplication (MIT), zlib, brotli, harfbuzz,
  freetype, libpng, zstd, bzip2/xz, pcre2, sqlite, plus the GPL source offer for the client itself (our public fork
  https://github.com/mdobra/heyvalue-desktop).
- **Recommendation: add** a `THIRD-PARTY-NOTICES.txt` (generated from the Craft package metadata/licenses of the
  packages that are actually collected) next to `heycloud.exe`, and reference it from the About/Legal notice or the
  installer. Doing this better than upstream costs little and avoids an LGPL/Apache-2.0 compliance gap. Final list
  after the "leave out" cleanup.

## Next steps (proposed, not done)

1. Collection filter (blueprint blacklist additions or a HeyCloud filter step in `package.ps1`): unversioned ICU +
   unused ICU libs, GLib/Cairo/gettext family, pkcs11 engine, unused Qt modules, qmlls/QtTest/QmlTime, `data\`, build
   scripts, vcamp140.
2. Ship `qt.conf` and the Qt translations (`translations\qt_*.qm`, `qtbase_*`, `qtkeychain_*`).
3. Release link flags `/INCREMENTAL:NO /OPT:REF /OPT:ICF` for package builds.
4. `THIRD-PARTY-NOTICES.txt`.
4b. Installer UI languages like the official MSI: set `WISUBSTG` / `WILANGID` (Windows Installer SDK sample scripts
   `WiSubStg.vbs`, `WiLangId.vbs`) in `package.ps1` so `make-msi.bat` embeds de/fr/it/es transforms (~1 min each).
5. After each change: dependency-closure check (no missing imports), `msiexec /a` + clean-PATH start, Sandbox run
   (incl. German UI for the translations).
