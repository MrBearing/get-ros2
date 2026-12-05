#!/usr/bin/env bash
# Execute the README and landing page commands with real hashes and mocked downloads.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
sandbox=$(mktemp -d /tmp/get-ros2-download-tests.XXXXXXXX)
trap 'rm -r -- "$sandbox"' EXIT
mkdir "$sandbox/bin" "$sandbox/original" "$sandbox/downloads"
export TEST_SANDBOX=$sandbox TEST_EXECUTED=$sandbox/executed
# Alpine Linux ships mktemp as /bin/mktemp, so resolve the absolute path here.
TEST_MKTEMP=$(command -v mktemp)
export TEST_MKTEMP
cat > "$sandbox/original/install.sh" <<'INSTALLER'
#!/bin/sh
printf 'executed\n' >> "$TEST_EXECUTED"
INSTALLER
cp "$sandbox/original/install.sh" "$sandbox/original/setup-source.sh"
cp "$sandbox/original/install.sh" "$sandbox/original/setup-windows.ps1"
for script in install.sh setup-source.sh setup-windows.ps1; do
    (cd "$sandbox/original" && sha256sum "$script" > "$script.sha256")
done
cat > "$sandbox/bin/powershell.exe" <<'MOCK'
#!/bin/sh
# Stand-in for Windows PowerShell: record the execution instead of parsing.
printf 'executed\n' >> "$TEST_EXECUTED"
MOCK
cat > "$sandbox/bin/mktemp" <<'MOCK'
#!/bin/sh
[ "$SCENARIO" != directory_failure ] || exit 1
exec "$TEST_MKTEMP" -d "$TEST_SANDBOX/downloads/run space.XXXXXXXX"
MOCK
cat > "$sandbox/bin/curl" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ $1 == -fsSL && $2 == --proto && $3 == '=https' && $4 == --proto-redir && $5 == '=https' ]] || exit 99
url=$6
[[ $7 == -o ]] || exit 99
destination=$8
case "$SOURCE" in
    pages|site|source-pages|windows-pages) prefix=https://get-ros2.com ;;
    release|source-release|windows-release) prefix=https://github.com/MrBearing/get-ros2/releases/download/v1.2.3 ;;
    *) exit 99 ;;
esac
[[ $url == "$prefix/$destination" ]] || exit 99
if [[ $destination == "$SCRIPT_NAME" ]]; then
    [[ $SCENARIO != installer_download_failure ]] || exit 22
    cp "$TEST_SANDBOX/original/$SCRIPT_NAME" "$destination"
    if [[ $SCENARIO == altered_installer ]]; then printf '# altered\n' >> "$destination"; fi
    if [[ $SCENARIO == truncated_installer ]]; then head -c 20 "$TEST_SANDBOX/original/$SCRIPT_NAME" > "$destination"; fi
elif [[ $destination == "$SCRIPT_NAME.sha256" ]]; then
    [[ $SCENARIO != checksum_download_failure ]] || exit 22
    cp "$TEST_SANDBOX/original/$SCRIPT_NAME.sha256" "$destination"
    case "$SCENARIO" in
        mismatched_checksum) printf '%064d  %s\n' 0 "$SCRIPT_NAME" > "$destination" ;;
        invalid_checksum) printf '<html>Not found</html>\n' > "$destination" ;;
        empty_checksum) : > "$destination" ;;
    esac
else
    exit 99
fi
MOCK
chmod +x "$sandbox/bin/"*
count=0
for source in pages release site source-pages source-release windows-pages windows-release; do
    script=install.sh
    document=$directory/../README.md
    name=$source
    if [[ $source == source-* ]]; then
        script=setup-source.sh
    fi
    if [[ $source == windows-* ]]; then
        script=setup-windows.ps1
    fi
    if [[ $source == site ]]; then
        # Decode the HTML text shown and copied by the page without changing its shell code.
        sed -n '/<pre><code id="verify-command">/,/<\/code><\/pre>/p' "$directory/../index.html" |
            sed -e 's|.*<code id="verify-command">||' \
                -e 's|</code></pre>.*||' \
                -e 's|\&amp;|\&|g' > "$sandbox/verify.sh"
        cmp "$sandbox/pages.sh" "$sandbox/verify.sh"
    else
        # Read the actual README command, replacing only the documented tag placeholder.
        awk -v name="$name" '
            $0 == "<!-- BEGIN verify-" name " -->" {inside=1; next}
            $0 == "<!-- END verify-" name " -->" {exit}
            inside && $0 !~ /^```/ {print}
        ' "$document" | sed 's/vX.Y.Z/v1.2.3/g' > "$sandbox/verify.sh"
    fi
    if [[ $source == pages ]]; then cp "$sandbox/verify.sh" "$sandbox/pages.sh"; fi
    [[ -s "$sandbox/verify.sh" ]]
    # /bin/dash is absent from RHEL-family images, so test it only when installed.
    shells=(/bin/bash)
    [[ -x /bin/dash ]] && shells=(/bin/dash /bin/bash)
    for shell in "${shells[@]}"; do
        for scenario in valid altered_installer truncated_installer mismatched_checksum invalid_checksum empty_checksum installer_download_failure checksum_download_failure directory_failure; do
            : > "$TEST_EXECUTED"
            status=0
            env PATH="$sandbox/bin:$PATH" SOURCE="$source" SCRIPT_NAME="$script" SCENARIO="$scenario" \
                "$shell" "$sandbox/verify.sh" > "$sandbox/stdout" 2> "$sandbox/stderr" || status=$?
            case "$scenario" in
                valid) expected=0 ;;
                *_download_failure) expected=22 ;;
                *) expected=1 ;;
            esac
            if [[ $status != "$expected" ]]; then
                cat "$sandbox/stdout" "$sandbox/stderr" >&2
                printf 'FAIL %s / %s / %s: expected exit %s, got %s\n' "$source" "$shell" "$scenario" "$expected" "$status" >&2
                exit 1
            fi
            if [[ $scenario == valid ]]; then
                [[ $(wc -l < "$TEST_EXECUTED") -eq 1 ]]
                grep -Fxq "$script: OK" "$sandbox/stdout"
            else
                [[ ! -s "$TEST_EXECUTED" ]] || { echo 'Installer ran after failed verification' >&2; exit 1; }
            fi
            count=$((count + 1))
            printf 'ok %s - documented verification: %s / %s / %s\n' "$count" "$source" "$shell" "$scenario"
        done
    done
done
printf 'Passed %s documented download verification cases\n' "$count"
