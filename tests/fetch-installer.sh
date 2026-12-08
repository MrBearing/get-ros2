#!/usr/bin/env bash
# Download a published installer. A failed download must fail the check.
set -euo pipefail
destination=${1:?Usage: fetch-installer.sh DESTINATION [SCRIPT]}
script=${2:-install.sh}
case "$script" in
    install.sh|setup-source.sh|setup-windows.ps1) ;;
    *) printf 'Unsupported script name: %s. Allowed: install.sh, setup-source.sh, setup-windows.ps1.\n' "$script" >&2; exit 2 ;;
esac
if [ "$script" = setup-windows.ps1 ]; then
    validate='ps1'
else
    validate='sh'
fi
curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
    --retry 3 --connect-timeout 15 --max-time 120 \
    --output "$destination" "https://get-ros2.com/$script"
test -s "$destination"
if [ "$validate" = sh ]; then
    head -n 1 "$destination" | grep -Fx '#!/bin/sh'
    sh -n "$destination"
else
    # PowerShell: no shebang, but every published script starts with the MIT
    # license comment; HTML error pages do not. Then parse without executing,
    # skipping the parse when pwsh is absent.
    grep -q '^#' <(head -n 1 "$destination")
    if command -v pwsh >/dev/null 2>&1; then
        # shellcheck disable=SC2016  # $_ is PowerShell's pipeline variable.
        PWSH_PARSE_TARGET=$(realpath "$destination") pwsh -NoProfile -NonInteractive -Command '
            $errors = $null
            [System.Management.Automation.Language.Parser]::ParseFile($env:PWSH_PARSE_TARGET, [ref]$null, [ref]$errors) | Out-Null
            if ($errors.Count -gt 0) { $errors | ForEach-Object { Write-Output $_.Message }; exit 1 }' >&2 || exit 2
    fi
fi
sha256sum "$destination"
