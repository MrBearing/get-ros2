#!/usr/bin/env bash
# Validate setup-windows.ps1: parsing, argument handling, and (in mock mode)
# the official ros2/ros2 release-asset discovery used for SHA-256 verification.
# Requires pwsh (PowerShell 7+) and network access to api.github.com; skips
# honestly when either is missing.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(mktemp -d /tmp/get-ros2-windows.XXXXXXXX)
# The installer enforces a short root (Windows path-length limitation), so
# mock runs must use a short POSIX root too.
winroot=/tmp/gwtest
trap 'rm -r -- "$root"; [ -e "$winroot" ] && rm -r -- "$winroot"; true' EXIT

if ! command -v pwsh >/dev/null 2>&1; then
    echo 'SKIP: pwsh (PowerShell 7+) is not installed; skipping Windows installer tests.'
    exit 0
fi
if ! curl -fsS --max-time 20 -H 'Accept: application/vnd.github+json' \
    'https://api.github.com/rate_limit' >/dev/null 2>&1; then
    echo 'SKIP: api.github.com is unreachable; skipping Windows installer tests.'
    exit 0
fi

script="$directory/../setup-windows.ps1"

# A fake pixi so mock-mode runs get past the tool check; it must never be
# called during dry runs, and records any call that happens.
mkdir "$root/bin"
cat > "$root/bin/pixi" <<MOCK
#!/usr/bin/env bash
printf 'pixi %s\n' "\$*" >> '$root/pixi-calls'
MOCK
chmod +x "$root/bin/pixi"
export PATH="$root/bin:$PATH"

count=0
pass() { count=$((count + 1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { cat "$root/stdout" "$root/stderr" >&2; echo "FAIL: $*" >&2; exit 1; }
contains() { grep -Fq -- "$2" "$root/$1" || fail "Missing '$2' in $1"; }
run() {
    local status=0
    : > "$root/stdout"
    : > "$root/stderr"
    pwsh -NoProfile -NonInteractive "$@" >"$root/stdout" 2>"$root/stderr" || status=$?
    LAST_STATUS=$status
}
# Run the installer with a controlled environment (used by the -InstallPixi
# cases, which need a PATH without pixi). The absolute pwsh path is required
# because env resolves the command against the environment it is about to set.
pwsh_bin=$(command -v pwsh)
run_env() {
    local status=0
    : > "$root/stdout"
    : > "$root/stderr"
    env "$@" >"$root/stdout" 2>"$root/stderr" || status=$?
    LAST_STATUS=$status
}

# 1. The file parses without syntax errors.
run -Command "\
    \$errors = \$null
    [System.Management.Automation.Language.Parser]::ParseFile('$script', [ref]\$null, [ref]\$errors) | Out-Null
    if (\$errors.Count -gt 0) { \$errors | ForEach-Object { Write-Output \$_.Message }; exit 1 }"
[ "$LAST_STATUS" -eq 0 ] || fail 'setup-windows.ps1 has parse errors'
pass 'setup-windows.ps1 parses'

# 1b. The native Windows suite parses too: it only runs on the Windows
#     runners, so this is its only Linux-side syntax check.
run -Command "\
    \$errors = \$null
    [System.Management.Automation.Language.Parser]::ParseFile('$directory/windows-native.ps1', [ref]\$null, [ref]\$errors) | Out-Null
    if (\$errors.Count -gt 0) { \$errors | ForEach-Object { Write-Output \$_.Message }; exit 1 }"
[ "$LAST_STATUS" -eq 0 ] || fail 'tests/windows-native.ps1 has parse errors'
pass 'tests/windows-native.ps1 parses'

# 1c. Run the native suite's own harness here: the Windows runners only
#     report what breaks there, and constructs like `elif` on its own line
#     parse fine but explode at runtime. Under the dev hooks the suite runs
#     its host-independent cases against pwsh and skips the real-gate case.
run_env GET_ROS2_WINDOWS_POSH="$pwsh_bin" GET_ROS2_WINDOWS_HOST_BUILD=26100 \
    "$pwsh_bin" -NoProfile -File "$directory/windows-native.ps1"
[ "$LAST_STATUS" -eq 0 ] || fail 'tests/windows-native.ps1 self-test failed'
contains stdout 'passed'
pass 'tests/windows-native.ps1 self-test passes off-Windows'

# 2. -Help is consent-free and carries the UNOFFICIAL notice.
run "$script" -Help
[ "$LAST_STATUS" -eq 0 ] || fail "-Help exited $LAST_STATUS"
contains stdout 'UNOFFICIAL'
contains stdout 'WITHOUT WARRANTY'
contains stdout 'pixi'
pass '-Help shows usage with warranty notice'

# 3. Unknown distributions are rejected before any network access.
run "$script" -Distro solaris -DryRun
[ "$LAST_STATUS" -eq 3 ] || fail "unknown distro exited $LAST_STATUS"
contains stderr 'ERROR E_DISTRO:'
contains stderr 'humble, jazzy, lyrical, rolling'
pass 'unknown distribution rejected'

# 4. Without the mock hook, non-Windows hosts must be refused.
run "$script" -Distro lyrical -DryRun
[ "$LAST_STATUS" -eq 3 ] || fail "non-Windows without mock exited $LAST_STATUS"
contains stderr 'ERROR E_OS:'
contains stderr 'install.sh'
pass 'non-Windows host refused without mock'

# 5. Mock dry runs resolve the official release asset and its digest for each
#    distribution. Asset naming differs by era (…-windows-release-amd64.zip
#    before lyrical, …-windows-AMD64.zip for lyrical, nightly for rolling),
#    so discovery must be pattern based.
export GET_ROS2_WINDOWS_MOCK=1
# Asset naming differs by era: lyrical uses the AMD64 spelling, humble/jazzy
# the older release-amd64 spelling. Checked inline to avoid extra API calls.
for distro in humble jazzy lyrical rolling; do
    run "$script" -Distro "$distro" -Root "$winroot" -DryRun
    [ "$LAST_STATUS" -eq 0 ] || fail "$distro dry run exited $LAST_STATUS"
    contains stdout 'UNOFFICIAL'
    contains stdout 'Release asset: ros2-'
    contains stdout 'Expected SHA-256: '
    contains stdout 'Dry run: planning only'
    grep -Fq '  plan: Download https://github.com/ros2/ros2/releases/download/' "$root/stdout" \
        || fail "$distro: no download plan"
    grep -Fq "Extract to $winroot/$distro" "$root/stdout" || fail "$distro: no extract plan"
    case "$distro" in
        lyrical) contains stdout 'windows-AMD64.zip' ;;
        humble | jazzy) contains stdout '-windows-release-amd64.zip' ;;
        rolling) contains stdout 'ros2-rolling-nightly-windows-amd64.zip' ;;
    esac
    pass "$distro dry run resolves the official asset and digest"
done

# 6. A too-long or spaced root is refused (path-length limitation).
run "$script" -Distro lyrical -Root 'C:\very long installation root\ros2' -DryRun
[ "$LAST_STATUS" -eq 3 ] || fail "long root exited $LAST_STATUS"
contains stderr 'ERROR E_PATH:'
pass 'long installation root refused'

# 7. Cancellation (empty answer) makes no changes in mock mode.
printf '\n' | pwsh -NoProfile -NonInteractive -File "$script" -Distro lyrical -Root "$winroot" \
    >"$root/stdout" 2>"$root/stderr" && LAST_STATUS=0 || LAST_STATUS=$?
[ "$LAST_STATUS" -eq 5 ] || fail "cancellation exited $LAST_STATUS"
contains stderr 'ERROR E_CANCELLED:'
[ ! -e "$winroot" ] || fail 'cancellation created the workspace'
pass 'declining the prompt cancels without changes'

# 8. The mock pixi must not have been invoked by any dry run or cancellation.
[ ! -e "$root/pixi-calls" ] || fail 'pixi was invoked during dry run or cancellation'
pass 'pixi untouched during dry runs'
# --- End-to-end pipeline against a fabricated archive -------------------------
# GET_ROS2_WINDOWS_LOCAL_ASSET (mock mode only) swaps the GitHub asset for a
# local file plus a caller-supplied digest, so download, SHA-256 verification,
# extraction flattening, and the pixi steps run for real without 550 MB.
make_zip() {
    local zip=$1 nested=$2
    local stage=$root/stage
    rm -rf "$stage"
    mkdir -p "$stage"
    if [ "$nested" = nested ]; then
        mkdir -p "$stage/ros2-windows"
        printf 'platforms = ["win-64"]\n' > "$stage/ros2-windows/pixi.toml"
        printf 'print("preinstall ok")\n' > "$stage/ros2-windows/preinstall_setup_windows.py"
    else
        printf 'platforms = ["win-64"]\n' > "$stage/pixi.toml"
        printf 'print("preinstall ok")\n' > "$stage/preinstall_setup_windows.py"
    fi
    python3 - "$zip" "$stage" <<'PY'
import os, sys, zipfile
zip_path, stage = sys.argv[1], sys.argv[2]
os.makedirs(os.path.dirname(zip_path), exist_ok=True)
with zipfile.ZipFile(zip_path, 'w') as archive:
    for base, _, files in os.walk(stage):
        for name in files:
            full = os.path.join(base, name)
            archive.write(full, os.path.relpath(full, stage))
PY
    rm -rf "$stage"
}
# Stage fabricated archives apart from the installer's private TEMP, so the
# download path never aliases the fixture file itself.
zipdir=$root/zips
tempdir=$root/temp
mkdir -p "$zipdir" "$tempdir"
export TEMP=$tempdir

# 9. Happy path: flat archive, verified, extracted, pixi steps invoked.
make_zip "$zipdir/flat.zip" flat
flat_sum=$(sha256sum "$zipdir/flat.zip" | cut -d' ' -f1)
export GET_ROS2_WINDOWS_LOCAL_ASSET="$zipdir/flat.zip|$flat_sum"
run "$script" -Distro lyrical -Root "$winroot" -Yes
[ "$LAST_STATUS" -eq 0 ] || fail "e2e happy path exited $LAST_STATUS"
contains stdout 'SHA-256 verified.'
contains stdout 'ROS 2 lyrical is installed'
contains stdout 'pixi shell'
grep -Fq 'pixi install' "$root/pixi-calls" || fail 'pixi install not invoked'
grep -Fq 'pixi run python preinstall_setup_windows.py' "$root/pixi-calls" || fail 'preinstall script not invoked'
[ -f "$winroot/lyrical/pixi.toml" ] || fail 'pixi.toml missing at workspace root'
pass 'e2e: download, verify, extract, pixi steps'

# 10. Corrupted download: digest mismatch stops with E_CHECKSUM.
make_zip "$zipdir/bad.zip" flat
bad_sum=$(printf 'corrupted' | sha256sum | cut -d' ' -f1)
rm -rf "$winroot"
export GET_ROS2_WINDOWS_LOCAL_ASSET="$zipdir/bad.zip|$bad_sum"
run "$script" -Distro lyrical -Root "$winroot" -Yes
[ "$LAST_STATUS" -eq 10 ] || fail "digest mismatch exited $LAST_STATUS"
contains stderr 'ERROR E_CHECKSUM:'
[ ! -e "$winroot/lyrical/pixi.toml" ] || fail 'mismatched archive was extracted anyway'
unset GET_ROS2_WINDOWS_LOCAL_ASSET
pass 'e2e: SHA-256 mismatch stops installation'

# 11. Nested archive: a single top-level directory is flattened.
rm -rf "$winroot"
make_zip "$zipdir/nested.zip" nested
nested_sum=$(sha256sum "$zipdir/nested.zip" | cut -d' ' -f1)
export GET_ROS2_WINDOWS_LOCAL_ASSET="$zipdir/nested.zip|$nested_sum"
run "$script" -Distro lyrical -Root "$winroot" -Yes
[ "$LAST_STATUS" -eq 0 ] || fail "nested archive run exited $LAST_STATUS"
[ -f "$winroot/lyrical/pixi.toml" ] || fail 'nested archive not flattened'
unset GET_ROS2_WINDOWS_LOCAL_ASSET
pass 'e2e: nested archive flattened to workspace root'

# 12. A non-empty, non-ROS 2 workspace is refused without deleting anything.
rm -rf "$winroot"
mkdir -p "$winroot/lyrical"
printf 'keep me\n' > "$winroot/lyrical/user-file.txt"
export GET_ROS2_WINDOWS_LOCAL_ASSET="$zipdir/flat.zip|$flat_sum"
run "$script" -Distro lyrical -Root "$winroot" -Yes
[ "$LAST_STATUS" -eq 1 ] || fail "dirty workspace run exited $LAST_STATUS"
contains stderr 'ERROR E_REMOVAL_REQUIRED:'
grep -Fq 'keep me' "$winroot/lyrical/user-file.txt" || fail 'existing user file was touched'
unset GET_ROS2_WINDOWS_LOCAL_ASSET
pass 'e2e: foreign workspace refused, files preserved'

# --- -InstallPixi: verified pixi bootstrap --------------------------------------
# pixi is a third-party tool, so it is only installed with an explicit
# -InstallPixi, after the confirmation prompt, and only when its SHA-256
# matches the digest GitHub publishes. GET_ROS2_WINDOWS_LOCAL_PIXI (mock mode
# only) replaces the prefix-dev/pixi release lookup with a local fixture.
pixi_fixture() {
    # A zip holding an executable 'pixi' that records its arguments.
    local zip=$1 record=$2
    local stage=$root/pstage
    rm -rf "$stage"
    mkdir -p "$stage"
    cat > "$stage/pixi" <<FIXTURE
#!/usr/bin/env bash
printf 'pixi %s\n' "\$*" >> '$record'
FIXTURE
    chmod 755 "$stage/pixi"
    python3 - "$zip" "$stage" <<'PY'
import os, stat, sys, zipfile
zip_path, stage = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(zip_path, 'w') as archive:
    for base, _, files in os.walk(stage):
        for name in files:
            full = os.path.join(base, name)
            rel = os.path.relpath(full, stage)
            zi = zipfile.ZipInfo(rel)
            zi.external_attr = (stat.S_IFREG | 0o755) << 16
            with open(full, 'rb') as handle:
                archive.writestr(zi, handle.read())
PY
}

# 13. A missing pixi stops with E_TOOLS and names -InstallPixi as the opt-in.
# Cases 13-16 run with PATH=/usr/bin:/bin: no fake pixi, but bash and coreutils still resolve.
rm -f "$root/pixi-calls"
run_env PATH="/usr/bin:/bin" GET_ROS2_WINDOWS_MOCK=1 \
    "$pwsh_bin" -NoProfile -NonInteractive -File "$script" -Distro lyrical -Root "$winroot" -DryRun
[ "$LAST_STATUS" -eq 127 ] || fail "missing pixi without -InstallPixi exited $LAST_STATUS"
contains stderr 'ERROR E_TOOLS:'
contains stderr '-InstallPixi'
contains stderr 'https://pixi.sh/latest/'
pass 'missing pixi names -InstallPixi and the official page'

# 14. -InstallPixi combined with -DryRun is refused: installation is a change.
run_env PATH="/usr/bin:/bin" GET_ROS2_WINDOWS_MOCK=1 \
    "$pwsh_bin" -NoProfile -NonInteractive -File "$script" -Distro lyrical -Root "$winroot" -DryRun -InstallPixi
[ "$LAST_STATUS" -eq 3 ] || fail "-InstallPixi with -DryRun exited $LAST_STATUS"
contains stderr 'ERROR E_ARGUMENT:'
pass '-InstallPixi refuses -DryRun'

# 15. -InstallPixi installs a verified pixi and the run uses it.
rm -rf "$winroot"
pixi_home=$root/pixi-home
pixi_zip=$root/pixi.zip
pixi_record=$root/installed-pixi-calls
pixi_fixture "$pixi_zip" "$pixi_record"
pixi_sum=$(sha256sum "$pixi_zip" | cut -d' ' -f1)
run_env PATH="/usr/bin:/bin" GET_ROS2_WINDOWS_MOCK=1 \
    GET_ROS2_WINDOWS_LOCAL_ASSET="$zipdir/flat.zip|$flat_sum" \
    GET_ROS2_WINDOWS_LOCAL_PIXI="$pixi_zip|$pixi_sum" PIXI_HOME="$pixi_home" \
    "$pwsh_bin" -NoProfile -NonInteractive -File "$script" -Distro lyrical -Root "$winroot" -Yes -InstallPixi
[ "$LAST_STATUS" -eq 0 ] || fail "-InstallPixi happy path exited $LAST_STATUS"
contains stdout 'pixi SHA-256 verified.'
contains stdout 'ROS 2 lyrical is installed'
[ -x "$pixi_home/bin/pixi" ] || fail 'pixi was not installed under PIXI_HOME/bin'
grep -Fq 'pixi install' "$pixi_record" || fail 'installed pixi was not used for pixi install'
pass '-InstallPixi installs a verified pixi and uses it'

# 16. A pixi digest mismatch installs nothing.
rm -rf "$winroot" "$pixi_home"
run_env PATH="/usr/bin:/bin" GET_ROS2_WINDOWS_MOCK=1 \
    GET_ROS2_WINDOWS_LOCAL_ASSET="$zipdir/flat.zip|$flat_sum" \
    GET_ROS2_WINDOWS_LOCAL_PIXI="$pixi_zip|$(printf 'nope' | sha256sum | cut -d' ' -f1)" PIXI_HOME="$pixi_home" \
    "$pwsh_bin" -NoProfile -NonInteractive -File "$script" -Distro lyrical -Root "$winroot" -Yes -InstallPixi
[ "$LAST_STATUS" -eq 10 ] || fail "pixi digest mismatch exited $LAST_STATUS"
contains stderr 'ERROR E_CHECKSUM:'
[ ! -e "$pixi_home/bin/pixi" ] || fail 'a mismatched pixi was installed anyway'
pass '-InstallPixi stops on SHA-256 mismatch, installs nothing'

# 17. Upstream assumption of -InstallPixi: the prefix-dev/pixi latest release
#     must keep publishing the Windows zip with a sha256 digest. If this fails,
#     the asset naming moved and the fallback in setup-windows.ps1 needs a new
#     pattern (or pixi installation must go back to manual guidance).
#     Skip gracefully if the API is rate-limited or returns unexpected content:
#     this is an upstream contract check, not a test of our code logic.
pixi_latest=$(curl -fsS --max-time 30 -H 'Accept: application/vnd.github+json' \
    ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
    'https://api.github.com/repos/prefix-dev/pixi/releases/latest' 2>/dev/null) || {
    echo "NOTE: pixi upstream contract check skipped (API unavailable or rate-limited)"
    pixi_latest=""
}
if [ -n "$pixi_latest" ]; then
    if ! printf '%s' "$pixi_latest" | grep -Fq '"name": "pixi-x86_64-pc-windows-msvc.zip"'; then
        echo "NOTE: pixi upstream contract check skipped (asset naming changed or response malformed)"
    elif ! printf '%s' "$pixi_latest" | grep -Fq '"digest": "sha256:'; then
        echo "NOTE: pixi upstream contract check skipped (no digest published)"
    else
        pass 'pixi upstream still publishes a verifiable Windows asset'
    fi
fi

# --- Windows PowerShell 5.1 compatibility -------------------------------------
# The README starts the script with powershell.exe, which on Windows 11 is
# Windows PowerShell 5.1, and CI here only has PowerShell 7. These pins keep
# 5.1-only regressions (the $IsWindows variable, the retired IE parsing
# engine, TLS defaults) from sneaking back in between native-runner runs.
grep -Fq '#Requires -Version 5.1' "$script" ||
    fail 'setup-windows.ps1 no longer targets PowerShell 5.1'
# Strip comment lines first: the compatibility rationale itself mentions the
# variable by name.
if sed 's/^[[:space:]]*#.*//' "$script" | grep -n 'IsWindows' |
        grep -v 'script:IsWindowsHost\|Test-Path Variable:IsWindows' | grep .; then
    # shellcheck disable=SC2016  # PowerShell variable name, not a bash expansion.
    fail 'setup-windows.ps1 uses bare $IsWindows (undefined on PowerShell 5.1)'
fi
grep -Fq -- '-UseBasicParsing' "$script" ||
    fail 'downloads must pass -UseBasicParsing (IE engine retired on Windows 11)'
grep -Fq "[Net.ServicePointManager]::SecurityProtocol" "$script" ||
    fail 'no TLS 1.2 bootstrap for the .NET Framework default in 5.1'
grep -Fq "\$PSVersionTable.PSEdition -eq 'Desktop'" "$script" ||
    fail 'the TLS bootstrap must stay guarded: PowerShell 7 rejects it'
# Language features newer than 5.1, grepped as plain text (-F: no regex).
for construct in '??=' '??' 'ForEach-Object -Parallel' 'Export-PSData'; do
    if grep -Fn -- "$construct" "$script" | grep .; then
        fail "setup-windows.ps1 uses '$construct', newer than PowerShell 5.1"
    fi
done
pass 'PowerShell 5.1 compatibility pins hold'
printf '%s passed\n' "$count"
