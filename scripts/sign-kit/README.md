# HeyCloud sign kit — instructions for the signer

This kit turns the HeyCloud application files into a **signed** Windows installer (MSI) on the PC that holds the
code-signing certificate/token. It signs HeyCloud's own program files first (they are packed inside the MSI),
then builds the MSI (English with German, French, Italian and Spanish installer screens, like the official Nextcloud MSI), then signs the MSI. Every signature gets a **timestamp**, so it stays valid after the
certificate expires.

## Step 0 — check the zip BEFORE unzipping or running anything

HeyValue sends you the SHA-256 of the zip **separately** (phone or Signal), never together with the zip.
In PowerShell, in the folder with the zip:

```powershell
(Get-FileHash .\HeyCloud-35.0.3.2-x64-sign-kit.zip -Algorithm SHA256).Hash.ToLower()   # use your zip's name
```

Compare it character by character with the value you received. **If it differs, stop**: do not unzip, do not run
anything, and tell HeyValue. (A `.sha256` file that arrives together with the zip is no proof — use the value you
received separately.)

## You need (once)

1. Windows 10 or 11, 64-bit.
2. **WiX Toolset 3.14** — in PowerShell: `winget install --id WiXToolset.WiXToolset -e --version 3.14.1.8722`
   (if the setup asks for .NET Framework 3.5, allow it). Open a **new** PowerShell afterwards.
3. **signtool** (Windows SDK, "Signing Tools for Desktop Apps") and the HeyValue **Certum EV** code-signing
   certificate in the Windows certificate store `Cert:\CurrentUser\My`: plug in the Certum card, or log in to
   **SimplySign Desktop** (cloud card). Then find the certificate's **SHA-1 thumbprint**:
   `Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert | Format-List Subject, Issuer, Thumbprint, NotAfter`
   HeyValue's certificate (Hey Value Tech SRL, Certum EV, valid until 2028-09-29) has the thumbprint
   `4BFC5940B0E0411A63FD7F384D8971212E72CE06`.

## Run

Unzip the (checked) kit to a short path, e.g. `C:\sign\HeyCloud-…-sign-kit\`, open PowerShell there and run **one** of:

```powershell
# signtool + certificate in the store (EV token plugged in)
powershell -ExecutionPolicy Bypass -File .\sign-and-build.ps1 -CertThumbprint 0123456789ABCDEF0123456789ABCDEF01234567

# another signing command (still needs -CertThumbprint: that certificate is checked and must sign every file)
# {file} = the file to sign (the kit adds the quotes), {timestamp} = the timestamp server
powershell -ExecutionPolicy Bypass -File .\sign-and-build.ps1 -CertThumbprint 0123… -SignCommand 'signtool sign /sha1 0123… /fd sha256 /tr {timestamp} /td sha256 {file}'
```

Before anything is signed, the script looks the certificate up by `-CertThumbprint` in `Cert:\CurrentUser\My`,
shows its **Subject, Issuer, Thumbprint and NotAfter**, and **stops** if it is not found (plug in the card / open
SimplySign), is expired or not valid yet, is not a code-signing certificate, or — for a **RELEASE** kit — its
Subject does not contain `Hey Value Tech SRL` or it is not an EV certificate (policy `2.23.140.1.3`). There is no
option to skip these checks. If the thumbprint differs from HeyValue's known certificate above, the summary says so:
ask HeyValue before typing `YES`.

The first line says whether this is a **TEST** kit (a rehearsal: the signed MSI is checked by HeyValue but never
handed out; the zip name contains `-TEST`) or a **RELEASE** kit. Both are signed the same way.

The script then **lists the files it will sign** (name, size, date) and the signing command, and asks you to type
`YES`. It should list about 10 HeyCloud files (`heycloud*.exe`, `heycloud*.dll`, `CfApiShellExtensions.dll`,
`NCContextMenu.dll`, `NCOverlays.dll`, `NCMsiHelper64.dll`) plus the MSI. If the list looks wrong, type anything
else to cancel.

Timestamps: by default every signature is timestamped by `http://timestamp.digicert.com` (SHA-256). If it does
not answer, use `-TimestampUrl http://time.certum.pl` (Certum's RFC 3161 server). At the end the script checks that
**every** file is signed **by the checked certificate** and **timestamped**, and refuses to finish otherwise.

To check that WiX works before using the certificate: `.\sign-and-build.ps1 -DryRun` (builds an **unsigned** test
MSI — do not send it). `.\sign-and-build.ps1 -DryRun -CertThumbprint <sha1>` also runs the certificate checks
without signing. Other options: `-AlsoSignThirdParty` (also sign Qt/OpenSSL files without a signature — only if
HeyValue asks for it), `-Yes` (no confirmation question).

## Send back

The whole **`out`** folder: the signed `HeyCloud-…-x64.msi`, `SHA256SUMS.txt` and `sign-log.txt`.
If the script stops with an error, send `out\sign-log.txt` only.

Do not change anything in `harvest\` or `wix\`.
