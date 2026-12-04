#!/usr/bin/env bash
# .github/workflows/check-alpine.yml parks the Alpine source-build job because
# rosdep cannot resolve the demo dependency closure there: ros/rosdistro lists no
# `alpine:` entry for the keys below even though apk ships equivalents for most
# of them. Fixing that means upstream pull requests adding alpine entries (the
# usual rosdep key PR flow), and the moment every key resolves is the moment the
# parked job should be restored.
#
# This scheduled guard re-reads both rosdep databases and lists per key whether
# an alpine entry exists, so the weekly log doubles as progress tracking for the
# upstream pull requests. While any key is missing it passes; once all resolve
# it fails with the instruction to re-enable the job, because a green check
# would otherwise hide the reason for the parking forever.
#
# Needs curl. Test-only: ALPINE_ROSDEP_DIR reads the two YAML files from a
# directory instead of the network (used by the failure-branch fixtures).
set -euo pipefail
count=0
pass() { count=$((count + 1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { printf 'not ok - %s\n' "$*" >&2; exit 1; }

if [ -z "${ALPINE_ROSDEP_DIR:-}" ] && ! command -v curl >/dev/null 2>&1; then
    printf 'ok %s - Alpine rosdep coverage (skipped: needs curl)\n' "$((count + 1))"
    exit 0
fi

# The demo dependency closure keys without an alpine entry (2026-12-04).
# Keep in sync with the comment in .github/workflows/check-alpine.yml.
keys="python3-flake8-quotes python3-osrf-pycommon python3-pytest-timeout
python3-typing-extensions python3-types-pyyaml clang liblttng-ust-dev
pybind11-dev acl benchmark nlohmann-json-dev"

work=$(mktemp -d /tmp/get-ros2-alpine-keys.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT

for name in base.yaml python.yaml; do
    if [ -n "${ALPINE_ROSDEP_DIR:-}" ]; then
        cp "${ALPINE_ROSDEP_DIR}/${name}" "$work/${name}"
    else
        curl --silent --show-error --fail --location --retry 2 --retry-all-errors \
            --proto '=https' --tlsv1.2 --connect-timeout 15 --max-time 120 \
            --output "$work/${name}" \
            "https://raw.githubusercontent.com/ros/rosdistro/master/rosdep/${name}" || {
            code=$?
            if [ "$code" = 60 ] || [ "$code" = 35 ]; then
                printf 'ok %s - Alpine rosdep coverage (skipped: TLS interception, curl exit %s)\n' \
                    "$((count + 1))" "$code"
                exit 0
            fi
            fail "unable to fetch rosdep/${name}: curl exit $code"
        }
    fi
done

# A rosdep key line sits at column 0 ("clang:"); its OS entries are indented
# two spaces. A key resolves on Alpine when its block holds an alpine: line.
alpine_resolved() {
    awk -v key="$1" '
        FNR == 1 { inblock = 0 }
        /^[^ ]/ { inblock = ($0 == key ":") }
        inblock && $0 ~ /^  alpine:/ { found = 1 }
        END { exit !found }
    ' "$work/base.yaml" "$work/python.yaml"
}

total=0
missing_count=0
missing=""
for key in $keys; do
    total=$((total + 1))
    if alpine_resolved "$key"; then
        pass "rosdep resolves $key for Alpine"
    else
        missing_count=$((missing_count + 1))
        missing="${missing:+$missing }$key"
    fi
done

if [ "$missing_count" -gt 0 ]; then
    printf '# note: %s of %s demo closure keys still lack an alpine entry: %s\n' \
        "$missing_count" "$total" "$missing"
    pass "Alpine rosdep coverage still incomplete (source-build job stays parked)"
    printf '# ok - %s checks\n' "$count"
    exit 0
fi

fail "every demo closure key now resolves for Alpine: restore the source-build job in .github/workflows/check-alpine.yml and re-add the source_profile inputs to .github/workflows/ci-alpine.yml"
