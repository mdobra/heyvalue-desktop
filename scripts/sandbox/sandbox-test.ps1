# HeyCloud MSI tests - runs INSIDE Windows Sandbox (see heycloud-test.wsb). Never run this on a real PC:
# it installs and uninstalls software.
#
#   -Phase auto      (default, started by the .wsb at logon) automated checks, results in C:\results\results.txt:
#       1. fresh install (/qn), files, ARP, shortcuts, registry, shell extensions, client starts, uninstall
#       2. side by side with the official Nextcloud client (latest x64 MSI from GitHub, needs internet)
#       3. upgrade from HeyValueCloud 3.4.2 (/qn) with its autostart entry, HeyCloud via "msiexec /passive"
#          like the 3.4.2 updater: legacy removed, autostart moved, HeyCloud started
#   -Phase legacy-manual   installs HeyValueCloud 3.4.2 only; then log in + sync by hand and run
#   -Phase legacy-upgrade  installs HeyCloud over it (/passive) and reports; check account + folder by hand.
param([ValidateSet("auto", "legacy-manual", "legacy-upgrade")] [string]$Phase = "auto")

$pkg = "C:\pkg"; $legacyDir = "C:\legacy"; $res = "C:\results"
New-Item -ItemType Directory -Force $res | Out-Null
$log = Join-Path $res "results-$Phase.txt"
"HeyCloud sandbox test, phase $Phase, $(Get-Date -Format s), Windows build $((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber)" | Set-Content $log
$script:fail = 0
function Note([string]$msg) { $msg | Tee-Object -FilePath $log -Append | Out-Host }
function Check([string]$name, [bool]$ok, [string]$detail = "") {
    if (-not $ok) { $script:fail++ }
    Note ("{0}  {1}{2}" -f ($(if ($ok) { "PASS" } else { "FAIL" })), $name, $(if ($detail) { "  [$detail]" } else { "" }))
}
function Get-Arp([string]$name) {
    Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*" -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -eq $name }
}
function Invoke-Msi([string[]]$msiArgs, [string]$logName) {
    $p = Start-Process msiexec.exe -ArgumentList ($msiArgs + @("/l*v", "`"$res\$logName`"")) -Wait -PassThru
    return $p.ExitCode
}
$msi = Get-ChildItem $pkg -Filter "HeyCloud-*-x64.msi" | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$legacyMsi = Join-Path $legacyDir "HeyValueCloud-3.4.2-Win64-x64.msi"
$hcDir = "C:\Program Files\HeyCloud"; $hcExe = Join-Path $hcDir "heycloud.exe"
$run = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run"
Note "HeyCloud MSI: $($msi.FullName)"

function Test-FreshInstall {
    Note "`n=== 1. Fresh install / run / uninstall"
    $rc = Invoke-Msi @("/i", "`"$($msi.FullName)`"", "/qn") "1-install.log"
    Check "install exit code 0" ($rc -eq 0) "rc=$rc"
    Check "heycloud.exe installed" (Test-Path $hcExe)
    Check "sync-exclude.lst next to exe" (Test-Path (Join-Path $hcDir "sync-exclude.lst"))
    $arp = Get-Arp "HeyCloud"
    Check "ARP entry HeyCloud / HeyValue" ($arp -and $arp.Publisher -eq "HeyValue") "$($arp.DisplayName) $($arp.Publisher) $($arp.DisplayVersion)"
    Check "Start Menu shortcut 'HeyCloud'" (Test-Path "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\HeyCloud.lnk")
    Check "HKLM\Software\HeyValue\HeyCloud" (Test-Path "HKLM:\SOFTWARE\WOW6432Node\HeyValue\HeyCloud")
    Check "context menu CLSID registered" (Test-Path "Registry::HKEY_CLASSES_ROOT\CLSID\{A05BC674-4E70-4347-B819-E2CA21F22AD1}")
    Check "no Nextcloud folder created" (-not (Test-Path "C:\Program Files\Nextcloud"))
    $p = Start-Process $hcExe -PassThru; Start-Sleep 15; $p.Refresh()
    Check "client starts and keeps running" (-not $p.HasExited)
    $title = (Get-Process -Id $p.Id -ErrorAction SilentlyContinue).MainWindowTitle
    Note "      window title: '$title'"
    Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; Start-Sleep 3
    $rc = Invoke-Msi @("/x", "`"$($msi.FullName)`"", "/qn") "1-uninstall.log"
    Check "uninstall exit code 0" ($rc -eq 0) "rc=$rc"
    Check "files removed" (-not (Test-Path $hcExe))
    Check "ARP entry removed" (-not (Get-Arp "HeyCloud"))
    Check "context menu CLSID removed" (-not (Test-Path "Registry::HKEY_CLASSES_ROOT\CLSID\{A05BC674-4E70-4347-B819-E2CA21F22AD1}"))
}

function Test-SideBySide {
    Note "`n=== 2. Side by side with the official Nextcloud client"
    try {
        $rel = Invoke-RestMethod "https://api.github.com/repos/nextcloud-releases/desktop/releases/latest" -UseBasicParsing
        $asset = $rel.assets | Where-Object { $_.name -match "x64\.msi$" } | Select-Object -First 1
        $ncMsi = Join-Path $env:TEMP $asset.name
        Invoke-WebRequest $asset.browser_download_url -OutFile $ncMsi -UseBasicParsing
        Note "      official client: $($asset.name)"
    } catch { Check "download official Nextcloud MSI" $false $_.Exception.Message; return }
    $rc = Invoke-Msi @("/i", "`"$ncMsi`"", "/qn") "2-nextcloud-install.log"; Check "Nextcloud installs" ($rc -eq 0) "rc=$rc"
    $rc = Invoke-Msi @("/i", "`"$($msi.FullName)`"", "/qn") "2-heycloud-install.log"; Check "HeyCloud installs next to it" ($rc -eq 0) "rc=$rc"
    Check "both in ARP" ((Get-Arp "Nextcloud") -and (Get-Arp "HeyCloud"))
    Check "Nextcloud not replaced (exe still there)" (Test-Path "C:\Program Files\Nextcloud\nextcloud.exe")
    $a = Start-Process "C:\Program Files\Nextcloud\nextcloud.exe" -PassThru; $b = Start-Process $hcExe -PassThru; Start-Sleep 15
    $a.Refresh(); $b.Refresh()
    Check "both clients run at the same time" ((-not $a.HasExited) -and (-not $b.HasExited))
    Check "separate config folders" ((Test-Path "$env:APPDATA\Nextcloud") -and (Test-Path "$env:APPDATA\HeyCloud"))
    Stop-Process -Id $a.Id, $b.Id -Force -ErrorAction SilentlyContinue; Start-Sleep 3
    $rc = Invoke-Msi @("/x", "`"$($msi.FullName)`"", "/qn") "2-heycloud-uninstall.log"; Check "HeyCloud uninstalls" ($rc -eq 0) "rc=$rc"
    Check "Nextcloud still installed after HeyCloud uninstall" ((Get-Arp "Nextcloud") -and (Test-Path "C:\Program Files\Nextcloud\nextcloud.exe"))
    Note "      note: nc:// is shared by design (BRANDING.md); after HeyCloud uninstall nc:// registered: $(Test-Path 'Registry::HKEY_CLASSES_ROOT\nc')"
    Invoke-Msi @("/x", "`"$ncMsi`"", "/qn") "2-nextcloud-uninstall.log" | Out-Null
}

function Install-Legacy([bool]$seedAutostart) {
    $rc = Invoke-Msi @("/i", "`"$legacyMsi`"", "/qn") "3-legacy-install.log"
    Check "HeyValueCloud 3.4.2 installs" ($rc -eq 0) "rc=$rc"
    Check "legacy in ARP" ([bool](Get-Arp "HeyValueCloud"))
    if ($seedAutostart) {
        # the 3.4.2 client writes this after its setup wizard; simulate it for the automated run
        New-ItemProperty -Path $run -Name "HeyValueCloud" -Value "C:\Program Files\HeyValueCloud\heyvaluecloud.exe" -PropertyType String -Force | Out-Null
    }
}

function Upgrade-FromLegacy {
    Get-Process heyvaluecloud -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 2
    # same msiexec mode as the 3.4.2 updater (ocupdater.cpp: msiexec /promptrestart /passive /i)
    $rc = Invoke-Msi @("/promptrestart", "/passive", "/i", "`"$($msi.FullName)`"") "3-heycloud-upgrade.log"
    Check "HeyCloud upgrade exit code 0" ($rc -eq 0) "rc=$rc"
    Start-Sleep 10
    Check "HeyValueCloud removed from ARP" (-not (Get-Arp "HeyValueCloud"))
    Check "HeyValueCloud program folder gone" (-not (Test-Path "C:\Program Files\HeyValueCloud\heyvaluecloud.exe"))
    Check "HeyCloud in ARP" ([bool](Get-Arp "HeyCloud"))
    $runVals = Get-ItemProperty $run -ErrorAction SilentlyContinue
    Check "legacy autostart removed" (-not $runVals.HeyValueCloud)
    Check "HeyCloud autostart set" ($runVals.HeyCloud -eq $hcExe) "$($runVals.HeyCloud)"
    Check "HeyCloud started after the upgrade" ([bool](Get-Process heycloud -ErrorAction SilentlyContinue))
}

switch ($Phase) {
    "auto" {
        Test-FreshInstall
        Test-SideBySide
        Note "`n=== 3. Upgrade from HeyValueCloud 3.4.2 (automated, no account)"
        Install-Legacy $true
        Upgrade-FromLegacy
    }
    "legacy-manual" {
        Note "`n=== Legacy, manual: install HeyValueCloud 3.4.2"
        Install-Legacy $false
        Note "NOW: start HeyValueCloud, log in to cloud.heyvalue.com, choose a sync folder, wait for the sync."
        Note "THEN run: powershell -ExecutionPolicy Bypass -File C:\tests\sandbox-test.ps1 -Phase legacy-upgrade"
    }
    "legacy-upgrade" {
        Note "`n=== Legacy, manual: upgrade to HeyCloud"
        Note "      legacy config before: $(Test-Path "$env:APPDATA\HeyValueCloud\heyvaluecloud.cfg")"
        Upgrade-FromLegacy
        Note "CHECK BY HAND: HeyCloud shows a 'Legacy import' prompt or the imported account, the same sync folder, no full re-download."
    }
}
Note "`nDone: $script:fail failure(s). Logs: $res"
