# HeyCloud MSI tests - runs INSIDE Windows Sandbox (see heycloud-test.wsb). Never run this on a real PC:
# it installs and uninstalls software.
#
#   -Phase auto      (default, started by the .wsb at logon) automated checks, results in C:\results\results.txt:
#       1. fresh install (/qn), files, ARP, shortcuts, registry, shell extensions, client starts, uninstall
#       2. side by side with the official Nextcloud client (latest x64 MSI from GitHub, needs internet)
#       3. upgrade from HeyValueCloud 3.4.2 (/qn) with its autostart entry, HeyCloud via "msiexec /passive"
#          like the 3.4.2 updater: legacy removed, autostart moved, HeyCloud started
#       (1. also: packaging contents, every DLL/plugin loads from the install folder, TLS to cloud.heyvalue.com,
#        Qt translations load with language=de - catches files removed by package-exclude.txt by mistake)
#   -Phase legacy-manual   installs HeyValueCloud 3.4.2 only; then log in + sync by hand and run
#   -Phase legacy-upgrade  installs HeyCloud over it (/passive) and reports; check account + folder by hand.
#   -Phase manual-checks   installs HeyCloud with the UI forced to German and writes a checklist for a person:
#                          Qt dialogs translated, file picker, TLS login, sync, tray, settings, Explorer integration.
param([ValidateSet("auto", "legacy-manual", "legacy-upgrade", "manual-checks")] [string]$Phase = "auto",
      # internal: only run the DLL load test on this folder and print failures (used in a child process)
      [string]$LoadTestOnly = "")

# Load every DLL of the install folder (plugins included) against the install folder only: a DLL whose
# dependencies were removed by package-exclude.txt fails here even if the client never touched it so far.
function Test-LoadAllDlls([string]$dir) {
    $code = @"
using System; using System.Runtime.InteropServices;
public static class Ldr {
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern IntPtr AddDllDirectory(string d);
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] public static extern IntPtr LoadLibraryExW(string f, IntPtr h, uint flags);
  [DllImport("kernel32.dll")] public static extern bool FreeLibrary(IntPtr h);
}
"@
    Add-Type $code
    [void][Ldr]::AddDllDirectory($dir)
    $bad = @()
    foreach ($d in Get-ChildItem $dir -Recurse -File -Filter *.dll) {
        # LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_USER_DIRS | LOAD_LIBRARY_SEARCH_SYSTEM32
        $h = [Ldr]::LoadLibraryExW($d.FullName, [IntPtr]::Zero, 0x100 -bor 0x400 -bor 0x800)
        if ($h -eq [IntPtr]::Zero) { $bad += "$($d.FullName.Substring($dir.Length + 1)) (error $([Runtime.InteropServices.Marshal]::GetLastWin32Error()))" } else { [void][Ldr]::FreeLibrary($h) }
    }
    return $bad
}

if ($LoadTestOnly) { Test-LoadAllDlls $LoadTestOnly; exit 0 }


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

function Test-PackagingAndRuntime {
    Note "      --- packaging contents"
    Check "qt.conf present" (Test-Path (Join-Path $hcDir "qt.conf"))
    Check "Qt translations present (qt_de, qtbase_de)" ((Test-Path (Join-Path $hcDir "translations\qt_de.qm")) -and (Test-Path (Join-Path $hcDir "translations\qtbase_de.qm")))
    Check "THIRD-PARTY-NOTICES.txt present" (Test-Path (Join-Path $hcDir "THIRD-PARTY-NOTICES.txt"))
    Check "no .pdb installed" (@(Get-ChildItem $hcDir -Recurse -Filter *.pdb).Count -eq 0)
    Note ("      installed: {0} files, {1:N1} MB" -f @(Get-ChildItem $hcDir -Recurse -File).Count, ((Get-ChildItem $hcDir -Recurse -File | Measure-Object Length -Sum).Sum / 1MB))
    # separate process: loaded DLLs stay loaded
    $bad = powershell -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -LoadTestOnly $hcDir 2>$null
    $bad = @($bad | Where-Object { $_ -match '\(error' })
    Check "every DLL/plugin loads from the install folder" ($bad.Count -eq 0) ("{0} failed: {1}" -f $bad.Count, (($bad | Select-Object -First 5) -join '; '))
    Note "      --- TLS: heycloudcmd against https://cloud.heyvalue.com with dummy credentials (expect an auth error, not a TLS error)"
    $tmp = New-Item -ItemType Directory -Force (Join-Path $env:TEMP "hc-tls")
    $outTxt = & (Join-Path $hcDir "heycloudcmd.exe") --non-interactive -u "sandbox-test" -p "wrong" $tmp.FullName "https://cloud.heyvalue.com" 2>&1 | Out-String
    $tlsBad = $outTxt -match '(?i)ssl|tls|handshake|certificate|No functional TLS backend'
    $authOk = $outTxt -match '(?i)401|auth|credential|password|denied|unauthori'
    Check "TLS connection works (auth error, no TLS error)" ($authOk -and -not $tlsBad) ($outTxt.Trim() -replace '\s+', ' ').Substring(0, [Math]::Min(200, ($outTxt.Trim() -replace '\s+', ' ').Length))
    Note "      --- Qt translations at runtime: language=de, start, read the client log"
    $cfgDir = Join-Path $env:APPDATA "HeyCloud"; New-Item -ItemType Directory -Force $cfgDir | Out-Null
    $cfg = Join-Path $cfgDir "heycloud.cfg"
    if (Test-Path $cfg) { $c = Get-Content $cfg -Raw } else { $c = "[General]`r`n" }
    if ($c -notmatch '(?m)^language=') { $c = $c -replace '\[General\]', "[General]`r`nlanguage=de" }
    Set-Content $cfg $c -Encoding ASCII
    Get-Process heycloud -ErrorAction SilentlyContinue | Stop-Process -Force
    $p = Start-Process $hcExe -ArgumentList "--logdebug" -PassThru; Start-Sleep 20
    $logs = Get-ChildItem $cfgDir, (Join-Path $cfgDir "logs"), $env:TEMP -Recurse -File -Include *heycloud*.log*, *.log -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 5
    $logText = ($logs | ForEach-Object { Get-Content $_.FullName -Raw -ErrorAction SilentlyContinue }) -join "`n"
    Check "client selected German (log)" ($logText -match 'selected application language:\s*"?de') "logs: $(($logs | ForEach-Object Name) -join ', ')"
    Check "Qt translation catalog loaded (no 'impossible to load Qt translation catalog')" ($logText -and $logText -notmatch 'impossible to load Qt translation catalog')
    Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue; Start-Sleep 2
    (Get-Content $cfg) | Where-Object { $_ -notmatch '^language=' } | Set-Content $cfg -Encoding ASCII
    Note "      --- Explorer integration (registration)"
    foreach ($clsid in "{A05BC674-4E70-4347-B819-E2CA21F22AD1}", "{D36CB9EC-8E8E-47BE-AAE8-A80347DBC69C}", "{D99541A8-3415-48D8-8CD6-C9518954D468}") {
        Check "shell extension $clsid registered" (Test-Path "Registry::HKEY_CLASSES_ROOT\CLSID\$clsid\InprocServer32")
    }
    Check "overlay identifiers 'HeyCloud*' present" (@(Get-ChildItem "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\ShellIconOverlayIdentifiers" | Where-Object { $_.PSChildName -match 'HeyCloud' }).Count -eq 5)
}

function Test-FreshInstall {
    Note "`n=== 1. Fresh install / run / uninstall"
    $rc = Invoke-Msi @("/i", "`"$($msi.FullName)`"", "/qn") "1-install.log"
    Check "install exit code 0" ($rc -eq 0) "rc=$rc"
    Test-PackagingAndRuntime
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
    "manual-checks" {
        Note "`n=== Manual checks (German UI forced via language=de)"
        if (-not (Test-Path $hcExe)) { $rc = Invoke-Msi @("/i", "`"$($msi.FullName)`"", "/qn") "4-install.log"; Check "install exit code 0" ($rc -eq 0) "rc=$rc" }
        $cfgDir = Join-Path $env:APPDATA "HeyCloud"; New-Item -ItemType Directory -Force $cfgDir | Out-Null
        $cfg = Join-Path $cfgDir "heycloud.cfg"
        if (-not (Test-Path $cfg)) { "[General]`r`nlanguage=de" | Set-Content $cfg -Encoding ASCII }
        elseif ((Get-Content $cfg -Raw) -notmatch '(?m)^language=') { ((Get-Content $cfg -Raw) -replace '\[General\]', "[General]`r`nlanguage=de") | Set-Content $cfg -Encoding ASCII }
        Start-Process $hcExe | Out-Null
        $list = @(
            "[ ] 1. Wizard and settings are in German; Qt-provided texts too (e.g. standard buttons 'Abbrechen', 'Schließen')."
            "[ ] 2. File picker: in the wizard or Settings > Add folder, 'Choose folder' opens the Windows folder dialog; its buttons are German."
            "[ ] 3. TLS login: log in to https://cloud.heyvalue.com in the browser; the account appears in HeyCloud (no certificate/TLS error)."
            "[ ] 4. Sync: a folder syncs both ways (create a file locally and in the web UI)."
            "[ ] 5. Tray: HeyCloud logo with check badge when idle, sync icon while syncing; tray menu opens and works."
            "[ ] 6. Settings: all tabs open (General, Network, Account); About shows 'HeyCloud' and HeyValue, no git revision line."
            "[ ] 7. Explorer: 'HeyCloud' entry in the navigation pane; status icons (overlays or cloud/check states) on synced files;"
            "       right-click context menu shows the HeyCloud entries (share, copy link ...)."
            "[ ] 8. Help > Legal notice / installation folder: THIRD-PARTY-NOTICES.txt opens and lists the components."
        )
        $list | ForEach-Object { Note $_ }
        $list | Set-Content (Join-Path $res "manual-checklist.txt") -Encoding UTF8
        Note "Tick the boxes in C:\results\manual-checklist.txt (= sandbox-results on the host) and send it back."
    }
    "legacy-upgrade" {
        Note "`n=== Legacy, manual: upgrade to HeyCloud"
        Note "      legacy config before: $(Test-Path "$env:APPDATA\HeyValueCloud\heyvaluecloud.cfg")"
        Upgrade-FromLegacy
        Note "CHECK BY HAND: HeyCloud shows a 'Legacy import' prompt or the imported account, the same sync folder, no full re-download."
    }
}
Note "`nDone: $script:fail failure(s). Logs: $res"
