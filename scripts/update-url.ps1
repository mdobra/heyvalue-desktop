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
# RELEASE artifacts never contain "-TEST":  HeyCloud-35.0.3.1-TEST-x64.msi  /  HeyCloud-35.0.3.2-x64.msi
# (Linux: scripts/build-appimage.sh, HeyCloud-35.0.3.0-TEST-x86_64.AppImage). Accepts a name with or without -TEST.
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
