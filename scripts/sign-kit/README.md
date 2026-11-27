# HeyCloud sign kit — instructions for the signer

This kit turns the HeyCloud application files into a **signed** Windows installer (MSI) on the PC that holds the
code-signing certificate/token. It signs HeyCloud's own program files first (they are packed inside the MSI),
then builds the MSI, then signs the MSI.

## You need (once)

1. Windows 10 or 11, 64-bit.
2. **WiX Toolset 3.14** — in PowerShell: `winget install --id WiXToolset.WiXToolset -e --version 3.14.1.8722`
   (if the setup asks for .NET Framework 3.5, allow it). Open a **new** PowerShell afterwards.
3. Your signing tool, one of:
   - **signtool** with the certificate/token in the Windows certificate store (typical USB EV token).
     signtool comes with the Windows SDK ("Signing Tools for Desktop Apps"). You need the certificate's
     **SHA-1 thumbprint**: `Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert | Format-List Subject, Thumbprint`
   - **a cloud signing service** (e.g. Azure Trusted Signing, DigiCert KeyLocker, SSL.com eSigner): you need its
     command line that signs one file. Check your provider's documentation for the exact syntax.

## Run

Unzip the kit to a short path, e.g. `C:\sign\HeyCloud-…-sign-kit\`, open PowerShell there and run **one** of:

```powershell
# signtool + certificate in the store (EV token plugged in)
powershell -ExecutionPolicy Bypass -File .\sign-and-build.ps1 -CertThumbprint 0123456789ABCDEF0123456789ABCDEF01234567

# any other signing tool: put {file} where the file path goes (the kit adds the quotes)
powershell -ExecutionPolicy Bypass -File .\sign-and-build.ps1 -SignCommand 'signtool sign /fd sha256 /tr http://timestamp.digicert.com /td sha256 /dlib C:\path\Azure.CodeSigning.Dlib.dll /dmdf C:\path\metadata.json {file}'
```

The token may ask for its PIN once per file (about 15 files). To check that WiX works before using the token:
`powershell -ExecutionPolicy Bypass -File .\sign-and-build.ps1 -DryRun` (builds an **unsigned** test MSI — do not send it).

Options: `-TimestampUrl <url>` (default http://timestamp.digicert.com), `-AlsoSignThirdParty` (also sign
Qt/OpenSSL files that have no signature yet — only if HeyValue asks for it).

## Send back

The whole **`out`** folder: the signed `HeyCloud-…-x64.msi`, `SHA256SUMS.txt` and `sign-log.txt`.
The script stops with an error if any signature is not valid — then send `out\sign-log.txt` only.

Do not change anything in `harvest\` or `wix\`.
