#Requires -Version 5.1
<#
Native smoke suite for setup-windows.ps1, run on real Windows runners
(check-windows-pixi.yml: windows-2025 and windows-2022).

tests/windows-pixi.sh is the deep suite: it bypasses the OS gate with
GET_ROS2_WINDOWS_MOCK=1 and fabricates archives, so every branch runs on
Linux with PowerShell 7. That design cannot answer what only a real Windows
host can:

  - whether the README entrypoint (powershell.exe, i.e. Windows PowerShell
    5.1 on Windows 11) parses and runs the script at all;
  - whether the real OS gate accepts the Windows 11 codebase (windows-2025
    is build 26100, the same codebase as Windows 11 24H2) and refuses
    Windows 10-era hosts (windows-2022 = build 20348) by name;
  - whether real GitHub API asset resolution and digest reporting work on
    a real Windows TLS stack (TLS 1.2 bootstrap included).

This suite deliberately stops before any large download or install: nothing
runs with -Yes, so the 550 MB archive is never fetched and pixi is only a
PATH stub. The pixi-dependent endgame stays covered by the mocked
end-to-end cases in tests/windows-pixi.sh.

x64 hosts only: on windows-11-arm the gate would stop at E_ARCH before the
build check, which no case here expects.

Exit code: 0 when every case passes, 1 otherwise.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$installer = Join-Path $root 'setup-windows.ps1'
# The README entrypoint: powershell.exe is Windows PowerShell 5.1, the
# interpreter real users actually get. Always spawn through it, even when
# this file itself happens to run under pwsh 7. The override exists only
# so the harness plumbing can be self-tested on Linux with pwsh; CI on
# the Windows runners never sets it.
$posh = if ($env:GET_ROS2_WINDOWS_POSH) { $env:GET_ROS2_WINDOWS_POSH }
        else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
$native = $env:OS -eq 'Windows_NT'

$script:Count = 0
$script:Failed = 0

function Pass {
    param([string]$Name)
    $script:Count++
    Write-Output ('ok {0} - {1}' -f $script:Count, $Name)
}

function Fail {
    param([string]$Name)
    $script:Failed++
    Write-Output ('FAIL: {0}' -f $Name)
}

# Run setup-windows.ps1 in a child powershell.exe (the README entrypoint).
# StdinLines @() closes stdin immediately, which the installer treats as the
# [y/N] default (no answer). ErrorActionPreference drops to Continue: on
# Windows PowerShell 5.1, stderr from a native command through 2>&1 becomes
# an error record, and Stop would turn the installer's own diagnostics into
# a thrown NativeCommandError before any case could inspect them.
function Run-Installer {
    param([string[]]$Arguments, [object[]]$StdinLines = $null)
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $out = if ($null -eq $StdinLines) {
            & $posh -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $installer @Arguments 2>&1 | Out-String
        }
        else {
            $StdinLines | & $posh -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $installer @Arguments 2>&1 | Out-String
        }
    }
    finally {
        $ErrorActionPreference = $previous
    }
    [pscustomobject]@{ Status = $LASTEXITCODE; Text = [string]$out }
}

# One case: exit status plus every required substring, one ok/FAIL line.
function Expect-Installer {
    param([string[]]$Arguments, [string[]]$Needles, [string]$Name,
          [int]$Status = 0, [object[]]$StdinLines = $null)
    $result = Run-Installer -Arguments $Arguments -StdinLines $StdinLines
    if ($result.Status -ne $Status) {
        Write-Output $result.Text
        Fail ('{0}: exited {1}, expected {2}' -f $Name, $result.Status, $Status)
        return
    }
    foreach ($needle in $Needles) {
        if (-not $result.Text.Contains($needle)) {
            Write-Output $result.Text
            Fail ('{0}: missing ''{1}''' -f $Name, $needle)
            return
        }
    }
    Pass $Name
}

function Clear-Mock {
    Remove-Item Env:GET_ROS2_WINDOWS_MOCK -ErrorAction SilentlyContinue
    Remove-Item Env:GET_ROS2_WINDOWS_LOCAL_PIXI -ErrorAction SilentlyContinue
    # Keep a caller-provided local asset (offline mode) so mock runs never
    # touch the GitHub API; otherwise clear it for a real resolution.
    if (-not $script:OfflineAsset) {
        Remove-Item Env:GET_ROS2_WINDOWS_LOCAL_ASSET -ErrorAction SilentlyContinue
    }
}

# --- Environment ---------------------------------------------------------------

$build = 0
# Dev hook (paired with GET_ROS2_WINDOWS_POSH): stand in for the CIM host
# build when self-testing the harness off Windows. CI never sets it.
$buildText = if ($env:GET_ROS2_WINDOWS_HOST_BUILD) { $env:GET_ROS2_WINDOWS_HOST_BUILD }
             else { (Get-CimInstance Win32_OperatingSystem).BuildNumber }
if (-not [int]::TryParse([string]$buildText, [ref]$build)) {
    Fail 'host build number unreadable'
    exit 1
}
Write-Output ('# host: build {0}, {1}' -f $build, $env:PROCESSOR_ARCHITECTURE)
Write-Output ('# powershell.exe: ' + ((& $posh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()').Trim()))

# A pixi stub so runs reach asset resolution without a real pixi; it records
# every call, and dry runs must never make one. The .cmd extension is what
# Windows Get-Command resolves through PATHEXT.
# TEMP lives under %ENV% on Windows; the fallback keeps the Linux self-test
# working, mirroring the installer itself.
$tempDir = if ($env:TEMP) { $env:TEMP } else { [System.IO.Path]::GetTempPath() }
$stubDir = Join-Path $tempDir ('gwstub-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $stubDir -Force | Out-Null
Set-Content -LiteralPath (Join-Path $stubDir 'pixi.cmd') -Value '@echo pixi %*>>"%GW_STUB_LOG%"'
# POSIX twin for the Linux self-test only: Windows Get-Command resolves bare
# names through PATHEXT and never matches the extensionless file there.
if (-not $native) {
    Set-Content -LiteralPath (Join-Path $stubDir 'pixi') -Value '#!/bin/sh' -NoNewline
    Add-Content -LiteralPath (Join-Path $stubDir 'pixi') -Value 'printf "pixi %s\n" "$*" >> "$GW_STUB_LOG"'
    chmod +x (Join-Path $stubDir 'pixi')
}
$env:GW_STUB_LOG = Join-Path $stubDir 'calls'
$env:PATH = "$stubDir$([System.IO.Path]::PathSeparator)$env:PATH"

# Off Windows, the mock cases run fully offline: a fabricated archive stands
# in for the release asset (GET_ROS2_WINDOWS_LOCAL_ASSET), so the self-test
# costs no GitHub API calls. On the native runners Clear-Mock leaves the
# variable unset and case 5 resolves the real asset, which is the point.
$script:OfflineAsset = $null
if (-not $native) {
    $fixtureZip = Join-Path $stubDir 'ros2-lyrical-fixture-windows-AMD64.zip'
    Compress-Archive -LiteralPath $PSCommandPath -DestinationPath $fixtureZip
    $fixtureDigest = (Get-FileHash -Algorithm SHA256 -LiteralPath $fixtureZip).Hash.ToLowerInvariant()
    $script:OfflineAsset = ('{0}|{1}' -f $fixtureZip, $fixtureDigest)
    $env:GET_ROS2_WINDOWS_LOCAL_ASSET = $script:OfflineAsset
}

$winroot = 'C:\gw'
Clear-Mock

# --- Cases ---------------------------------------------------------------------

# 1. Windows PowerShell 5.1 parses the installer.
$parseErrors = $null
[System.Management.Automation.Language.Parser]::ParseFile($installer, [ref]$null, [ref]$parseErrors) | Out-Null
if ($parseErrors.Count -gt 0) {
    $parseErrors | ForEach-Object { Write-Output ('  parse: ' + $_.Message) }
    Fail 'setup-windows.ps1 has parse errors on this host'
}
else {
    Pass 'setup-windows.ps1 parses on the native host'
}

# 2. -Help is consent-free and carries the UNOFFICIAL notice.
Expect-Installer @('-Help') @('UNOFFICIAL', 'WITHOUT WARRANTY', '-InstallPixi') '-Help shows usage'

# 3. Unknown distributions are rejected before any network access.
Expect-Installer @('-Distro', 'solaris', '-DryRun') @('ERROR E_DISTRO:') 'unknown distribution rejected' -Status 3

# 4. The short-root rule is enforced. The OS gate runs before the root check,
#    so on hosts the real gate refuses (windows-2022) the mock hook is needed
#    to reach the root validation at all.
$env:GET_ROS2_WINDOWS_MOCK = '1'
Expect-Installer @('-Distro', 'lyrical', '-Root', 'C:\very long installation root\ros2', '-DryRun') @('ERROR E_PATH:') 'long installation root refused' -Status 3
Clear-Mock

# 5. The real OS gate against the real host, no mock - the case the Linux
#    mock suite structurally cannot cover:
#    - on the Windows 11 codebase (>= 22000, windows-2025) the gate must
#      accept the host and resolve the real ros2/ros2 asset with its
#      published 64-hex digest over the real TLS stack;
#    - below 22000 (windows-2022 = Server 2022) the gate must refuse with
#      E_OS and name the detected build.
#    On a non-Windows self-test the gate refuses for host reasons unrelated
#    to the build number, so the case is skipped there; both CI hosts are
#    Windows and it always runs there.
$result = Run-Installer @('-Distro', 'lyrical', '-Root', $winroot, '-DryRun')
if (-not $native) {
    Write-Output '# skip: real OS gate case requires a native Windows host'
}
elseif ($build -ge 22000) {
    if ($result.Status -ne 0 -or $result.Text.Contains('ERROR E_OS:')) {
        Write-Output $result.Text
        Fail ('the OS gate refused a supported host build (exit {0})' -f $result.Status)
    }
    elseif ($result.Text -notmatch 'Release asset: ros2-lyrical-.*windows-AMD64\.zip') {
        Write-Output $result.Text
        Fail 'native run did not resolve the real lyrical release asset'
    }
    elseif ($result.Text -notmatch 'Expected SHA-256: [0-9a-f]{64}') {
        Write-Output $result.Text
        Fail 'native run reported no 64-hex digest from the GitHub API'
    }
    else {
        Pass 'OS gate accepts the host; real asset resolution and digest work'
    }
}
else {
    if ($result.Status -ne 3) {
        Write-Output $result.Text
        Fail ('unsupported host build exited {0}, expected 3' -f $result.Status)
    }
    elseif (-not $result.Text.Contains("Windows build $build was detected")) {
        Write-Output $result.Text
        Fail ("refusal does not name detected build $build")
    }
    else {
        Pass ("OS gate refuses build {0} by name" -f $build)
    }
}

# 6. Cancellation with closed stdin (the [y/N] default) makes no changes.
#    The mock hook skips the build gate so this host-independent flow also
#    runs on windows-2022; the real-gate outcome is case 5's job.
$env:GET_ROS2_WINDOWS_MOCK = '1'
Expect-Installer @('-Distro', 'lyrical', '-Root', $winroot) @('ERROR E_CANCELLED:') 'declining the prompt cancels' -Status 5 -StdinLines @()
if (Test-Path $winroot) { Fail 'cancellation created the workspace' }
Clear-Mock

# 7. Neither dry runs nor cancellation may invoke pixi.
if (Test-Path $env:GW_STUB_LOG) {
    Fail ('pixi was invoked during dry runs: ' + (Get-Content -Raw -LiteralPath $env:GW_STUB_LOG))
}
else {
    Pass 'pixi untouched during dry runs and cancellation'
}

# --- Cleanup and verdict ---------------------------------------------------------

Remove-Item -LiteralPath $stubDir -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $winroot -Recurse -Force -ErrorAction SilentlyContinue

if ($script:Failed -gt 0) {
    Write-Output ('{0} FAILED of {1} cases' -f $script:Failed, ($script:Count + $script:Failed))
    exit 1
}
Write-Output ('{0} passed' -f $script:Count)
exit 0
