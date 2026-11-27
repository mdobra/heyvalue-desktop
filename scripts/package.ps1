# HeyCloud desktop - Windows MSI installer (Stage D)
#
# Usage (from repo root, Craft environment is loaded automatically):
#   powershell -File scripts\package.ps1 -Version 35.0
#   powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 1 -UpdateUrl https://updates.heyvalue.com/
#   powershell -File scripts\package.ps1 -Version 35.0 -SkipBuild                 # re-package the last Craft build
#   powershell -File scripts\package.ps1 -Version 35.0 -CertThumbprint <sha1>     # also Authenticode-sign
#
# Pipeline (no NEXTCLOUD_DEV, nothing is merged into C:\CraftRoot):
#   1. craft --configure/--make/--install nextcloud-client   (source = this worktree, -DBUILD_WIN_MSI=ON)
#   2. craft --package nextcloud-client with [Packager]PackageType=CreateArchivePackager
#      -> C:\CraftRoot\build\nextcloud-client\archive   (client + all runtime dependencies)
#   3. harvest dir = archive\bin\* + archive\i18n + sync-exclude.lst + <icon>.ico   (flat, exe at the root)
#   4. make-msi.bat (WiX v3, %WIX%) from the installed msi\ folder -> <out>\<APPLICATION_SHORTNAME>-<ver>-x64.msi
#
# Requirements: Craft (C:\CraftRoot), WiX Toolset v3.14 (%WIX%), Inkscape on PATH (icons),
# blueprints master with the HeyCloud fixes (blacklist keeps heycloud*.exe, 'import os').
# The Craft blueprint has one build dir (C:\CraftRoot\build\nextcloud-client): package one version at a time.
param(
    [ValidateSet("35.0", "4.0", "3.17")]
    [string]$Version = "35.0",
    # 4th part of the MSI ProductVersion / MIRALL_VERSION_BUILD (35.0.3.<n>). Raise it for every released build.
    [int]$VersionBuild = 0,
    # Update server baked into the client. Switch later to https://updates.heyvalue.com/
    [string]$UpdateUrl = "https://updates.heyvaluex.com/",
    [switch]$SkipBuild,
    # Optional Authenticode signing (cert in the user/machine store), e.g. the EV code-signing certificate.
    [string]$CertThumbprint = "",
    [string]$TimestampUrl = "http://timestamp.digicert.com",
    [string]$CraftRoot = "C:\CraftRoot"
)
$ErrorActionPreference = "Stop"

$sources = @{
    "35.0" = "C:\heyvalue\heyvalue-desktop"
    "4.0"  = "C:\heyvalue\desktop-4.0"
    "3.17" = "C:\heyvalue\desktop-3.17"
}
$src = $sources[$Version]
$out = "C:\heyvalue\build\$Version-package"
$craftBuild = Join-Path $CraftRoot "build\nextcloud-client"
$archive = Join-Path $craftBuild "archive"

if (-not (Test-Path "$src\CMakeLists.txt")) { throw "Source not found: $src" }
if (-not $env:WIX -or -not (Test-Path (Join-Path $env:WIX "bin\candle.exe"))) { throw "WiX Toolset v3 not found (WIX='$env:WIX')" }

function Invoke-Step([string]$name, [scriptblock]$block) {
    Write-Host ">> $name" -ForegroundColor Cyan
    & $block
    if ($LASTEXITCODE -ne 0) { throw "$name failed ($LASTEXITCODE)" }
}

# Craft environment (also provides MSVC tools such as uuidgen for make-msi.bat). `craft` must be the
# PowerShell function defined by craftenv.ps1 (an inherited PATH can expose other "craft" commands).
if (-not (Get-Command craft -CommandType Function -ErrorAction SilentlyContinue)) {
    $env:CRAFT_NOTITLE = "1"
    $ErrorActionPreference = "Continue"   # craftenv.ps1 emits harmless non-terminating errors
    Push-Location
    . "$CraftRoot\craft\craftenv.ps1" | Out-Null
    Pop-Location
    $ErrorActionPreference = "Stop"
    if (-not (Get-Command craft -CommandType Function -ErrorAction SilentlyContinue)) { throw "Craft environment not loaded" }
}
$inkscapeBin = "C:\Program Files\Inkscape\bin"
if ((Test-Path $inkscapeBin) -and ($env:PATH -notlike "*$inkscapeBin*")) { $env:PATH = "$inkscapeBin;$env:PATH" }

$cmakeArgs = "-DBUILD_WIN_MSI=ON -DBUILD_TESTING=OFF -DAPPLICATION_UPDATE_URL=$UpdateUrl -DMIRALL_VERSION_BUILD=$VersionBuild"
$craftOpts = @(
    "--options", "nextcloud-client.srcDir=$src",
    "--options", "nextcloud-client.devMode=False",
    "--options", "nextcloud-client.versionSuffix=",
    "--options", "nextcloud-client.args=$cmakeArgs",
    "--options", "[Packager]PackageType=CreateArchivePackager"
)

if (-not $SkipBuild) {
    Invoke-Step "Craft configure ($cmakeArgs)" { craft @craftOpts --configure nextcloud-client }
    Invoke-Step "Craft make" { craft @craftOpts --make nextcloud-client }
    Invoke-Step "Craft install (image dir only)" { craft @craftOpts --install nextcloud-client }
}
Invoke-Step "Craft collect (CreateArchivePackager)" { craft @craftOpts --package nextcloud-client }

# --- harvest dir -------------------------------------------------------------------------------
$oem = Get-Content (Join-Path $archive "msi\OEM.wxi") -Raw
function Get-OemValue([string]$name) { [regex]::Match($oem, "define $name = `"([^`"]*)`"").Groups[1].Value }
$appName = Get-OemValue "AppName"; $appExe = Get-OemValue "AppExe"; $appIcon = Get-OemValue "AppIcon"

$harvest = Join-Path $out "harvest"
$work = Join-Path $out "msi-work"
foreach ($d in $harvest, $work) { if (Test-Path $d) { Remove-Item $d -Recurse -Force }; New-Item -ItemType Directory $d | Out-Null }

Write-Host ">> Assembling harvest dir $harvest" -ForegroundColor Cyan
robocopy (Join-Path $archive "bin") $harvest /E /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy bin failed ($LASTEXITCODE)" }
robocopy (Join-Path $archive "i18n") (Join-Path $harvest "i18n") /E /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy i18n failed ($LASTEXITCODE)" }
$global:LASTEXITCODE = 0
# Windows client reads sync-exclude.lst next to the exe (ConfigFile::excludeFileFromSystem)
Copy-Item (Get-ChildItem (Join-Path $archive "config") -Recurse -Filter sync-exclude.lst | Select-Object -First 1).FullName $harvest
# app icon generated by the build (ecm_add_app_icon), used for ARP and shortcuts
$ico = Get-ChildItem (Join-Path $craftBuild "work") -Recurse -Filter $appIcon | Where-Object { $_.DirectoryName -match '\\src\\gui$' } | Select-Object -First 1
if (-not $ico) { throw "$appIcon not found in the Craft build dir" }
Copy-Item $ico.FullName $harvest
if (-not (Test-Path (Join-Path $harvest $appExe))) { throw "$appExe missing in harvest dir" }

# --- optional signing of our binaries -----------------------------------------------------------
$signtool = $null
if ($CertThumbprint) {
    $signtool = (Get-Command signtool.exe -ErrorAction SilentlyContinue).Source
    if (-not $signtool) { throw "signtool.exe not found (Windows SDK)" }
    $ours = Get-ChildItem $harvest -File | Where-Object { $_.Name -match "^($([regex]::Escape($appExe.Replace('.exe',''))).*\.(exe|dll)|NCContextMenu\.dll|NCOverlays\.dll|CfApiShellExtensions\.dll)$" }
    Invoke-Step "Signing $($ours.Count) binaries" { & $signtool sign /sha1 $CertThumbprint /fd sha256 /tr $TimestampUrl /td sha256 @($ours.FullName) }
}

# --- MSI -----------------------------------------------------------------------------------------
robocopy (Join-Path $archive "msi") $work /E /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy msi failed ($LASTEXITCODE)" }
$global:LASTEXITCODE = 0
# make-msi.bat works in its own folder (relative .wxs/.wixobj paths). Start it by full path with an explicit
# working directory: craftenv sets NoDefaultCurrentDirectoryInExePath (cmd won't run "make-msi.bat" from the
# current dir), cmd doesn't follow Push-Location, and Windows PowerShell mangles nested quotes in "cmd /c".
Write-Host ">> WiX: make-msi.bat" -ForegroundColor Cyan
$p = Start-Process -FilePath "cmd.exe" -ArgumentList "/c", "`"`"$work\make-msi.bat`" `"$harvest`"`"" -WorkingDirectory $work -NoNewWindow -Wait -PassThru
if ($p.ExitCode -ne 0) { throw "WiX: make-msi.bat failed ($($p.ExitCode))" }
$msi = Get-ChildItem $work -Filter "*.msi" | Select-Object -First 1
if (-not $msi) { throw "No MSI produced in $work" }
Copy-Item $msi.FullName $out -Force
$msiPath = Join-Path $out $msi.Name

if ($CertThumbprint) {
    Invoke-Step "Signing MSI" { & $signtool sign /sha1 $CertThumbprint /fd sha256 /tr $TimestampUrl /td sha256 /d $appName $msiPath }
}

# --- report --------------------------------------------------------------------------------------
$installer = New-Object -ComObject WindowsInstaller.Installer
$db = $installer.GetType().InvokeMember("OpenDatabase", "InvokeMethod", $null, $installer, @([string]$msiPath, [int]0))
function Get-MsiProperty([string]$name) {
    $view = $db.GetType().InvokeMember("OpenView", "InvokeMethod", $null, $db, @("SELECT ``Value`` FROM ``Property`` WHERE ``Property``='$name'"))
    $view.GetType().InvokeMember("Execute", "InvokeMethod", $null, $view, $null) | Out-Null
    $rec = $view.GetType().InvokeMember("Fetch", "InvokeMethod", $null, $view, $null)
    if ($rec) { $rec.GetType().InvokeMember("StringData", "GetProperty", $null, $rec, @([int]1)) }
}
Write-Host ">> Done: $msiPath" -ForegroundColor Green
"{0,-16} {1}" -f "ProductName", (Get-MsiProperty "ProductName")
"{0,-16} {1}" -f "Manufacturer", (Get-MsiProperty "Manufacturer")
"{0,-16} {1}" -f "ProductVersion", (Get-MsiProperty "ProductVersion")
"{0,-16} {1}" -f "UpgradeCode", (Get-MsiProperty "UpgradeCode")
"{0,-16} {1}" -f "ProductCode", (Get-MsiProperty "ProductCode")
"{0,-16} {1} MB" -f "Size", [math]::Round((Get-Item $msiPath).Length / 1MB, 1)
"{0,-16} {1}" -f "Signature", (Get-AuthenticodeSignature $msiPath).Status
