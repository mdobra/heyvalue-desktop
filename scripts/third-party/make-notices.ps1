# Writes THIRD-PARTY-NOTICES.txt for a HeyCloud harvest dir (decision 5, docs/size-comparison-35.0.3.md).
# Called by scripts\package.ps1; can also be run by hand:
#   powershell -File scripts\third-party\make-notices.ps1 -Harvest <dir> -AppVersion 35.0.3.1 -Tag heycloud-35.0.3.1 -Commit <sha>
#
# Fails when a shipped EXE/DLL is not covered by any component in components.json, when a file matches more than
# one component, when a license text is missing, or when a version differs from Craft's install.db.
param(
    [Parameter(Mandatory)] [string]$Harvest,
    [Parameter(Mandatory)] [string]$AppVersion,
    [Parameter(Mandatory)] [string]$Tag,
    [Parameter(Mandatory)] [string]$Commit,
    [string]$Repo = "https://github.com/mdobra/heyvalue-desktop",
    [string]$CraftPython = "C:\Python312-x64\python.exe",
    [string]$InstallDb = "C:/CraftRoot/etc/blueprints/install.db"
)
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$repoRoot = (Resolve-Path (Join-Path $here "..\..")).Path
$cfg = Get-Content (Join-Path $here "components.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$comps = @($cfg.components)

# --- versions from Craft's install.db (normalised: "libp11-0.4.21" -> 0.4.21, "6.12.0-1" -> 6.12.0) ------------------
$craftVersions = @{}
if (Test-Path $CraftPython) {
    $pkgs = ($comps | Where-Object { $_.craftPackage } | ForEach-Object { $_.craftPackage }) -join ","
    $py = "import sqlite3,sys`ndb=sqlite3.connect('file:${InstallDb}?mode=ro',uri=True)`nfor p in sys.argv[1].split(','):`n  r=db.execute('SELECT version FROM packageList WHERE packagePath=?',(p,)).fetchone()`n  print(p+'='+(r[0] if r else ''))"
    $tmp = [IO.Path]::GetTempFileName() + ".py"; Set-Content $tmp $py -Encoding ASCII
    $lines = & $CraftPython -I $tmp $pkgs
    if ($LASTEXITCODE -ne 0) { throw "Reading Craft install.db failed ($LASTEXITCODE)" }
    $lines | ForEach-Object { $k, $v = $_ -split '=', 2; $craftVersions[$k] = (($v -replace '^[A-Za-z0-9_]+-(?=\d)', '') -replace '-\d+$', '') }
    if (-not ($craftVersions.Values | Where-Object { $_ })) { throw "No versions read from Craft install.db ($InstallDb)" }
    Remove-Item $tmp -ErrorAction SilentlyContinue
} else { Write-Warning "Craft Python not found - versions not checked against install.db" }
foreach ($c in $comps | Where-Object { $_.craftPackage }) {
    $cv = $craftVersions[$c.craftPackage]
    if ($cv -and $cv -ne $c.version) { throw "Version of $($c.name): components.json says $($c.version), Craft install.db has $cv ($($c.craftPackage)) - update components.json (and its license text if needed)" }
}

# --- coverage: every EXE/DLL must belong to exactly one component ------------------------------------------------
$pe = Get-ChildItem $Harvest -Recurse -File -Include *.exe, *.dll | ForEach-Object { $_.FullName.Substring($Harvest.TrimEnd('\').Length + 1) }
$used = @{}; $problems = @()
foreach ($f in $pe) {
    $hits = @($comps | Where-Object { $c = $_; @($c.files | Where-Object { $f -match $_ }).Count -gt 0 })
    if ($hits.Count -eq 0) { $problems += "not covered: $f" }
    elseif ($hits.Count -gt 1) { $problems += "covered twice ($(($hits | ForEach-Object name) -join ' / ')): $f" }
    else { $used[$hits[0].name] = 1 + [int]$used[$hits[0].name] }
}
if ($problems) { throw "THIRD-PARTY-NOTICES coverage check failed:`n  " + ($problems -join "`n  ") + "`nAdd the component (with its license text) to scripts\third-party\components.json." }

# --- write --------------------------------------------------------------------------------------------------
$shipped = @($comps | Where-Object { $used.ContainsKey($_.name) })
foreach ($c in $shipped) { if ($c.version -eq "@APPVERSION@") { $c.version = $AppVersion } }
$sb = New-Object System.Text.StringBuilder
function W([string]$s = "") { [void]$sb.AppendLine($s) }
W "HeyCloud $AppVersion - Third-party software notices"
W ("=" * 60)
W
W "HeyCloud is free software, based on the Nextcloud desktop client, and is distributed under the"
W "GNU General Public License version 2 or (at your option) any later version (text in section 1)."
W
W "Source code:   $Repo"
W "Release tag:   $Tag   ($Repo/tree/$Tag)"
W "Commit:        $Commit"
W
W "This product includes the third-party components listed below. Each component is used under the"
W "license shown; the full license texts follow the list. Where a license (LGPL) allows you to replace a"
W "library, you may replace the corresponding DLL in the installation folder with your own build of the"
W "same version."
W
W "Components"
W ("-" * 60)
$n = 0
foreach ($c in $shipped) { $n++; W ("{0,2}. {1} {2}" -f $n, $c.name, $c.version); W "    License:   $($c.license)"; W "    Copyright: $($c.copyright)"; W "    Homepage:  $($c.homepage)"; if ($c.note) { W "    Note:      $($c.note)" }; W }
W
W "License texts"
W ("-" * 60)
$n = 0
foreach ($c in $shipped) {
    $n++
    foreach ($t in @($c.texts)) {
        $path = if ($t.StartsWith('/')) { Join-Path $repoRoot $t.TrimStart('/') } else { Join-Path $here "licenses\$t" }
        if (-not (Test-Path $path)) { throw "License text missing: $path" }
        W; W ("=" * 60); W ("[{0}] {1} {2} - {3}" -f $n, $c.name, $c.version, (Split-Path $t -Leaf)); W ("=" * 60); W
        W ((Get-Content $path -Raw -Encoding UTF8).TrimEnd())
    }
}
$out = Join-Path $Harvest "THIRD-PARTY-NOTICES.txt"
[IO.File]::WriteAllText($out, $sb.ToString().Replace("`r`n", "`n").Replace("`n", "`r`n"), (New-Object Text.UTF8Encoding $true))
"THIRD-PARTY-NOTICES.txt: $($shipped.Count) components, $($pe.Count) EXE/DLL files covered, $([math]::Round((Get-Item $out).Length / 1KB)) KB"
