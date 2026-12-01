# HeyCloud sign kit - runs on the SIGNING PC (where the code-signing token is).
#
#   powershell -ExecutionPolicy Bypass -File sign-and-build.ps1 -CertThumbprint <sha1 of the code-signing cert>
#   powershell -ExecutionPolicy Bypass -File sign-and-build.ps1 -CertThumbprint <sha1> -SignCommand '<your signing command with {file} and {timestamp}>'
#   powershell -ExecutionPolicy Bypass -File sign-and-build.ps1 -DryRun      # no signing: test that WiX links
#   powershell -ExecutionPolicy Bypass -File sign-and-build.ps1 -DryRun -CertThumbprint <sha1>   # + test the certificate checks
#
# Steps: 0. check the certificate (Cert:\CurrentUser\My, by -CertThumbprint; no option skips this), show it and the
#           files to sign, ask for confirmation (-Yes skips only the question)
#        1. sign our binaries in .\harvest (they are packed INTO the MSI, so they must be signed first)
#        2. link the MSI with WiX v3 (candle + light, same as make-msi.bat)   3. sign the MSI
#        4. verify every signature: Valid AND timestamped (an untimestamped signature dies with the certificate)
#        5. write out\SHA256SUMS.txt and out\sign-log.txt
# Send back the whole .\out folder.
param(
    [string]$CertThumbprint = "",
    # Any signing command; {file} is replaced by the quoted file path, {timestamp} by -TimestampUrl. Run once per file.
    # It MUST timestamp (RFC 3161, SHA-256); step 4 rejects signatures without a timestamp.
    [string]$SignCommand = "",
    # RFC 3161 timestamp server used for every signature (signtool /tr ... /td sha256). Alternative: http://time.certum.pl
    [string]$TimestampUrl = "http://timestamp.digicert.com",
    # Also sign third-party PE files that are not signed yet (Qt, OpenSSL, ...). Default: only HeyCloud's own files.
    [switch]$AlsoSignThirdParty,
    [switch]$DryRun,
    # do not ask for confirmation before signing (for automation)
    [switch]$Yes
)
$ErrorActionPreference = "Stop"
$kit = $PSScriptRoot
$harvest = Join-Path $kit "harvest"; $wix = Join-Path $kit "wix"; $out = Join-Path $kit "out"
$info = Get-Content (Join-Path $kit "kit-info.json") -Raw | ConvertFrom-Json
New-Item -ItemType Directory -Force $out | Out-Null
$logFile = Join-Path $out "sign-log.txt"
"HeyCloud sign kit $($info.msiName)  built from git $($info.gitRevision) on $($info.created)" | Set-Content $logFile -Encoding UTF8
# UTF-8 log (Tee-Object -Append would write UTF-16 into the file in Windows PowerShell)
function Log([string]$m) { Add-Content -Path $logFile -Value $m -Encoding UTF8; Write-Host $m }
function Stop-Kit([string]$m) { Log "ERROR: $m"; throw $m }
# kits made before 2026-11-29 have no kind/updateUrl -> test kits
$kitKind = if ($info.kind) { $info.kind } else { "test" }
# naming rule: test MSIs contain "-TEST", release MSIs never do (kits from 2026-11-29 on)
if ($info.kind -eq "release" -and $info.msiName -cmatch "-TEST") { throw "Release kit with a TEST MSI name ($($info.msiName)) - stop and tell HeyValue" }
if ($info.kind -eq "test" -and $info.msiName -cnotmatch "-TEST") { throw "Test kit without -TEST in the MSI name ($($info.msiName)) - stop and tell HeyValue" }
Log ">> Kit type: $($kitKind.ToUpper())$(if ($info.updateUrl) { ", update URL $($info.updateUrl)" })$(if ($kitKind -ne 'release') { ' - signing rehearsal, the MSI is not for distribution' })"

# -CertThumbprint is required for signing, also with -SignCommand: it selects the certificate that is checked below
if (-not $DryRun -and -not $CertThumbprint) { throw "Give -CertThumbprint <sha1 of the code-signing certificate> (with or without -SignCommand), or -DryRun to only test the build." }
if (-not $env:WIX -or -not (Test-Path (Join-Path $env:WIX "bin\light.exe"))) { throw "WiX Toolset v3 not found. Install: winget install --id WiXToolset.WiXToolset -e --version 3.14.1.8722 (then open a new PowerShell)" }

# --- certificate check (before the confirmation; there is deliberately NO option to skip it) ---------------------------
# HeyValue's certificate: Certum EV code signing, Hey Value Tech SRL, valid until 2028-09-29. INFORMATION ONLY:
# shown in the summary; any certificate that passes the checks below is accepted (e.g. a renewed one).
$expectedThumbprint = "4BFC5940B0E0411A63FD7F384D8971212E72CE06"
$cert = $null
if ($CertThumbprint) {
    # thumbprints copied from the certificate dialog carry spaces and invisible characters
    $CertThumbprint = ($CertThumbprint -replace '[^0-9A-Fa-f]', '').ToUpper()
    $cert = Get-ChildItem Cert:\CurrentUser\My | Where-Object { $_.Thumbprint -eq $CertThumbprint } | Select-Object -First 1
    if (-not $cert) { Stop-Kit "Certificate $CertThumbprint not found in Cert:\CurrentUser\My - conecteaza cardul sau deschide SimplySign (plug in the card / log in to SimplySign Desktop), then run again." }
    $now = Get-Date
    # EV code signing = certificate policy 2.23.140.1.3, i.e. DER bytes 06 05 67 81 0C 01 03 in the policies extension
    $isEV = [bool]@($cert.Extensions | Where-Object { $_.Oid.Value -eq "2.5.29.32" -and [BitConverter]::ToString($_.RawData) -match "06-05-67-81-0C-01-03" }).Count
    Log ">> Certificate (Cert:\CurrentUser\My):"
    Log "   Subject     $($cert.Subject)"
    Log "   Issuer      $($cert.Issuer)"
    Log "   Thumbprint  $($cert.Thumbprint)  $(if ($cert.Thumbprint -eq $expectedThumbprint) { '(= HeyValue Certum EV certificate)' } else { "(NOT the known HeyValue certificate $expectedThumbprint)" })"
    Log "   NotBefore   $($cert.NotBefore.ToString('yyyy-MM-dd HH:mm'))"
    Log "   NotAfter    $($cert.NotAfter.ToString('yyyy-MM-dd HH:mm'))"
    Log "   EV policy   $(if ($isEV) { 'yes (2.23.140.1.3)' } else { 'NO' })"
    $problems = @()
    if ($cert.NotAfter -lt $now) { $problems += "the certificate EXPIRED on $($cert.NotAfter.ToString('yyyy-MM-dd HH:mm'))" }
    if ($cert.NotBefore -gt $now) { $problems += "the certificate is not valid yet (valid from $($cert.NotBefore.ToString('yyyy-MM-dd HH:mm')))" }
    if (@($cert.EnhancedKeyUsageList.ObjectId) -notcontains "1.3.6.1.5.5.7.3.3") { $problems += "not a code-signing certificate (EKU 1.3.6.1.5.5.7.3.3 missing)" }
    if ($kitKind -eq "release") {
        if ($cert.Subject -notlike "*Hey Value Tech SRL*") { $problems += "RELEASE kit: the Subject does not contain 'Hey Value Tech SRL'" }
        if (-not $isEV) { $problems += "RELEASE kit: not an EV code-signing certificate (policy 2.23.140.1.3 missing)" }
    }
    if ($problems.Count) { Stop-Kit ("Certificate $($cert.Thumbprint) rejected: " + ($problems -join "; ") + ". Nothing was signed.") }
    Log "   checks      OK (found, valid now, code signing$(if ($kitKind -eq 'release') { ', Hey Value Tech SRL, EV' }))"
} else {
    Log ">> Certificate: not checked (dry run without -CertThumbprint)"
}

$signtool = $null
if (-not $DryRun -and -not $SignCommand) {
    $signtool = (Get-Command signtool.exe -ErrorAction SilentlyContinue).Source
    if (-not $signtool) {
        $signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" -ErrorAction SilentlyContinue |
            Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
    }
    if (-not $signtool) { throw "signtool.exe not found (install the Windows SDK 'Signing Tools for Desktop Apps', or use -SignCommand)" }
}

function Invoke-Sign([string]$file, [string]$description = "") {
    if ($DryRun) { Log "  (dry run) would sign $file"; return }
    if ($SignCommand) {
        $cmd = $SignCommand.Replace("{timestamp}", $TimestampUrl).Replace("{file}", "`"$file`"")
        Log "  $cmd"
        # Start-Process passes the command line unchanged (Windows PowerShell would mangle the quotes in "cmd /c $cmd")
        $o = [IO.Path]::GetTempFileName(); $e = [IO.Path]::GetTempFileName()
        $p = Start-Process cmd.exe -ArgumentList "/c", $cmd -NoNewWindow -Wait -PassThru -RedirectStandardOutput $o -RedirectStandardError $e
        Get-Content $o, $e | ForEach-Object { Log "    $_" }
        Remove-Item $o, $e -ErrorAction SilentlyContinue
        $global:LASTEXITCODE = $p.ExitCode
    } else {
        $a = @("sign", "/sha1", $CertThumbprint, "/fd", "sha256", "/tr", $TimestampUrl, "/td", "sha256")
        if ($description) { $a += @("/d", $description) }
        & $signtool @a $file 2>&1 | ForEach-Object { Log "    $_" }
    }
    if ($LASTEXITCODE -ne 0) { throw "signing failed for $file ($LASTEXITCODE)" }
}

# --- 0. what will be signed, confirmation ------------------------------------------------------
$own = @(Get-ChildItem $harvest -File | Where-Object { $_.Name -match $info.ownBinariesRegex })
$own += Get-Item (Join-Path $wix "NCMsiHelper64.dll")      # MSI custom-action DLL, also ours
if ($AlsoSignThirdParty) {
    $own += Get-ChildItem $harvest -Recurse -File -Include *.exe, *.dll |
        Where-Object { $_.Name -notmatch $info.ownBinariesRegex -and (Get-AuthenticodeSignature $_.FullName).Status -eq "NotSigned" }
}
Log ">> Files to sign ($($own.Count) + the MSI $($info.msiName)), timestamp server $TimestampUrl :"
foreach ($f in $own) { Log ("   {0,-34} {1,10:N0} bytes  {2:yyyy-MM-dd HH:mm}" -f $f.Name, $f.Length, $f.LastWriteTime) }
Log "   signing with: $(if ($DryRun) { 'nothing (dry run)' } elseif ($SignCommand) { $SignCommand } else { "signtool /sha1 $CertThumbprint /fd sha256 /tr $TimestampUrl /td sha256" })"
if (-not $Yes) {
    $answer = Read-Host "Sign these files and build the MSI? Type YES to continue"
    if ($answer -cne "YES") { Log "Cancelled by the signer."; exit 2 }
}

# --- 1. sign binaries --------------------------------------------------------------------------
Log ">> 1. Signing binaries"
foreach ($f in $own) { Invoke-Sign $f.FullName }

# --- 2. link the MSI -----------------------------------------------------------------------------
Log ">> 2. Building the MSI with WiX"
$productCode = [guid]::NewGuid().ToString().ToUpper()   # new ProductCode per build (make-msi.bat uses uuidgen)
Log "   ProductCode $productCode"
Push-Location $wix
try {
    & "$env:WIX\bin\candle.exe" -nologo -dcodepage=1252 "-dProductCode=$productCode" -dPlatform=x64 -arch x64 "-dHarvestAppDir=$harvest" -ext WixUtilExtension `
        NCMsiHelper.wxs WinShellExt.wxs collect.wxs Nextcloud.wxs RegistryCleanupCustomAction.wxs 2>&1 | ForEach-Object { Log "    $_" }
    if ($LASTEXITCODE -ne 0) { throw "candle failed ($LASTEXITCODE)" }
    $msi = Join-Path $out $info.msiName
    $objs = "NCMsiHelper.wixobj", "WinShellExt.wixobj", "collect.wixobj", "Nextcloud.wixobj", "RegistryCleanupCustomAction.wixobj"
    # installer UI languages, same as make-msi.bat: en-US base MSI + embedded de/fr/it/es transforms
    $cultures = [ordered]@{ "en-us" = 1033; "de-de" = 1031; "fr-fr" = 1036; "it-it" = 1040; "es-es" = 3082 }
    foreach ($c in $cultures.Keys) {
        $target = if ($c -eq "en-us") { $msi } else { Join-Path $wix "$c.msi" }
        & "$env:WIX\bin\light.exe" -nologo -sw1076 -ext WixUIExtension -ext WixUtilExtension "-cultures:$c;en-us" @objs -out $target 2>&1 | ForEach-Object { Log "    $_" }
        if ($LASTEXITCODE -ne 0) { throw "light failed for $c ($LASTEXITCODE)" }
    }
    foreach ($c in @($cultures.Keys | Where-Object { $_ -ne "en-us" })) {
        & "$env:WIX\bin\torch.exe" -nologo -p -t language $msi (Join-Path $wix "$c.msi") -out (Join-Path $wix "$c.mst") 2>&1 | ForEach-Object { Log "    $_" }
        if ($LASTEXITCODE -ne 0) { throw "torch failed for $c ($LASTEXITCODE)" }
    }
} finally { Pop-Location }
# embed the transforms as sub-storages named by language id and list all languages in the package template
# (what WiSubStg.vbs / WiLangId.vbs from the Windows SDK do; done here via the Windows Installer API)
$installer = New-Object -ComObject WindowsInstaller.Installer
$db = $installer.GetType().InvokeMember("OpenDatabase", "InvokeMethod", $null, $installer, @([string]$msi, [int]1))
$view = $db.GetType().InvokeMember("OpenView", "InvokeMethod", $null, $db, @([string]"SELECT ``Name``,``Data`` FROM _Storages"))
foreach ($c in @($cultures.Keys | Where-Object { $_ -ne "en-us" })) {
    $rec = $installer.GetType().InvokeMember("CreateRecord", "InvokeMethod", $null, $installer, @([int]2))
    $rec.GetType().InvokeMember("StringData", "SetProperty", $null, $rec, @([int]1, [string]$cultures[$c]))
    $rec.GetType().InvokeMember("SetStream", "InvokeMethod", $null, $rec, @([int]2, [string](Join-Path $wix "$c.mst")))
    $view.GetType().InvokeMember("Modify", "InvokeMethod", $null, $view, @([int]3, $rec))   # msiViewModifyAssign
}
$view.GetType().InvokeMember("Close", "InvokeMethod", $null, $view, $null) | Out-Null
$si = $db.GetType().InvokeMember("SummaryInformation", "GetProperty", $null, $db, @([int]20))
$platform = ($si.GetType().InvokeMember("Property", "GetProperty", $null, $si, @([int]7)) -split ";")[0]
$si.GetType().InvokeMember("Property", "SetProperty", $null, $si, @([int]7, [string]("$platform;" + (@($cultures.Values) -join ","))))
$si.GetType().InvokeMember("Persist", "InvokeMethod", $null, $si, $null) | Out-Null
$db.GetType().InvokeMember("Commit", "InvokeMethod", $null, $db, $null) | Out-Null
# release every COM object, otherwise the MSI stays locked and signing/verifying it fails
foreach ($o in @($rec, $view, $si, $db, $installer)) { if ($o) { [void][System.Runtime.InteropServices.Marshal]::FinalReleaseComObject($o) } }
$rec = $view = $si = $db = $installer = $null
[GC]::Collect(); [GC]::WaitForPendingFinalizers()
Log "   languages: $((@($cultures.Keys)) -join ", ") (transforms embedded)"
Remove-Item (Join-Path $out "*.wixpdb") -ErrorAction SilentlyContinue

# --- 3. sign the MSI ---------------------------------------------------------------------------------
Log ">> 3. Signing the MSI"
Invoke-Sign $msi $info.productName

# --- 4. verify -----------------------------------------------------------------------------------
Log ">> 4. Verifying signatures"
$bad = 0
foreach ($f in @($own.FullName) + $msi) {
    $sig = Get-AuthenticodeSignature $f
    $stamped = $null -ne $sig.TimeStamperCertificate
    # signed by the certificate checked in step 0 (a -SignCommand could pick another one)
    $ourCert = $sig.SignerCertificate -and $sig.SignerCertificate.Thumbprint -eq $CertThumbprint
    $ok = ($sig.Status -eq "Valid") -and $stamped -and $ourCert
    if (-not $ok) { $bad++ }
    Log ("   {0,-8} {1,-11} {2,-10} {3}  {4}" -f $sig.Status, $(if ($stamped) { "timestamped" } else { "NO-TIMESTAMP" }), $(if ($ourCert) { "cert OK" } else { "OTHER-CERT" }), (Split-Path $f -Leaf), $sig.SignerCertificate.Subject)
}
if ($bad -and -not $DryRun) { Stop-Kit "$bad file(s) without a valid, timestamped signature by certificate $CertThumbprint - do not ship this MSI" }

# --- 5. checksums ---------------------------------------------------------------------------------
Get-FileHash $msi -Algorithm SHA256 | ForEach-Object { "$($_.Hash.ToLower())  $(Split-Path $_.Path -Leaf)" } | Set-Content (Join-Path $out "SHA256SUMS.txt")
Log ">> Done: $msi$(if ($DryRun) { '  (DRY RUN - NOT SIGNED, do not ship)' })"
Log "   Send back the folder: $out"
