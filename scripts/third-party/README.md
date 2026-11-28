# Third-party notices

`make-notices.ps1` writes `THIRD-PARTY-NOTICES.txt` into the app folder; `scripts\package.ps1` runs it for every
build, so the file is installed next to `heycloud.exe`.

- `components.json` — every shipped component: name, version, SPDX license, copyright, homepage, which files it
  covers (regexes on paths relative to the app folder) and which license texts to include.
- `licenses/` — license texts. Fetched on 2026-11-28 from each project's tag of the shipped version
  (OpenSSL 3.6.5, zlib 1.3.1, brotli 1.2.1, zstd 1.5.7, libb2 0.98.1, PCRE2 10.44, libpng 1.6.45,
  libjpeg-turbo 3.2.0, HarfBuzz 11.2.0, libp11 0.4.21, QtKeychain 0.18.0, KDSingleApplication 1.2.0,
  KArchive 6.32.0, Qt 6.12.0 LGPL-3.0/GPL-3.0; bzip2 1.0.8 from the GitLab mirror, FreeType 2.14.1 from the
  GitHub mirror); ICU 78.3 and XZ 5.8.4 texts are the copies Craft installed with those exact versions.
  The client's own license comes from `/LICENSES/GPL-2.0-or-later.txt` in this repo.

The generator fails the build when:
- a shipped EXE/DLL matches no component (new dependency → add it with its license text), or matches two;
- a version in `components.json` differs from Craft's `install.db` (dependency updated → update the entry and,
  if the license changed, its text);
- a license text file is missing.

Not covered automatically: third-party code bundled *inside* Qt (listed by Qt at
https://doc.qt.io/qt-6/licenses-used-in-qt.html, referenced in the notices) and non-DLL data files.
