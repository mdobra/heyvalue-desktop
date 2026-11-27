# HeyCloud - build the sign kit for a remote signer (run on the BUILD PC after scripts\package.ps1).
#
#   powershell -File scripts\sign-kit\make-sign-kit.ps1 -Version 35.0
#
# Output: C:\heyvalue\build\<version>-package\sign-kit\HeyCloud-<ver>-sign-kit.zip containing
#   harvest\           the application files exactly as packaged (input for WiX)
#   wix\               WiX sources from the last package.ps1 run (collect.wxs references files via HarvestAppDir)
#   sign-and-build.ps1 run by the signer: sign binaries -> link MSI -> sign MSI -> verify -> out\
#   README.md          instructions for the signer
#   kit-info.json      version, git revision, MSI name, which binaries are ours
param(
    [ValidateSet("35.0", "4.0", "3.17")]
    [string]$Version = "35.0"
)
$ErrorActionPreference = "Stop"
$pkg = "C:\heyvalue\build\$Version-package"
$harvest = Join-Path $pkg "harvest"; $work = Join-Path $pkg "msi-work"
foreach ($p in $harvest, (Join-Path $work "collect.wxs")) { if (-not (Test-Path $p)) { throw "$p missing - run scripts\package.ps1 -Version $Version first" } }

$msiBuilt = Get-ChildItem $work -Filter "*.msi" | Select-Object -First 1
if (-not $msiBuilt) { throw "No MSI in $work - run scripts\package.ps1 first" }
$oem = Get-Content (Join-Path $work "OEM.wxi") -Raw
$appName = [regex]::Match($oem, 'define AppName = "([^"]*)"').Groups[1].Value
$exeBase = [regex]::Match($oem, 'define AppShortName = "([^"]*)"').Groups[1].Value
$gitRev = [regex]::Match($oem, 'Git revision ([0-9a-f]+)').Groups[1].Value

$kitName = [IO.Path]::GetFileNameWithoutExtension($msiBuilt.Name) + "-sign-kit"
$stage = Join-Path $pkg "sign-kit\$kitName"
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force (Join-Path $stage "wix") | Out-Null

Write-Host ">> Staging $stage" -ForegroundColor Cyan
robocopy $harvest (Join-Path $stage "harvest") /E /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy harvest failed ($LASTEXITCODE)" }
$wixFiles = "collect.wxs", "Nextcloud.wxs", "OEM.wxi", "Platform.wxi", "WinShellExt.wxs", "NCMsiHelper.wxs", "NCMsiHelper64.dll",
            "RegistryCleanup.vbs", "RegistryCleanupCustomAction.wxs", "EnsureACL.js", "LegacyMigration.js", "banner.bmp", "dialog.bmp"
foreach ($f in $wixFiles) { Copy-Item (Join-Path $work $f) (Join-Path $stage "wix") }
Copy-Item (Join-Path $PSScriptRoot "sign-and-build.ps1"), (Join-Path $PSScriptRoot "README.md") $stage

# our own binaries (signed by the kit): <exe>*.exe/dll + shell extensions
$ownRegex = "^(" + [regex]::Escape($exeBase) + ".*\.(exe|dll)|NCContextMenu\.dll|NCOverlays\.dll|CfApiShellExtensions\.dll)$"
[ordered]@{
    productName      = $appName
    msiName          = $msiBuilt.Name
    gitRevision      = $gitRev
    created          = (Get-Date -Format s)
    ownBinariesRegex = $ownRegex
    ownBinaries      = @(Get-ChildItem $harvest -File | Where-Object { $_.Name -match $ownRegex } | ForEach-Object Name) + "wix\NCMsiHelper64.dll"
} | ConvertTo-Json | Set-Content (Join-Path $stage "kit-info.json") -Encoding UTF8

$zip = Join-Path $pkg "sign-kit\$kitName.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Write-Host ">> Zipping $zip" -ForegroundColor Cyan
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip -CompressionLevel Optimal
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
"$hash  $(Split-Path $zip -Leaf)" | Set-Content "$zip.sha256" -Encoding ASCII   # kept OUTSIDE the zip on purpose
Write-Host ">> Done: $zip ($([math]::Round((Get-Item $zip).Length / 1MB, 1)) MB), git $gitRev" -ForegroundColor Green
Write-Host ""
Write-Host "   SHA-256 of the kit zip (send it to the signer SEPARATELY - phone/Signal, not with the zip):" -ForegroundColor Yellow
Write-Host "   $hash" -ForegroundColor Yellow
Write-Host "   (also saved in $zip.sha256)"
Write-Host ""
"Binaries the signer will sign:"; (Get-Content (Join-Path $stage "kit-info.json") -Raw | ConvertFrom-Json).ownBinaries | ForEach-Object { "  $_" }
