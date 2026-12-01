# HeyCloud desktop - Windows MSI installer (Stage D)
#
# Usage (from repo root, Craft environment is loaded automatically):
#   powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 90               # TEST build 35.0.3.90, staging URL
#   powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 2 -Release -UpdateUrl https://updates.heyvalue.com/cloud/
#   powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 91 -SkipBuild   # re-package the last Craft build
#   powershell -File scripts\package.ps1 -Version 35.0 -VersionBuild 92 -CertThumbprint <sha1>   # also Authenticode-sign
#
# -VersionBuild is mandatory: TEST builds 90+ (35.0.3.90, .91, ...), RELEASE builds 1-89 (.2, .3, ...); a number that
# already has a tag heycloud-<ver> / heycloud-<ver>-test is refused. An existing MSI or symbols folder of the same
# version is never overwritten (every WiX run creates a new ProductCode, so a rebuild never has the same SHA-256).
#
# Pipeline (no NEXTCLOUD_DEV, nothing is merged into C:\CraftRoot):
#   1. craft --configure/--make/--install nextcloud-client   (source = this worktree, -DBUILD_WIN_MSI=ON)
#   2. craft --package nextcloud-client with [Packager]PackageType=CreateArchivePackager
#      -> C:\CraftRoot\build\nextcloud-client\archive   (client + all runtime dependencies)
#   3. harvest dir = archive\bin\* + archive\i18n + sync-exclude.lst + <icon>.ico   (flat, exe at the root),
#      minus scripts\package-exclude.txt, plus qt.conf + Qt/QtKeychain translations + THIRD-PARTY-NOTICES.txt;
#      then every EXE/DLL must find all its imports in the app folder or in Windows (else the build fails)
#   4. make-msi.bat (WiX v3, %WIX%) from the installed msi\ folder -> <out>\<APPLICATION_SHORTNAME>-<ver>-x64.msi
#      (en-US + de/fr/it/es transforms when the Windows SDK scripts WiSubStg.vbs / WiLangId.vbs are found)
#   5. debug symbols (archive-dbg) -> <out>\symbols-<ver>[-TEST]\   (never in the MSI)
# Naming: TEST builds -> HeyCloud-<ver>-TEST-x64.msi, -Release builds -> HeyCloud-<ver>-x64.msi (never "-TEST").
# Release link flags come from scripts\release-flags.cmake (/OPT:REF /OPT:ICF, no /INCREMENTAL).
#
# Update URL (scripts\update-url.ps1): default = STAGING https://updates.heyvaluex.com/cloud/ -> a TEST build, never
# distributed. -Release requires -UpdateUrl = exactly https://updates.heyvalue.com/cloud/ (fails on "heyvaluex"),
# a clean committed tree, -VersionBuild 1-89 and a full build (no -SkipBuild). After harvesting, the URL actually
# compiled into heycloud*.exe/dll is read back and must equal -UpdateUrl; <out>\build-info.json records it.
#
# Requirements: Craft (C:\CraftRoot), WiX Toolset v3.14 (%WIX%), Inkscape on PATH (icons),
# blueprints master with the HeyCloud fixes (blacklist keeps heycloud*.exe, 'import os').
# The Craft blueprint has one build dir (C:\CraftRoot\build\nextcloud-client): package one version at a time.
param(
    [ValidateSet("35.0", "4.0", "3.17")]
    [string]$Version = "35.0",
    # 4th part of the MSI ProductVersion / MIRALL_VERSION_BUILD (35.0.3.<n>), mandatory: TEST 90+, RELEASE 1-89.
    [int]$VersionBuild = -1,
    # Update server baked into the client (default: staging). Production only together with -Release.
    [string]$UpdateUrl = "https://updates.heyvaluex.com/cloud/",
    [switch]$Release,
    [switch]$SkipBuild,
    # Optional Authenticode signing (cert in the user/machine store), e.g. the EV code-signing certificate.
    [string]$CertThumbprint = "",
    [string]$TimestampUrl = "http://timestamp.digicert.com",   # alternative: http://time.certum.pl
    [string]$CraftRoot = "C:\CraftRoot"
)
$ErrorActionPreference = "Stop"

. (Join-Path $PSScriptRoot "update-url.ps1")
if ($Release) {
    if (-not $PSBoundParameters.ContainsKey("UpdateUrl")) { throw "-Release requires -UpdateUrl $HeyCloudProductionUpdateUrl" }
    if ($SkipBuild) { throw "-Release requires a full build (no -SkipBuild): the last Craft build may have another update URL or commit" }
}
if (-not $PSBoundParameters.ContainsKey("VersionBuild")) { throw "-VersionBuild is required (TEST builds $HeyCloudFirstTestBuild+, RELEASE builds 1-$($HeyCloudFirstTestBuild - 1))" }
Assert-HeyCloudVersionBuild $VersionBuild $Release.IsPresent
Assert-HeyCloudUpdateUrl $UpdateUrl $Release.IsPresent
$buildKind = if ($Release) { "RELEASE" } else { "TEST" }
Write-Host ">> $buildKind build, update URL $UpdateUrl" -ForegroundColor $(if ($Release) { "Green" } else { "Yellow" })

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

# --- version number free? (before the long build) -------------------------------------------------
$plannedVersion = "$(Get-HeyCloudSourceVersion $src).$VersionBuild"
Assert-HeyCloudVersionUnused $src $plannedVersion
# a new WiX run always gets a new ProductCode -> it can never reproduce an existing MSI byte for byte
$existing = @(Get-ChildItem $out -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "*-$plannedVersion-x64.msi" -or $_.Name -like "*-$plannedVersion-TEST-x64.msi" -or $_.Name -eq "symbols-$plannedVersion" -or $_.Name -eq "symbols-$plannedVersion-TEST" })
if ($existing) { throw "Version $plannedVersion was already packaged ($($existing.Name -join ', ') in $out). Refusing to overwrite it - use the next build number." }
Write-Host ">> Version $plannedVersion" -ForegroundColor Cyan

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

$releaseFlags = Join-Path $src "scripts\release-flags.cmake"
if (-not (Test-Path $releaseFlags)) { throw "missing $releaseFlags" }
if ($releaseFlags -match "\s") { throw "Path with spaces not supported by Craft args: $releaseFlags" }
$cmakeArgs = "-C $releaseFlags -DBUILD_WIN_MSI=ON -DBUILD_TESTING=OFF -DAPPLICATION_UPDATE_URL=$UpdateUrl -DMIRALL_VERSION_BUILD=$VersionBuild"

# source state recorded in THIRD-PARTY-NOTICES.txt (release builds must come from a clean, committed tree)
$commit = (git -C $src rev-parse HEAD).Trim()
$dirty = @(git -C $src status --porcelain)
if ($dirty.Count) {
    if ($Release) { throw "-Release: working tree of $src is not clean ($($dirty.Count) changes)" }
    Write-Warning "Working tree of $src is not clean ($($dirty.Count) changes) - do not release this build"; $commit += "-dirty"
}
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
Remove-Item (Join-Path $out "build-info.json") -ErrorAction SilentlyContinue   # rewritten only when this run succeeds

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
$verFull = Get-OemValue "VerFull"; $verMajor = Get-OemValue "VerMajor"; $verMinor = Get-OemValue "VerMinor"; $verRev = Get-OemValue "VerRevision"; $verBuild = Get-OemValue "VerBuild"
$appVersion = "$verMajor.$verMinor.$verRev.$verBuild"
# -SkipBuild re-packages the last Craft build: its compiled build number must be the one asked for
if ($appVersion -ne $plannedVersion) { throw "The Craft build is version $appVersion, not $plannedVersion (-SkipBuild over a build with another -VersionBuild?)" }
$releaseTag = if ($Release) { "heycloud-$appVersion" } else { "heycloud-$appVersion-test" }

# --- update URL actually compiled into our binaries (catches -SkipBuild over a build with another URL) -----------
$exeBase = $appExe -replace '\.exe$', ''
$baked = @(Get-HeyCloudBakedUpdateUrls $harvest $exeBase)
$bakedAll = @($baked | ForEach-Object { $_.Urls } | Sort-Object -Unique)
$latin1 = [Text.Encoding]::GetEncoding(28591)
$withUrl = @($baked | Where-Object { $latin1.GetString([IO.File]::ReadAllBytes((Join-Path $harvest $_.File))).Contains($UpdateUrl) })
if (-not $withUrl.Count) { throw "Update URL '$UpdateUrl' is not compiled into $exeBase*.exe/dll (found: $($bakedAll -join ', '))" }
$other = @($bakedAll | Where-Object { $_ -cne $UpdateUrl })
if ($other) { throw "Other update URLs compiled in: $($other -join ', ') (expected only $UpdateUrl)" }
Write-Host ">> Baked update URL: $UpdateUrl (in $(@($withUrl.File) -join ', '))" -ForegroundColor Cyan

# --- remove unused files (scripts\package-exclude.txt) ---------------------------------------------
$excludeRx = Get-Content (Join-Path $src "scripts\package-exclude.txt") | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith("#") }
$removed = Get-ChildItem $harvest -Recurse -File | Where-Object { $rel = $_.FullName.Substring($harvest.Length + 1); $excludeRx | Where-Object { $rel -match $_ } | Select-Object -First 1 }
Write-Host (">> Excluding {0} files ({1:N1} MB) per package-exclude.txt" -f @($removed).Count, (($removed | Measure-Object Length -Sum).Sum / 1MB)) -ForegroundColor Cyan
$removed | Remove-Item -Force
Get-ChildItem $harvest -Recurse -Directory | Sort-Object { $_.FullName.Length } -Descending | Where-Object { -not (Get-ChildItem $_.FullName -Force) } | Remove-Item -Force

# --- qt.conf + Qt translations (QLibraryInfo::TranslationsPath = <app>\translations) ---------------------
Copy-Item (Join-Path $src "admin\win\nsi\qt.conf") $harvest
$trDir = New-Item -ItemType Directory -Force (Join-Path $harvest "translations")
$qtTr = Join-Path $CraftRoot "translations"
$kcTr = Join-Path $archive "share\qt6keychain\translations"
$langs = Get-ChildItem (Join-Path $harvest "i18n") -Filter "client_*.qm" | ForEach-Object { $_.BaseName.Substring(7) }
$codes = @($langs; $langs | ForEach-Object { ($_ -split "_")[0] }) | Sort-Object -Unique
foreach ($c in $codes) {
    # qt_<l>.qm is a meta catalog that needs qtbase_<l> and qtmultimedia_<l> (QM dependency section)
    foreach ($p in "qt_", "qtbase_", "qtmultimedia_") { $s = Join-Path $qtTr "$p$c.qm"; if (Test-Path $s) { Copy-Item $s $trDir } }
    $s = Join-Path $kcTr "qtkeychain_$c.qm"; if (Test-Path $s) { Copy-Item $s $trDir }
}
Write-Host (">> Qt translations: {0} files for {1} languages" -f @(Get-ChildItem $trDir).Count, @(Get-ChildItem $trDir -Filter "qt_*.qm").Count) -ForegroundColor Cyan

# --- no debug symbols in the MSI ------------------------------------------------------------------
$pdbs = @(Get-ChildItem $harvest -Recurse -Filter *.pdb)
if ($pdbs.Count) { throw "PDB files in harvest dir: $($pdbs.Name -join ", ")" }

# --- dependency gate: every EXE/DLL must find its imports in its folder, the app folder or Windows --------
$dumpbin = (Get-Command dumpbin.exe -ErrorAction SilentlyContinue).Source
if (-not $dumpbin) { throw "dumpbin.exe not found (MSVC environment)" }
$appDlls = @{}; Get-ChildItem $harvest -File -Filter *.dll | ForEach-Object { $appDlls[$_.Name.ToLower()] = 1 }
$missing = @()
foreach ($pe in Get-ChildItem $harvest -Recurse -File -Include *.exe, *.dll) {
    $deps = & $dumpbin /dependents $pe.FullName 2>$null | Where-Object { $_ -match "^\s{4}(\S+\.dll)\s*$" } | ForEach-Object { $Matches[1] }
    foreach ($d in $deps) {
        $l = $d.ToLower()
        if ($appDlls.ContainsKey($l) -or (Test-Path (Join-Path $pe.DirectoryName $d)) -or (Test-Path (Join-Path "$env:SystemRoot\System32" $d)) -or $l -match "^(api|ext)-ms-") { continue }
        $missing += "$($pe.FullName.Substring($harvest.Length + 1)) -> $d"
    }
}
if ($missing) { throw "Missing DLL imports after filtering:`n  " + ($missing -join "`n  ") }
Write-Host ">> Dependency gate passed (all imports resolved)" -ForegroundColor Cyan

# --- THIRD-PARTY-NOTICES.txt ---------------------------------------------------------------------
Invoke-Step "THIRD-PARTY-NOTICES.txt" { powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $src "scripts\third-party\make-notices.ps1") -Harvest $harvest -AppVersion $appVersion -Tag $releaseTag -Commit $commit }

# --- optional signing of our binaries -----------------------------------------------------------
$signtool = $null
if ($CertThumbprint) {
    $signtool = (Get-Command signtool.exe -ErrorAction SilentlyContinue).Source
    if (-not $signtool) { throw "signtool.exe not found (Windows SDK)" }
    $ours = Get-ChildItem $harvest -File | Where-Object { $_.Name -match "^($([regex]::Escape($appExe.Replace('.exe',''))).*\.(exe|dll)|NCContextMenu\.dll|NCOverlays\.dll|CfApiShellExtensions\.dll)$" }
    Invoke-Step "Signing $($ours.Count) binaries" { & $signtool sign /sha1 $CertThumbprint /fd sha256 /tr $TimestampUrl /td sha256 @($ours.FullName) }
}

# --- MSI -----------------------------------------------------------------------------------------
# installer UI languages (make-msi.bat builds en-US only unless both Windows SDK scripts are set)
$sdkScripts = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\wisubstg.vbs" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
if ($sdkScripts) {
    $env:WISUBSTG = $sdkScripts.FullName
    $env:WILANGID = Join-Path $sdkScripts.DirectoryName "wilangid.vbs"
    Write-Host ">> Installer languages: en-US + de/fr/it/es ($($sdkScripts.DirectoryName))" -ForegroundColor Cyan
} else { Write-Warning "WiSubStg.vbs/WiLangId.vbs not found (Windows SDK) - English-only installer" }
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
# naming rule (update-url.ps1): TEST builds HeyCloud-<ver>-TEST-x64.msi, RELEASE builds never contain -TEST.
# Renamed in msi-work too, so make-sign-kit.ps1 and the kit use the same name.
$msiName = Get-HeyCloudArtifactName $msi.Name $Release.IsPresent
if ($msiName -ne $msi.Name) { $msi = Rename-Item $msi.FullName $msiName -PassThru }
$msiPath = Join-Path $out $msi.Name
# hard guard (the early check covers the normal case): never replace an MSI with different content
if (-not (Assert-HeyCloudNoOverwrite $msiPath $msi.FullName)) { Copy-Item $msi.FullName $out }

if ($CertThumbprint) {
    Invoke-Step "Signing MSI" { & $signtool sign /sha1 $CertThumbprint /fd sha256 /tr $TimestampUrl /td sha256 /d $appName $msiPath }
}

# --- debug symbols, per release, outside the MSI ---------------------------------------------------
$symbols = Join-Path $out ("symbols-$appVersion" + $(if ($Release) { "" } else { "-TEST" }))
if (Test-Path $symbols) { throw "Refusing to overwrite $symbols" }
robocopy (Join-Path $craftBuild "archive-dbg") $symbols /E /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy symbols failed ($LASTEXITCODE)" }
$global:LASTEXITCODE = 0
"$appVersion  commit $commit  built $(Get-Date -Format s)  $buildKind  update URL $UpdateUrl" | Set-Content (Join-Path $symbols "BUILD-INFO.txt")

# --- build record read by sign-kit\make-sign-kit.ps1 ------------------------------------------------
[ordered]@{
    version   = $appVersion
    msiName   = $msi.Name
    commit    = $commit
    tag       = $releaseTag
    release   = $Release.IsPresent
    updateUrl = $UpdateUrl
    created   = (Get-Date -Format s)
} | ConvertTo-Json | Set-Content (Join-Path $out "build-info.json") -Encoding UTF8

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
"{0,-16} {1}" -f "Template", ($db.GetType().InvokeMember("SummaryInformation", "GetProperty", $null, $db, @([int]0)) | ForEach-Object { $_.GetType().InvokeMember("Property", "GetProperty", $null, $_, @([int]7)) })
"{0,-16} {1}" -f "Description", ($db.GetType().InvokeMember("SummaryInformation", "GetProperty", $null, $db, @([int]0)) | ForEach-Object { $_.GetType().InvokeMember("Property", "GetProperty", $null, $_, @([int]3)) })
"{0,-16} {1} files, {2:N1} MB" -f "Installed size", @(Get-ChildItem $harvest -Recurse -File).Count, ((Get-ChildItem $harvest -Recurse -File | Measure-Object Length -Sum).Sum / 1MB)
"{0,-16} qt.conf={1}  translations={2} files  notices={3}  pdb={4}" -f "Contents", (Test-Path (Join-Path $harvest "qt.conf")), @(Get-ChildItem (Join-Path $harvest "translations")).Count, (Test-Path (Join-Path $harvest "THIRD-PARTY-NOTICES.txt")), @(Get-ChildItem $harvest -Recurse -Filter *.pdb).Count
"{0,-16} {1}" -f "Commit", $commit
"{0,-16} {1}  update URL {2}  (tag {3})" -f "Build kind", $buildKind, $UpdateUrl, $releaseTag
"{0,-16} {1}  ({2} files)" -f "Symbols", $symbols, @(Get-ChildItem $symbols -Recurse -File).Count
