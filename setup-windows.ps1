# MIT License
#
# Copyright (c) 2026 MrBearing
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#
# This is an UNOFFICIAL installer, not an official ROS 2 installer.
# It automates the official pixi-based Windows binary install:
#   https://docs.ros.org/en/rolling/Installation/Windows-Install-Binary.html
# ROS 2 on Windows ships through pixi and conda-forge, not the ROS 2 apt/rpm
# repositories that install.sh uses. This script downloads the official
# ros2/ros2 release archive, verifies its SHA-256 against the digest published
# by GitHub for that release asset, and runs the official pixi steps.
# Windows PowerShell 5.1 (the powershell.exe the README recommends) or
# PowerShell 7+; Windows 11 x64 only.
#
# Test hook: setting GET_ROS2_WINDOWS_MOCK=1 skips the Windows-only runtime
# checks so asset discovery and planning can be tested on other operating
# systems (and older Windows hosts, so host-independent flows such as the
# confirmation prompt stay testable there). It never skips confirmation,
# download verification, or the pixi steps.

#Requires -Version 5.1

[CmdletBinding()]
param(
    [string]$Distro = 'lyrical',
    [string]$Root = 'C:\dev',
    [switch]$DryRun,
    [switch]$Yes,
    [switch]$InstallPixi,
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$script:Program = 'get-ros2-windows'

# Windows PowerShell 5.1 does not define the $IsWindows automatic variable,
# and StrictMode refuses the undefined reference, so Test-Path guards it.
# 5.1 only runs on Windows anyway, where $env:OS is Windows_NT.
$script:IsWindowsHost = if (Test-Path Variable:IsWindows) { [bool]$IsWindows } else { $env:OS -eq 'Windows_NT' }

function Get-HostArchitecture {
    # PROCESSOR_ARCHITECTURE is set by Windows itself (AMD64 / ARM64) and works
    # on every PowerShell version; RuntimeInformation covers the non-Windows
    # mock runs, where the variable is absent.
    if ($env:PROCESSOR_ARCHITECTURE) { return $env:PROCESSOR_ARCHITECTURE }
    [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
}

if ($PSVersionTable.PSEdition -eq 'Desktop') {
    # The GitHub API and CDN require TLS 1.2; .NET Framework defaults can
    # negotiate weaker protocols on older hosts. PowerShell 7 chooses TLS by
    # itself and rejects assignments to this property.
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}

function Get-GithubResource {
    param([string]$Uri)
    # GITHUB_TOKEN (or GH_TOKEN) raises the API rate limit; unauthenticated
    # requests from shared NAT addresses can be exhausted by other users.
    $token = if ($env:GITHUB_TOKEN) { $env:GITHUB_TOKEN } elseif ($env:GH_TOKEN) { $env:GH_TOKEN } else { $null }
    $headers = @{ 'Accept' = 'application/vnd.github+json' }
    if ($token) { $headers['Authorization'] = "Bearer $token" }
    try {
        Invoke-RestMethod -Uri $Uri -Headers $headers -TimeoutSec 60
    }
    catch {
        Stop-Die E_NETWORK ("Unable to query the GitHub API ({0}). Check your internet connection, firewall, and proxy settings, then try again. On shared networks, set GITHUB_TOKEN to raise the API rate limit." -f $_.Exception.Message) 1
    }
}

function Write-Say {
    param([string]$Message)
    Write-Output "[$script:Program] $Message"
}

function Stop-Die {
    param([string]$Code, [string]$Message, [int]$ExitCode = 1)
    Write-Error ("[{0}] ERROR {1}: {2}" -f $script:Program, $Code, $Message) -ErrorAction Continue
    exit $ExitCode
}

function Invoke-DownloadWithRetry {
    param([string]$Uri, [string]$OutFile, [int]$Attempts = 4)
    # Matches install.sh's curl --retry 3 and the official pixi installer:
    # transient failures retry with backoff, but a client error (404, 403, ...)
    # will not change on retry and fails immediately.
    for ($attempt = 1; ; $attempt++) {
        try {
            # -UseBasicParsing: the default parser needs the Internet Explorer
            # engine, which Windows 11 retired. PowerShell 7 accepts the flag
            # as a no-op.
            Invoke-WebRequest -Uri $Uri -OutFile $OutFile -TimeoutSec 0 -UseBasicParsing
            return
        }
        catch {
            # PowerShell 7 surfaces HttpRequestException, Windows PowerShell
            # 5.1 surfaces WebException; both expose the HTTP status when the
            # server answered.
            $webException = $_.Exception
            while ($webException -and -not (($webException -is [System.Net.Http.HttpRequestException]) -or
                    ($webException -is [System.Net.WebException]))) {
                $webException = $webException.InnerException
            }
            $statusCode = 0
            if ($webException -and $webException.Response) {
                $statusCode = [int]$webException.Response.StatusCode
            }
            $isClientError = $statusCode -ge 400 -and $statusCode -lt 500 -and $statusCode -notin 408, 429
            if ($attempt -ge $Attempts -or $isClientError) { throw }
            Write-Say ("Download failed (attempt {0}/{1}), retrying in {2} seconds ..." -f $attempt, $Attempts, $attempt)
            Start-Sleep -Seconds $attempt
        }
    }
}

function Show-Usage {
    @'
ROS 2 installer for native Windows 11 (pixi / conda-forge binaries)
This is an UNOFFICIAL installer, not an official ROS 2 installer.
Provided AS IS, WITHOUT WARRANTY OF ANY KIND.

Usage:
  powershell -ExecutionPolicy Bypass -File setup-windows.ps1 [options]
  (or in PowerShell 7: .\setup-windows.ps1 [options])

Options:
  -Distro NAME      humble / jazzy / lyrical / rolling (default: lyrical)
  -Root PATH        Installation root directory (default: C:\dev).
                    Keep it short: Windows path-length limits apply.
  -DryRun           Show planned steps without downloads or file changes.
  -Yes              Accept the UNOFFICIAL / WITHOUT WARRANTY notice and skip
                    the confirmation prompt.
  -InstallPixi      If pixi is missing, download the official pixi binary from
                    the prefix-dev/pixi GitHub release, verify its SHA-256
                    against the digest GitHub publishes, and install it under
                    %USERPROFILE%\.pixi\bin (honours PIXI_HOME). Only this
                    session's PATH is updated; no registry changes.
  -Help             Show this help.

What this script does:
  1. Checks Windows 11 x64 and a short installation root.
  2. Locates the official ros2/ros2 release archive for the distribution and
     verifies its SHA-256 against the digest GitHub publishes for that asset.
  3. Extracts it to <Root>\<distro>, then runs the official steps:
       pixi install
       pixi run python preinstall_setup_windows.py
  4. Prints how to activate the environment (pixi shell + local_setup.bat).

What this script never does:
  - It does not install pixi, Visual Studio Build Tools, or anything else
    silently. pixi is only installed with an explicit -InstallPixi, and then
    only after the confirmation prompt and a SHA-256 check. Without it, a
    missing pixi stops the script with a pointer to https://pixi.sh/latest/ .
  - It does not touch ROS 2 apt/rpm repositories. On Windows, ROS 2 uses
    pixi with conda-forge packages instead.

Official procedure:
  https://docs.ros.org/en/rolling/Installation/Windows-Install-Binary.html
'@ | Write-Output
}

if ($Help) {
    Show-Usage
    exit 0
}

$KnownDistros = @('humble', 'jazzy', 'lyrical', 'rolling')
if ($Distro -notin $KnownDistros) {
    Stop-Die E_DISTRO ("Unknown distribution '{0}'. Supported: {1}." -f $Distro, ($KnownDistros -join ', ')) 3
}

# --- Environment checks -------------------------------------------------------

$IsMock = $env:GET_ROS2_WINDOWS_MOCK -eq '1'
if (-not $IsMock) {
    if (-not ($script:IsWindowsHost -and $env:OS -eq 'Windows_NT')) {
        Stop-Die E_OS 'This script runs on native Windows 11 only. On Linux or inside WSL, use install.sh instead. macOS is not supported: https://docs.ros.org/en/rolling/Installation/Alternatives/macOS-Development-Setup.html' 3
    }
    if ((Get-HostArchitecture) -notin @('AMD64', 'X64')) {
        Stop-Die E_ARCH 'ROS 2 Windows binaries are published for x64 (win-64) only.' 3
    }
    $buildNumber = (Get-CimInstance Win32_OperatingSystem).BuildNumber
    $build = 0
    if ([int]::TryParse([string]$buildNumber, [ref]$build) -and $build -lt 22000) {
        Stop-Die E_OS ("Windows build {0} was detected. The official ROS 2 Windows binaries support Windows 11 (build 22000 or later) only." -f $build) 3
    }
}

# Windows path-length limitations: the extracted tree is deep, so the root
# must stay short. The official instructions use C:\dev for the same reason.
if ($Root.Length -gt 14) {
    Stop-Die E_PATH ("Installation root '{0}' is too long ({1} characters). The official procedure recommends a short root such as C:\dev because of Windows path-length limits." -f $Root, $Root.Length) 3
}
$RootFull = [System.IO.Path]::GetFullPath($Root)
if ($RootFull.Contains(' ')) {
    Stop-Die E_PATH ("Installation root '{0}' contains spaces. Choose a path without spaces, such as C:\dev." -f $RootFull) 3
}
$Workspace = Join-Path $RootFull $Distro

# --- pixi -----------------------------------------------------------------------
# pixi is a third-party tool, so it is never installed silently. Without
# -InstallPixi a missing pixi stops the script with a pointer to the official
# page. With -InstallPixi the binary comes from the prefix-dev/pixi GitHub
# release and is verified against the digest GitHub publishes for that asset,
# the same trust model as the ROS 2 archive below. Installation happens only
# after the confirmation prompt, like every other system change here.

function Install-Pixi {
    param([object]$Release, [object]$Asset, [string]$Expected)
    Write-Say 'pixi was not found and -InstallPixi was requested; verifying before installing.'
    $pixiTempDir = Join-Path ([System.IO.Path]::GetTempPath()) ('get-ros2-pixi-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $pixiTempDir -Force | Out-Null
    try {
        $pixiZip = Join-Path $pixiTempDir $Asset.name
        Write-Say ("Downloading pixi {0} ..." -f $Release.tag_name)
        try {
            if ($script:LocalPixiPath) {
                # Mock hook only: a local fixture stands in for the pixi asset.
                Copy-Item -LiteralPath $script:LocalPixiPath -Destination $pixiZip
            }
            else {
                Invoke-DownloadWithRetry -Uri $Asset.browser_download_url -OutFile $pixiZip
            }
        }
        catch {
            Stop-Die E_NETWORK ("The pixi download failed ({0}). Check your internet connection, firewall, and proxy settings, then try again." -f $_.Exception.Message) 1
        }
        $pixiActual = (Get-FileHash -Algorithm SHA256 -LiteralPath $pixiZip).Hash.ToLowerInvariant()
        if ($pixiActual -ne $Expected) {
            Stop-Die E_CHECKSUM ("The downloaded pixi archive does not match the SHA-256 digest published by GitHub ({0}). Nothing was installed." -f $Expected) 10
        }
        Write-Say 'pixi SHA-256 verified.'
        $pixiHome = if ($env:PIXI_HOME) { $env:PIXI_HOME } else { Join-Path $env:USERPROFILE '.pixi' }
        $pixiBin = Join-Path $pixiHome 'bin'
        New-Item -ItemType Directory -Path $pixiBin -Force | Out-Null
        Expand-Archive -LiteralPath $pixiZip -DestinationPath $pixiBin -Force
        $pixiBinary = Join-Path $pixiBin ('pixi{0}' -f ($(if ($script:IsWindowsHost) { '.exe' } else { '' })))
        if (-not (Test-Path -LiteralPath $pixiBinary)) {
            Stop-Die E_REPOSITORY ("The pixi archive extracted without a pixi binary at {0}. Install pixi from https://pixi.sh/latest/ instead." -f $pixiBin) 1
        }
        # Only this process is updated; the official installer owns the
        # persistent PATH so this script never edits the registry.
        $env:PATH = "$pixiBin$([System.IO.Path]::PathSeparator)$env:PATH"
    }
    finally {
        Remove-Item -LiteralPath $pixiTempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$Pixi = Get-Command pixi -ErrorAction SilentlyContinue
$NeedPixiInstall = $false
$PixiRelease = $null
$PixiAsset = $null
$PixiExpected = $null
$script:LocalPixiPath = $null
if (-not $Pixi) {
    if (-not $InstallPixi) {
        Stop-Die E_TOOLS 'pixi was not found on PATH. Install it with the official Windows installer or installer script from https://pixi.sh/latest/ , then open a new terminal so pixi is on PATH, and rerun this script. To let this installer fetch and verify the official pixi binary for you, rerun with -InstallPixi.' 127
    }
    if ($DryRun) {
        Stop-Die E_ARGUMENT 'pixi was not found on PATH, so -InstallPixi would download and install it; a dry run makes no changes. Rerun without -DryRun to install pixi, or without -InstallPixi to stop with instructions instead.' 3
    }
    # Test hook (mock mode only): GET_ROS2_WINDOWS_LOCAL_PIXI='path|sha256'
    # replaces the prefix-dev/pixi release lookup with a local fixture, so the
    # verify/extract/PATH flow can be exercised without the GitHub API.
    if ($IsMock -and $env:GET_ROS2_WINDOWS_LOCAL_PIXI) {
        $pixiParts = $env:GET_ROS2_WINDOWS_LOCAL_PIXI -split '\|', 2
        $script:LocalPixiPath = $pixiParts[0]
        $PixiRelease = [pscustomobject]@{ tag_name = 'mock' }
        $PixiAsset = [pscustomobject]@{
            name                 = Split-Path -Leaf $pixiParts[0]
            digest               = 'sha256:' + $pixiParts[1]
            browser_download_url = $pixiParts[0]
        }
        $PixiExpected = $pixiParts[1].ToLowerInvariant()
        $NeedPixiInstall = $true
    }
    else {
        $PixiRelease = Get-GithubResource 'https://api.github.com/repos/prefix-dev/pixi/releases/latest'
        $pixiTarget = if ((Get-HostArchitecture) -in @('ARM64', 'Arm64')) {
            'aarch64-pc-windows-msvc'
        }
        else {
            'x86_64-pc-windows-msvc'
        }
        $PixiAsset = $PixiRelease.assets | Where-Object { $_.name -eq ('pixi-{0}.zip' -f $pixiTarget) } | Select-Object -First 1
        if (-not $PixiAsset) {
            Stop-Die E_REPOSITORY ("The prefix-dev/pixi release '{0}' publishes no {1}.zip asset, so pixi cannot be verified. Install it from https://pixi.sh/latest/ instead." -f $PixiRelease.tag_name, $pixiTarget) 1
        }
        if ($PixiAsset.PSObject.Properties['digest'] -and $PixiAsset.digest -like 'sha256:*') {
            $PixiExpected = $PixiAsset.digest.Substring('sha256:'.Length).ToLowerInvariant()
        }
        if (-not $PixiExpected) {
            Stop-Die E_REPOSITORY ("The pixi asset '{0}' publishes no sha256 digest, so this installer will not install it. Install pixi from https://pixi.sh/latest/ instead." -f $PixiAsset.name) 1
        }
        $NeedPixiInstall = $true
    }
}

# --- Resolve the official release asset ------------------------------------------
# The ros2/ros2 repository publishes one GitHub release per binary snapshot.
# rolling uses the permanent 'release-rolling-nightlies' release; named distros
# use the most recent 'release-<distro>-<date>' release that carries a Windows
# asset. Asset names differ by era (…-windows-release-amd64.zip before lyrical,
# …-windows-AMD64.zip after), so discovery is name-pattern based. GitHub
# publishes a 'sha256:…' digest for every release asset; that digest is the
# verification source, so no separate checksum file is needed.

# Test hook (mock mode only): replace the GitHub asset with a local file and a
# caller-supplied digest so the download/verify/extract flow can be exercised
# with a tiny fabricated archive. Applied before discovery, so mock runs never
# consume GitHub API quota. Never active without GET_ROS2_WINDOWS_MOCK=1.
$script:LocalAssetPath = $null
$asset = $null
if ($IsMock -and $env:GET_ROS2_WINDOWS_LOCAL_ASSET) {
    $localParts = $env:GET_ROS2_WINDOWS_LOCAL_ASSET -split '\|', 2
    $script:LocalAssetPath = $localParts[0]
    # The fixture name must satisfy the same era patterns real discovery
    # matches (ros2-<distro>-*windows*amd64.zip, case-insensitive), so test
    # fixtures with real-looking names exercise discovery unchanged.
    $fixtureName = Split-Path -Leaf $localParts[0]
    if ($fixtureName -notlike ('ros2-{0}-*windows*amd64.zip' -f $Distro)) {
        $fixtureName = ('ros2-{0}-fixture-windows-AMD64.zip' -f $Distro)
    }
    $asset = [pscustomobject]@{
        name                 = $fixtureName
        size                 = (Get-Item -LiteralPath $localParts[0]).Length
        digest               = 'sha256:' + $localParts[1]
        browser_download_url = $localParts[0]
    }
}

if ($asset) {
    # Local fixture supplied by the test hook above; no discovery needed.
}
elseif ($Distro -eq 'rolling') {
    $nightlies = Get-GithubResource 'https://api.github.com/repos/ros2/ros2/releases/tags/release-rolling-nightlies'
    $asset = $nightlies.assets | Where-Object { $_.name -like '*windows*amd64.zip' } | Select-Object -First 1
    if (-not $asset) {
        Stop-Die E_REPOSITORY 'The ros2/ros2 rolling nightly release currently publishes no Windows amd64 archive. Check https://github.com/ros2/ros2/releases for the current nightly, or use the official manual procedure.' 1
    }
}
else {
    $releases = Get-GithubResource 'https://api.github.com/repos/ros2/ros2/releases?per_page=100'
    $asset = $null
    foreach ($candidateRelease in $releases) {
        if ($candidateRelease.tag_name -notlike ('release-{0}-*' -f $Distro)) { continue }
        $candidate = $candidateRelease.assets | Where-Object { $_.name -like ('ros2-{0}-*windows*amd64.zip' -f $Distro) } | Select-Object -First 1
        if ($candidate) { $asset = $candidate; break }
    }
    if (-not $asset) {
        Stop-Die E_REPOSITORY ("No GitHub release for ros2/ros2 was found carrying a {0} Windows amd64 archive. Check https://github.com/ros2/ros2/releases and the official instructions." -f $Distro) 1
    }
}

$expected = $null
if ($asset.PSObject.Properties['digest'] -and $asset.digest -like 'sha256:*') {
    $expected = $asset.digest.Substring('sha256:'.Length).ToLowerInvariant()
}
if (-not $expected) {
    Stop-Die E_REPOSITORY ("The GitHub asset '{0}' publishes no sha256 digest, so this installer cannot verify it. Use the official manual procedure instead: https://docs.ros.org/en/rolling/Installation/Windows-Install-Binary.html" -f $asset.name) 1
}

# TEMP lives under %ENV% on Windows; the fallback keeps mock-mode runs working
# on POSIX test hosts where TEMP is unset.
$TempDir = if ($env:TEMP) { $env:TEMP } else { [System.IO.Path]::GetTempPath() }
$ZipPath = Join-Path $TempDir $asset.name

# --- Confirmation -----------------------------------------------------------------

Write-Say 'This is an UNOFFICIAL installer, not an official ROS 2 installer.'
Write-Say 'Provided AS IS, WITHOUT WARRANTY OF ANY KIND.'
Write-Say ("Distribution:  {0}" -f $Distro)
Write-Say ("Release asset: {0} ({1:N0} bytes)" -f $asset.name, [long]$asset.size)
Write-Say ("Expected SHA-256: {0}" -f $expected)
Write-Say ("Installation root: {0} (workspace: {1})" -f $RootFull, $Workspace)
if ($NeedPixiInstall) {
    Write-Say ('pixi is missing; -InstallPixi will install {0} ({1}) after verification.' -f $PixiAsset.name, $PixiRelease.tag_name)
    Write-Say ('pixi expected SHA-256: {0}' -f $PixiExpected)
}

if ($DryRun) {
    Write-Say 'Dry run: planning only. No downloads, no file changes.'
    foreach ($step in @(
            ('Download {0}' -f $asset.browser_download_url),
            'Verify SHA-256 against the GitHub asset digest',
            ('Extract to {0}' -f $Workspace),
            'Run: pixi install',
            'Run: pixi run python preinstall_setup_windows.py',
            ('Activate with: cd {0}; pixi shell; call local_setup.bat' -f $Workspace))) {
        Write-Say ("  plan: {0}" -f $step)
    }
    exit 0
}

if (-not $Yes) {
    Write-Host ''
    # Console reading, not Read-Host: it honours the [y/N] default when stdin
    # is closed or redirected, and works in non-interactive hosts.
    Write-Host ('Continue installing ROS 2 {0} with this UNOFFICIAL installer, provided WITHOUT WARRANTY? [y/N] ' -f $Distro) -NoNewline
    $answer = [Console]::In.ReadLine()
    if ($answer -notin @('y', 'Y', 'yes', 'Yes', 'YES')) {
        Stop-Die E_CANCELLED 'Installation cancelled. No changes were made.' 5
    }
}

# Install pixi first when requested: every later step calls the pixi binary.
if ($NeedPixiInstall) {
    Install-Pixi -Release $PixiRelease -Asset $PixiAsset -Expected $PixiExpected
    $Pixi = Get-Command pixi -ErrorAction SilentlyContinue
    if (-not $Pixi) {
        Stop-Die E_TOOLS 'pixi was installed but could not be started from the new install directory. Open a new terminal so PATH includes it, then rerun this script.' 127
    }
    Write-Say ('Using pixi from {0}' -f $Pixi.Source)
}

# --- Download and verify ------------------------------------------------------------

if (Test-Path $ZipPath) {
    Write-Say 'A previous download exists; verifying it before reuse.'
    $stale = (Get-FileHash -Algorithm SHA256 -LiteralPath $ZipPath).Hash.ToLowerInvariant()
    if ($stale -eq $expected) {
        Write-Say 'Existing download matches the expected SHA-256.'
    }
    else {
        Write-Say 'Existing download does not match; downloading again.'
        Remove-Item -LiteralPath $ZipPath -Force
    }
}
if (-not (Test-Path $ZipPath)) {
    Write-Say ("Downloading {0} ..." -f $asset.name)
    try {
        if ($script:LocalAssetPath) {
            # Mock hook only: a local fixture stands in for the release asset.
            Copy-Item -LiteralPath $script:LocalAssetPath -Destination $ZipPath
        }
        else {
            Invoke-DownloadWithRetry -Uri $asset.browser_download_url -OutFile $ZipPath
        }
    }
    catch {
        Stop-Die E_NETWORK ("The download failed ({0}). Check your internet connection, firewall, and proxy settings, then try again." -f $_.Exception.Message) 1
    }
}

Write-Say 'Verifying SHA-256 ...'
$actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $ZipPath).Hash.ToLowerInvariant()
if ($actual -ne $expected) {
    Stop-Die E_CHECKSUM ("The downloaded file does not match the SHA-256 digest published by GitHub for the release asset ({0}). It may be corrupted or changed. Installation has stopped; the download was kept at {1} for inspection." -f $expected, $ZipPath) 10
}
Write-Say 'SHA-256 verified.'

# --- Extract -------------------------------------------------------------------------

if (Test-Path $Workspace) {
    if (@(Get-ChildItem -LiteralPath $Workspace).Count -gt 0 -and -not (Test-Path (Join-Path $Workspace 'pixi.toml'))) {
        Stop-Die E_REMOVAL_REQUIRED ("The directory {0} exists and is not an unpacked ROS 2 {1} archive. Move it away or choose another root with -Root; this installer will not delete existing files." -f $Workspace, $Distro) 1
    }
}
Write-Say ("Extracting to {0} ..." -f $Workspace)
New-Item -ItemType Directory -Path $Workspace -Force | Out-Null
try {
    Expand-Archive -LiteralPath $ZipPath -DestinationPath $Workspace -Force
}
catch {
    Stop-Die E_COMMAND ("Extraction failed ({0}). Check available disk space (roughly 2 GB is needed) and that no file inside {1} is locked by a running process." -f $_.Exception.Message, $Workspace) 1
}

# The archive may contain a single top-level directory; flatten it so pixi.toml
# sits directly in the workspace, matching the official "cd into the unpacked
# directory" step.
$inner = @(Get-ChildItem -LiteralPath $Workspace -Directory |
    Where-Object { Test-Path (Join-Path $_.FullName 'pixi.toml') } | Select-Object -First 1)
if ($inner.Count -gt 0 -and -not (Test-Path (Join-Path $Workspace 'pixi.toml'))) {
    Write-Say ("Moving archive contents from {0} up to {1} ..." -f $inner[0].Name, $Workspace)
    Get-ChildItem -LiteralPath $inner[0].FullName -Force | Move-Item -Destination $Workspace -Force
    Remove-Item -LiteralPath $inner[0].FullName -Force -Recurse
}
if (-not (Test-Path (Join-Path $Workspace 'pixi.toml'))) {
    Stop-Die E_REPOSITORY ("The extracted archive has no pixi.toml at the expected location under {0}. The archive layout may have changed; use the official manual procedure." -f $Workspace) 1
}

# --- pixi install + preinstall ----------------------------------------------------------

Push-Location $Workspace
try {
    Write-Say 'Running pixi install (this resolves conda-forge packages and can take a while) ...'
    & pixi install
    if ($LASTEXITCODE -ne 0) {
        Stop-Die E_COMMAND ("pixi install failed with exit code {0}. See the pixi output above. The official procedure: https://docs.ros.org/en/rolling/Installation/Windows-Install-Binary.html" -f $LASTEXITCODE) 1
    }
    if (Test-Path (Join-Path $Workspace 'preinstall_setup_windows.py')) {
        Write-Say 'Running pixi run python preinstall_setup_windows.py ...'
        & pixi run python preinstall_setup_windows.py
        if ($LASTEXITCODE -ne 0) {
            Stop-Die E_COMMAND ("preinstall_setup_windows.py failed with exit code {0}. See the output above and the official procedure." -f $LASTEXITCODE) 1
        }
    }
    else {
        Write-Say 'Note: this archive has no preinstall_setup_windows.py; skipping that official step.'
    }
}
finally {
    Pop-Location
}

Write-Say ''
Write-Say ("ROS 2 {0} is installed at {1}." -f $Distro, $Workspace)
Write-Say 'To use it, open a new terminal and run:'
Write-Say ("    cd {0}" -f $Workspace)
Write-Say '    pixi shell'
Write-Say '    call local_setup.bat'
Write-Say 'Then in two terminals: ros2 run demo_nodes_cpp talker / ros2 run demo_nodes_py listener'
Write-Say 'To compile your own C++ packages, install Visual Studio Build Tools 2022'
Write-Say '("Desktop development with C++") and use the x64 Native Tools Command Prompt.'
exit 0
