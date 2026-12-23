# Installer for the `bridge` binary (Windows, PowerShell 5.1+). Fetches a public GitHub
# release asset (or private fork with BRIDGE_GITHUB_TOKEN), verifies SHA-256, installs it,
# then runs `bridge init --non-interactive @args`.
# Env: BRIDGE_VERSION (default: latest), BRIDGE_INSTALL_DIR, BRIDGE_GITHUB_TOKEN / GITHUB_TOKEN (optional).
[CmdletBinding()]
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$InitArgs)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Repo = if ($env:BRIDGE_RELEASE_REPO) { $env:BRIDGE_RELEASE_REPO } else { 'Semporchothi-s/Bridge-cli' }
$Api = if ($env:BRIDGE_API_URL) { $env:BRIDGE_API_URL } else { 'https://api.github.com' }
$Dest = if ($env:BRIDGE_INSTALL_DIR) { $env:BRIDGE_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA 'bridge\bin' }
$Version = if ($env:BRIDGE_VERSION) { $env:BRIDGE_VERSION } else { 'latest' }

# ---- RELEASE ASSET NAMING (must match bridge/crates/bridge/src/update/assets.rs) ----
$Triple = 'x86_64-pc-windows-msvc'
$Archive = "bridge-$Triple.zip"
$Checksum = "$Archive.sha256"
$Sums = 'SHA256SUMS'
# -------------------------------------------------------------------------------------

function Fail($msg) { throw "install: $msg" }
$arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
if ($arch -ne 'AMD64') { Fail "unsupported architecture: $arch" }
$isTest = [bool]$env:BRIDGE_INSTALL_TEST
if (-not ($Api.StartsWith('https://') -or ($isTest -and $Api -match '^http://(127\.0\.0\.1|localhost):'))) { Fail 'refusing non-HTTPS API url' }

$Token = if ($env:BRIDGE_GITHUB_TOKEN) { $env:BRIDGE_GITHUB_TOKEN } else { $env:GITHUB_TOKEN }

# GET without following redirects, so any Authorization header never reaches the CDN.
function Get-Api([string]$Url, [string]$Accept, [string]$OutFile) {
    $req = [Net.HttpWebRequest]::Create($Url)
    $req.AllowAutoRedirect = $false
    $req.UserAgent = 'bridge-install'
    $req.Accept = $Accept
    if ($Token) { $req.Headers.Add('Authorization', "Bearer $Token") }
    $req.Headers.Add('X-GitHub-Api-Version', '2022-11-28')
    try { $resp = $req.GetResponse() }
    catch [Net.WebException] {
        if (-not $_.Exception.Response) { Fail "cannot reach $Api" }
        $resp = $_.Exception.Response
    }
    try {
        $code = [int]$resp.StatusCode
        if ($code -ge 300 -and $code -lt 400) { return @{ Code = $code; Location = $resp.Headers['Location'] } }
        if ($code -eq 403 -and $resp.Headers['x-ratelimit-remaining'] -eq '0') {
            Fail 'GitHub rate limit reached; try again later or set GITHUB_TOKEN'
        }
        if ($code -ne 200) { Fail "GitHub returned HTTP $code for $Repo ($Version)" }
        $s = $resp.GetResponseStream()
        $f = [IO.File]::Create($OutFile)
        try { $s.CopyTo($f) } finally { $f.Dispose(); $s.Dispose() }
        return @{ Code = 200 }
    } finally { $resp.Close() }
}

$work = Join-Path ([IO.Path]::GetTempPath()) ("bridge-install-" + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
try {
    $relFile = Join-Path $work 'release.json'
    $relUrl = if ($Version -eq 'latest') { "$Api/repos/$Repo/releases/latest" } else { "$Api/repos/$Repo/releases/tags/$Version" }
    Get-Api $relUrl 'application/vnd.github+json' $relFile | Out-Null
    $release = Get-Content -Raw $relFile | ConvertFrom-Json

    function Get-Asset([string]$Name) {
        $a = $release.assets | Where-Object { $_.name -eq $Name } | Select-Object -First 1
        if (-not $a) { return $null }
        $out = Join-Path $work $Name
        $r = Get-Api "$Api/repos/$Repo/releases/assets/$($a.id)" 'application/octet-stream' $out
        if ($r.Code -ne 200) { Invoke-WebRequest -UseBasicParsing -Uri $r.Location -OutFile $out }  # no auth header
        return $out
    }

    $zip = Get-Asset $Archive
    if (-not $zip) { Fail "release has no asset $Archive" }
    $sumFile = Get-Asset $Checksum
    if ($sumFile) { $line = (Get-Content $sumFile | Select-Object -First 1) }
    else {
        $sumFile = Get-Asset $Sums
        if (-not $sumFile) { Fail "release has neither $Checksum nor $Sums" }
        $line = Get-Content $sumFile | Where-Object { ($_ -split '\s+')[1] -replace '^\*', '' -eq $Archive } | Select-Object -First 1
    }
    $expected = if ($line) { ($line -split '\s+')[0].ToLowerInvariant() } else { '' }
    $actual = (Get-FileHash -Algorithm SHA256 $zip).Hash.ToLowerInvariant()
    if (-not $expected -or $expected -ne $actual) { Fail "SHA-256 mismatch for $Archive; aborting" }

    $x = Join-Path $work 'x'
    Expand-Archive -Path $zip -DestinationPath $x
    $bin = Get-ChildItem -Path $x -Recurse -Filter 'bridge.exe' | Select-Object -First 1
    if (-not $bin) { Fail 'archive contains no bridge.exe' }
    New-Item -ItemType Directory -Force -Path $Dest | Out-Null
    Copy-Item -Force $bin.FullName (Join-Path $Dest 'bridge.exe')
} finally { Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
Write-Host "installed $(Join-Path $Dest 'bridge.exe')"

$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $Dest -and -not $isTest) {
    [Environment]::SetEnvironmentVariable('Path', "$userPath;$Dest".TrimStart(';'), 'User')
    Write-Host "added $Dest to your user PATH (open a new terminal to use it)"
}

if ($Token) { $env:BRIDGE_GITHUB_TOKEN = $Token }
& (Join-Path $Dest 'bridge.exe') init --non-interactive @InitArgs
$rc = $LASTEXITCODE
Write-Host 'run: bridge'
exit $rc
