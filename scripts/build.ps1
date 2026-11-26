# HeyCloud desktop - dev build script
# Usage (from repo root):
#   powershell -File scripts\build.ps1 -Version 35.0 [-Clean] [-Run] [-BuildType RelWithDebInfo] [-UpdateUrl https://updates.heyvalue.com/]
param(
    [ValidateSet("35.0", "4.0", "3.17")]
    [string]$Version = "35.0",
    [switch]$Clean,
    [switch]$Run,
    [ValidateSet("Debug", "RelWithDebInfo", "Release")]
    [string]$BuildType = "RelWithDebInfo",
    [string]$CraftRoot = "C:\CraftRoot",
    # Update server baked into the client. Switch later to https://updates.heyvalue.com/
    [string]$UpdateUrl = "https://updates.heyvaluex.com/"
)
$ErrorActionPreference = "Stop"

$sources = @{
    "35.0" = "C:\heyvalue\heyvalue-desktop"
    "4.0"  = "C:\heyvalue\desktop-4.0"
    "3.17" = "C:\heyvalue\desktop-3.17"
}
$src     = $sources[$Version]
$build   = "C:\heyvalue\build\$Version"
$install = "C:\heyvalue\build\$Version-install"

if (-not (Test-Path "$src\CMakeLists.txt")) { throw "Source not found: $src" }

# Load the Craft environment (MSVC, Qt, Ninja) if it is not loaded yet
if (-not (Get-Command cl.exe -ErrorAction SilentlyContinue)) {
    Write-Host ">> Loading Craft environment from $CraftRoot" -ForegroundColor Cyan
    Push-Location
    . "$CraftRoot\craft\craftenv.ps1" | Out-Null
    Pop-Location
}

# Inkscape is needed to render icons from SVG
$inkscapeBin = "C:\Program Files\Inkscape\bin"
if ((Test-Path $inkscapeBin) -and ($env:PATH -notlike "*$inkscapeBin*")) {
    $env:PATH = "$inkscapeBin;$env:PATH"
}
if (-not (Get-Command inkscape -ErrorAction SilentlyContinue)) {
    Write-Warning "Inkscape not found on PATH - icon generation may fail (winget install Inkscape.Inkscape)"
}

if ($Clean -and (Test-Path $build)) {
    Write-Host ">> Cleaning $build" -ForegroundColor Cyan
    Remove-Item $build -Recurse -Force
}

Write-Host ">> Configuring $Version ($BuildType)" -ForegroundColor Cyan
cmake -S $src -B $build -G Ninja `
    "-DCMAKE_BUILD_TYPE=$BuildType" `
    "-DCMAKE_PREFIX_PATH=$CraftRoot" `
    "-DCMAKE_INSTALL_PREFIX=$install" `
    "-DNEXTCLOUD_DEV=ON" `
    "-DBUILD_TESTING=OFF" `
    "-DAPPLICATION_UPDATE_URL=$UpdateUrl"   # verify the variable name per version (Stage B)
if ($LASTEXITCODE -ne 0) { throw "CMake configure failed ($LASTEXITCODE)" }

Write-Host ">> Building" -ForegroundColor Cyan
cmake --build $build --parallel
if ($LASTEXITCODE -ne 0) { throw "Build failed ($LASTEXITCODE)" }

Write-Host ">> Installing to $install" -ForegroundColor Cyan
cmake --install $build
if ($LASTEXITCODE -ne 0) { throw "Install failed ($LASTEXITCODE)" }

Write-Host ">> Done: $install\bin" -ForegroundColor Green
Get-ChildItem "$install\bin" -Filter *.exe | Select-Object Name, Length, LastWriteTime | Format-Table

if ($Run) {
    $env:PATH = "$install\bin;$CraftRoot\bin;$env:PATH"
    $exe = Get-ChildItem "$install\bin" -Filter *.exe |
        Where-Object { $_.Name -notmatch "cmd|crash|updater|test" } |
        Sort-Object Length -Descending | Select-Object -First 1
    if (-not $exe) { throw "No client executable found in $install\bin" }
    Write-Host ">> Launching $($exe.Name)" -ForegroundColor Cyan
    Start-Process $exe.FullName
}
