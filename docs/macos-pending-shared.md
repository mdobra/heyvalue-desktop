# macOS — pending changes to shared files

Changes that the macOS work (branch `heyvalue/35.0-macos`) needs in files shared with Windows/Linux.
They are **not** made on `heyvalue/35.0`; Mircea applies them when merging. Keep this list current.

Status legend: **open** = not yet applied on heyvalue/35.0.

---

## 1. CLAUDE.md — "Brand" section (open)

Add after the `Update URL STAGING` lines:

```
macOS artifacts             = HeyCloud-<ver>[-TEST]-universal.pkg (signed + notarized + stapled)
                              + HeyCloud-<ver>[-TEST]-universal.pkg.tbz (Sparkle archive, EdDSA-signed)
Sparkle public EdDSA key    = <public key, filled in once Mircea has generated the key pair>
macOS bundle ID             = com.heyvalue.cloud.desktopclient (team 55XVMNHV6T)
```

In "Updater — own update server", bullet "Artifact naming (enforced)": add the macOS example
`HeyCloud-35.0.3.90-TEST-universal.pkg` vs. `HeyCloud-35.0.3.2-universal.pkg`, and
"macOS follows the same rules on its own branch (see "macOS")".

In the Linux bullet ("Linux builds are done in WSL …"), add the macOS equivalent:
"macOS builds are done on the Mac mini on heyvalue/35.0-macos. On heyvalue/35.0 never edit macOS build scripts
(scripts/macos/)."

## 2. CLAUDE.md — "Rules" (open)

Commit prefixes: add `macos:` — "On heyvalue/*-macos all commits are prefixed `macos:`."

## 3. docs/update-server.md — new section "macOS (Sparkle)" (open)

Client side contract (35.0.3, Sparkle 2; verify again per version):

**Request** (built by `Updater::updateUrl()` / `getQueryParams()`, used by Sparkle verbatim as feed URL):

```
GET <APPLICATION_UPDATE_URL>?client=<sysinfo>&version=35.0.3.N&platform=macos&osRelease=macos
    &osVersion=<e.g. 26.7>&kernelVersion=<darwin>&oem=HeyCloud&buildArch=<arm64|x86_64>
    &currentArch=<arm64|x86_64>&versionsuffix=&channel=<stable|beta>&sparkle=true
```

- `buildArch` is the slice that is running (the app is universal; on Apple Silicon under Rosetta it is x86_64).
- `fileprovider=true` is added only by File Provider builds (OFF for 35.0.3).
- Sparkle's own User-Agent: `HeyCloud/<version> Sparkle/<version>`.
- Keep the trailing slash in the base URL (same rule as Windows).

**Response:** HTTP 200, `Content-Type: application/rss+xml` (or `application/xml`), a Sparkle appcast:

```xml
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>HeyCloud</title>
    <item>
      <title>HeyCloud 35.0.3.3</title>
      <pubDate>…RFC 822 date…</pubDate>
      <sparkle:version>…CFBundleVersion of the new build (exact format confirmed in Stage MC)…</sparkle:version>
      <sparkle:shortVersionString>35.0.3</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
      <enclosure url="https://updates.heyvalue.com/cloud/…/HeyCloud-35.0.3.3-universal.pkg.tbz"
                 length="<bytes>" type="application/octet-stream"
                 sparkle:edSignature="<output of sign_update>"
                 sparkle:installationType="package"/>
    </item>
  </channel>
</rss>
```

- **No update:** the same document with no `<item>` (HTTP 200).
- One universal archive for both architectures.
- `sparkle:edSignature` / `length` come from `sign_update --account heycloud <file>` on the signing Mac.
- Exact enclosure attributes for a pkg update are confirmed in the Stage MD update test (TEST .90 → .91 on staging);
  update this section then.
- Staging (`https://updates.heyvaluex.com/cloud/`) must serve only TEST archives; production only RELEASE archives.

**Legacy HeyValueCloud 3.4.2 on macOS:** built without Sparkle; its passive notifier asks
`https://cloud.heyvalue.com/cloud-download/?…&platform=macos…` and expects the old ownCloud-style XML
(`<owncloudclient><version>…</version><versionstring>…</versionstring><web>…</web></owncloudclient>`).
This is the only channel to tell legacy Mac users to install HeyCloud (a `<web>` link to the download page).
Check what that URL serves today before changing anything there (it is on the cloud server, not the update server).
