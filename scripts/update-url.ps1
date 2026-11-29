# HeyCloud - update server URLs and checks, dot-sourced by build.ps1, package.ps1 and sign-kit\make-sign-kit.ps1.
# Decided by Mircea 2026-11-29: production and staging both serve static feeds under /cloud/ (Cloudflare -> Nginx,
# repo heyvalue-update-server). Staging also answers at / for the early test builds (35.0.3.0, 35.0.3.1).
# The trailing slash matters: the client appends "?version=..." and does NOT follow redirects for the check,
# so ".../cloud?version=..." -> 301 -> "Could not check for new updates".

$HeyCloudProductionUpdateUrl = "https://updates.heyvalue.com/cloud/"
$HeyCloudStagingUpdateUrl    = "https://updates.heyvaluex.com/cloud/"

# Throws unless $Url is acceptable. Release builds: exactly the production URL.
function Assert-HeyCloudUpdateUrl([string]$Url, [bool]$Release) {
    if (-not $Url) { throw "Update URL is empty" }
    if (-not $Release) { return }
    if ($Url -match "heyvaluex") { throw "-Release: update URL '$Url' is the STAGING server (heyvaluex). Use -UpdateUrl $HeyCloudProductionUpdateUrl" }
    if ($Url -cne $HeyCloudProductionUpdateUrl) { throw "-Release: update URL must be exactly '$HeyCloudProductionUpdateUrl' (got '$Url')" }
}

# Artifact naming rule (Mircea, 2026-11-29): TEST artifacts carry "-TEST" right before the architecture,
# RELEASE artifacts never contain "-TEST":  HeyCloud-35.0.3.90-TEST-x64.msi  /  HeyCloud-35.0.3.2-x64.msi
# (Linux, built on heyvalue/35.0-linux: HeyCloud-35.0.3.90-TEST-x86_64.AppImage). Accepts a name with or without -TEST.
function Get-HeyCloudArtifactName([string]$Name, [bool]$Release) {
    $m = [regex]::Match($Name, '^(?<base>.+?)(?<test>-TEST)?(?<tail>-(x64|x86|arm64|x86_64|aarch64)(-sign-kit)?\.[A-Za-z0-9]+)$')
    if (-not $m.Success) { throw "Artifact name '$Name' does not match <name>-<version>[-TEST]-<arch>.<ext>" }
    $n = $m.Groups["base"].Value + $(if ($Release) { "" } else { "-TEST" }) + $m.Groups["tail"].Value
    Assert-HeyCloudArtifactName $n $Release
    $n
}
function Assert-HeyCloudArtifactName([string]$Name, [bool]$Release) {
    $hasTest = $Name -cmatch '-TEST'
    if ($Release -and $hasTest) { throw "RELEASE artifact must not contain '-TEST': $Name" }
    if (-not $Release -and -not $hasTest) { throw "TEST artifact must contain '-TEST': $Name" }
}

# Build numbers (4th version part, Mircea 2026-11-29): mandatory; TEST builds use 90 and up (35.0.3.90, .91, ...),
# RELEASE builds 1-89 (.2, .3, ...). A number already used by a tag heycloud-<ver> or heycloud-<ver>-test is refused
# (e.g. 35.0.3.1, the early test build), so a version is never built twice with different content.
$HeyCloudFirstTestBuild = 90
function Assert-HeyCloudVersionBuild([int]$Build, [bool]$Release) {
    if ($Release -and ($Build -lt 1 -or $Build -ge $HeyCloudFirstTestBuild)) { throw "RELEASE build number must be 1-$($HeyCloudFirstTestBuild - 1) (got $Build)" }
    if (-not $Release -and $Build -lt $HeyCloudFirstTestBuild) { throw "TEST build number must be $HeyCloudFirstTestBuild or higher (got $Build)" }
}
# MAJOR.MINOR.PATCH from <src>\VERSION.cmake
function Get-HeyCloudSourceVersion([string]$Src) {
    $v = Get-Content (Join-Path $Src "VERSION.cmake") -Raw
    $p = foreach ($n in "MAJOR", "MINOR", "PATCH") { $m = [regex]::Match($v, "set\(\s*MIRALL_VERSION_$n\s+(\d+)\s*\)"); if (-not $m.Success) { throw "MIRALL_VERSION_$n not found in $Src\VERSION.cmake" }; $m.Groups[1].Value }
    $p -join "."
}
function Assert-HeyCloudVersionUnused([string]$Src, [string]$FullVersion) {
    $tags = @(git -C $Src tag -l "heycloud-$FullVersion" "heycloud-$FullVersion-test")
    if ($tags.Count) { throw "Version $FullVersion is already used (tag $($tags -join ', ')) - pick the next build number" }
}
# Refuse to replace an existing artifact with different content. Returns $true if $Target exists with the same SHA-256.
function Assert-HeyCloudNoOverwrite([string]$Target, [string]$NewFile) {
    if (-not (Test-Path $Target)) { return $false }
    $old = (Get-FileHash $Target -Algorithm SHA256).Hash; $new = (Get-FileHash $NewFile -Algorithm SHA256).Hash
    if ($old -ne $new) { throw "Refusing to overwrite $Target (existing SHA-256 $($old.ToLower()), new $($new.ToLower())). Use the next build number; delete the old file by hand only if it was never handed out." }
    $true
}

# Update URLs compiled into our binaries (<exeBase>*.exe/dll), read from the files themselves.
# Returns objects { File, Urls[] }. Matches any https?://updates.<host>/... string (also updates.nextcloud.org).
function Get-HeyCloudBakedUpdateUrls([string]$Dir, [string]$ExeBase) {
    $latin1 = [Text.Encoding]::GetEncoding(28591)
    $rx = [regex]'https?://updates\.[A-Za-z0-9.-]+(/[!-~]*)?'
    Get-ChildItem $Dir -File | Where-Object { $_.Name -match ("^" + [regex]::Escape($ExeBase) + ".*\.(exe|dll)$") } | ForEach-Object {
        $text = $latin1.GetString([IO.File]::ReadAllBytes($_.FullName))
        [pscustomobject]@{ File = $_.Name; Urls = @($rx.Matches($text) | ForEach-Object Value | Sort-Object -Unique) }
    }
}

# The single update URL baked into the app folder; throws if none, or if binaries disagree.
function Get-HeyCloudBakedUpdateUrl([string]$Dir, [string]$ExeBase) {
    $found = @(Get-HeyCloudBakedUpdateUrls $Dir $ExeBase | Where-Object { $_.Urls.Count })
    $all = @($found | ForEach-Object { $_.Urls } | Sort-Object -Unique)
    if ($all.Count -eq 0) { throw "No update URL found in $Dir\$ExeBase*.exe/dll" }
    if ($all.Count -gt 1) { throw "Different update URLs baked in: " + (($found | ForEach-Object { "$($_.File): $($_.Urls -join ', ')" }) -join "; ") }
    $all[0]
}
