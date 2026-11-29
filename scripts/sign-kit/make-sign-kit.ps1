# HeyCloud - build the sign kit for a remote signer (run on the BUILD PC after scripts\package.ps1).
#
#   powershell -File scripts\sign-kit\make-sign-kit.ps1 -Version 35.0            # TEST kit (signing rehearsal)
#   powershell -File scripts\sign-kit\make-sign-kit.ps1 -Version 35.0 -Release   # release kit
#
# Always prints the update URL compiled into the packaged binaries. -Release refuses unless the last
# package.ps1 run was a -Release build (build-info.json) AND the binaries contain only the production URL
# https://updates.heyvalue.com/cloud/ (scripts\update-url.ps1).
# Naming: test kit HeyCloud-<ver>-TEST-x64-sign-kit.zip -> signed HeyCloud-<ver>-TEST-x64.msi;
#         release kit HeyCloud-<ver>-x64-sign-kit.zip -> HeyCloud-<ver>-x64.msi (never "-TEST").
# Build number: test kits need a TEST build number (90+), release kits 1-89 (scripts\update-url.ps1).
# An existing kit zip is never replaced by one with a different SHA-256 (the new kit is built aside and compared;
# kit-info.json carries a creation time, so in practice an existing kit is never regenerated).
#
# Output: C:\heyvalue\build\<version>-package\sign-kit\HeyCloud-<ver>[-TEST]-x64-sign-kit.zip containing
#   harvest\           the application files exactly as packaged (input for WiX)
#   wix\               WiX sources from the last package.ps1 run (collect.wxs references files via HarvestAppDir)
#   sign-and-build.ps1 run by the signer: sign binaries -> link MSI -> sign MSI -> verify -> out\
#   README.md          instructions for the signer
#   kit-info.json      version, git revision, MSI name, which binaries are ours
param(
    [ValidateSet("35.0", "4.0", "3.17")]
    [string]$Version = "35.0",
    [switch]$Release
)
$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "..\update-url.ps1")
$pkg = "C:\heyvalue\build\$Version-package"
$harvest = Join-Path $pkg "harvest"; $work = Join-Path $pkg "msi-work"
foreach ($p in $harvest, (Join-Path $work "collect.wxs")) { if (-not (Test-Path $p)) { throw "$p missing - run scripts\package.ps1 -Version $Version first" } }

$msiBuilt = Get-ChildItem $work -Filter "*.msi" | Select-Object -First 1
if (-not $msiBuilt) { throw "No MSI in $work - run scripts\package.ps1 first" }
$oem = Get-Content (Join-Path $work "OEM.wxi") -Raw
$appName = [regex]::Match($oem, 'define AppName = "([^"]*)"').Groups[1].Value
$exeBase = [regex]::Match($oem, 'define AppShortName = "([^"]*)"').Groups[1].Value
$gitRev = [regex]::Match($oem, 'Git revision ([0-9a-f]+)').Groups[1].Value


# --- which update server is compiled in? (read from the binaries, not trusted from build-info) ----------------
$bakedUrl = Get-HeyCloudBakedUpdateUrl $harvest $exeBase
$infoFile = Join-Path $pkg "build-info.json"
$buildInfo = if (Test-Path $infoFile) { Get-Content $infoFile -Raw | ConvertFrom-Json } else { $null }
$isStaging = $bakedUrl -match "heyvaluex"
Write-Host ">> Update URL compiled into the binaries: $bakedUrl $(if ($isStaging) { '(STAGING)' })" -ForegroundColor $(if ($isStaging) { "Yellow" } else { "Cyan" })
if ($Release) {
    if ($isStaging -or $bakedUrl -cne $HeyCloudProductionUpdateUrl) { throw "Refusing a RELEASE kit: the build has update URL '$bakedUrl' (release needs $HeyCloudProductionUpdateUrl). Rebuild with package.ps1 -Release." }
    if (-not $buildInfo -or -not $buildInfo.release -or $buildInfo.msiName -ne $msiBuilt.Name) { throw "Refusing a RELEASE kit: the last package.ps1 run for $($msiBuilt.Name) was not a -Release build ($infoFile)." }
    if ($buildInfo.updateUrl -cne $bakedUrl) { throw "build-info.json says '$($buildInfo.updateUrl)', binaries contain '$bakedUrl'" }
} else {
    Write-Host ">> TEST kit (signing rehearsal) - the signed MSI must not be distributed" -ForegroundColor Yellow
}
$kind = if ($Release) { "release" } else { "test" }

# naming rule (update-url.ps1): the MSI the signer produces and the kit are named HeyCloud-<ver>-TEST-x64... for test
# kits and never contain -TEST for release kits. A release build's MSI must already be named correctly by
# package.ps1 -Release; a test kit from an older build without -TEST in the MSI name gets the -TEST name here.
if ($Release) { Assert-HeyCloudArtifactName $msiBuilt.Name $true; $msiName = $msiBuilt.Name }
else { $msiName = Get-HeyCloudArtifactName $msiBuilt.Name $false }
$kitName = [IO.Path]::GetFileNameWithoutExtension($msiName) + "-sign-kit"
Assert-HeyCloudArtifactName "$kitName.zip" $Release.IsPresent
Write-Host ">> Signed MSI will be named $msiName" -ForegroundColor Cyan
$verBuild = [regex]::Match($oem, 'define VerBuild = "(\d+)"').Groups[1].Value
if (-not $verBuild) { throw "VerBuild not found in $work\OEM.wxi" }
Assert-HeyCloudVersionBuild ([int]$verBuild) $Release.IsPresent

# build the kit aside; it replaces nothing unless an existing zip has the same SHA-256
$zip = Join-Path $pkg "sign-kit\$kitName.zip"
$finalStage = Join-Path $pkg "sign-kit\$kitName"
$stage = Join-Path $pkg "sign-kit\.new-$kitName"
$newZip = Join-Path $pkg "sign-kit\.new-$kitName.zip"
foreach ($t in $stage, $newZip) { if (Test-Path $t) { Remove-Item $t -Recurse -Force } }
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
    msiName          = $msiName
    gitRevision      = $gitRev
    kind             = $kind
    updateUrl        = $bakedUrl
    created          = (Get-Date -Format s)
    ownBinariesRegex = $ownRegex
    ownBinaries      = @(Get-ChildItem $harvest -File | Where-Object { $_.Name -match $ownRegex } | ForEach-Object Name) + "wix\NCMsiHelper64.dll"
} | ConvertTo-Json | Set-Content (Join-Path $stage "kit-info.json") -Encoding UTF8

Write-Host ">> Zipping $zip" -ForegroundColor Cyan
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $newZip -CompressionLevel Optimal
try { $same = Assert-HeyCloudNoOverwrite $zip $newZip }
catch { Remove-Item $stage -Recurse -Force; Remove-Item $newZip -Force; throw }
if ($same) {
    Write-Host ">> Existing kit has the same SHA-256 - kept as is" -ForegroundColor Cyan
    Remove-Item $stage -Recurse -Force; Remove-Item $newZip -Force
} else {
    if (Test-Path $finalStage) { Remove-Item $finalStage -Recurse -Force }   # unzipped leftover without a zip
    Move-Item $stage $finalStage; Move-Item $newZip $zip
}
$stage = $finalStage
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
"$hash  $(Split-Path $zip -Leaf)" | Set-Content "$zip.sha256" -Encoding ASCII   # kept OUTSIDE the zip on purpose
Write-Host ">> Done: $zip ($([math]::Round((Get-Item $zip).Length / 1MB, 1)) MB), git $gitRev, $($kind.ToUpper()) kit, update URL $bakedUrl" -ForegroundColor Green
Write-Host ""
Write-Host "   SHA-256 of the kit zip (send it to the signer SEPARATELY - phone/Signal, not with the zip):" -ForegroundColor Yellow
Write-Host "   $hash" -ForegroundColor Yellow
Write-Host "   (also saved in $zip.sha256)"
Write-Host ""
"Binaries the signer will sign:"; (Get-Content (Join-Path $stage "kit-info.json") -Raw | ConvertFrom-Json).ownBinaries | ForEach-Object { "  $_" }
