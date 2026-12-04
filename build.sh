#!/bin/sh
# Regenerate the published scripts from the fragments under lib/.
#
# install.sh and setup-source.sh are the artifacts users download, so they stay
# self-contained: no remote shell library is sourced at runtime, and nothing is
# parsed on the target machine. This script is the single place that defines
# which fragments each script is built from, in order.
#
# The OS support tables live in data/*.toml, which humans edit, and
# tools/generate_tables.py turns them into the shell tables under lib/generated/.
# Generation is offline work: the published scripts already contain the result.
# That is why "sh build.sh --check" needs no interpreter and keeps running inside
# the target OS containers, whose base images ship no python3.
#
# Nothing under lib/generated/, and neither install.sh nor setup-source.sh, is
# committed: they are outputs, regenerated from data/ and lib/ by "sh build.sh".
# CI generates them on the runner host, which has python3, before the target OS
# containers verify them read-only.
#
# Usage:
#   sh build.sh            regenerate the tables, install.sh and setup-source.sh
#   sh build.sh --check    fail if a generated file differs from its sources
#
# --check needs the files that "sh build.sh" produces, so generate first. It
# verifies the scripts against the fragments and the tables against the generator
# banner; the data-to-table byte gate runs in tests/build-scripts.sh, where
# python3 is available.
set -u

# shellcheck disable=SC1007  # CPATH= is a command-prefix assignment, not an empty assignment.
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
LIB_DIR=$ROOT/lib
TOOLS_DIR=$ROOT/tools
GEN_DIR=$LIB_DIR/generated
CHECK=0
if [ "${1:-}" = --check ]; then
    CHECK=1
elif [ -n "${1:-}" ]; then
    printf '[build.sh] ERROR E_ARGUMENT: Unknown argument: %s. Usage: sh build.sh [--check]\n' "$1" >&2
    exit 2
fi

# Fragment order for each generated script. Shared fragments are reused verbatim;
# OS-specific and script-specific logic lives in its own fragment.
#
# The directories group the fragments by role, not by build order: core/ is the
# shared shell toolkit, bootstrap/ is everything needed to reach a working ROS 2
# repository, features/ is what installs and verifies ROS 2 itself, and pkgmgr/
# holds the package-manager-specific fragments, one directory per manager (apt,
# dnf, zypper, pacman, apk): the install wrapper plus the repository bootstrap
# that manager needs. Adding a new OS therefore means adding one pkgmgr/ directory
# and a detect fragment, not editing the shared toolkit. The order below is what
# the published script runs in, and stays fixed so the output is reproducible.
install_fragments='core/header.sh
features/globals-install.sh
generated/platform-table.sh
generated/bootstrap-table.sh
generated/distro-table.sh
generated/profile-table.sh
core/say-die.sh
bootstrap/usage-install.sh
bootstrap/parse-args-install.sh
bootstrap/detect-platform-install.sh
bootstrap/detect-ubuntu.sh
bootstrap/detect-rhel.sh
bootstrap/report-platform.sh
bootstrap/preflight.sh
bootstrap/confirm-install.sh
core/privileges.sh
core/cleanup.sh
core/init-log.sh
core/matches.sh
core/diagnose.sh
core/run.sh
pkgmgr/apt/apt.sh
pkgmgr/dnf/dnf.sh
pkgmgr/dnf/enable-repositories.sh
pkgmgr/apt/repository-install.sh
pkgmgr/dnf/repository-install.sh
pkgmgr/dnf/refresh-indexes.sh
features/verify-ros.sh
features/install-ros.sh
features/install-ros-rhel.sh
features/main-install.sh'

source_fragments='core/header.sh
features/globals-source.sh
generated/platform-table.sh
generated/bootstrap-table.sh
generated/distro-table.sh
core/say-die.sh
bootstrap/usage-source.sh
bootstrap/parse-args-source.sh
bootstrap/detect-platform-source.sh
bootstrap/detect-ubuntu-source.sh
bootstrap/detect-debian-source.sh
bootstrap/detect-fedora-source.sh
bootstrap/detect-opensuse-source.sh
bootstrap/detect-arch-source.sh
bootstrap/detect-alpine-source.sh
bootstrap/detect-freebsd-source.sh
bootstrap/confirm-source.sh
core/privileges.sh
core/cleanup-source.sh
core/init-log-source.sh
core/matches.sh
core/diagnose-source.sh
core/run.sh
pkgmgr/apt/apt.sh
pkgmgr/dnf/dnf.sh
pkgmgr/zypper/zypper.sh
pkgmgr/pacman/pacman.sh
pkgmgr/apk/apk.sh
pkgmgr/pkg/pkg.sh
pkgmgr/apt/repository-source.sh
pkgmgr/dnf/repository-source.sh
bootstrap/select-user.sh
bootstrap/run-user.sh
bootstrap/report-rosdep-coverage-source.sh
bootstrap/prepare-source-environment.sh
features/next-steps.sh
features/main-source.sh'

# Compare two files without GNU extensions: cksum is POSIX and present on every
# supported OS, while cmp ships in diffutils and is absent from RHEL base images.
same_file() {
    [ "$(cksum < "$1")" = "$(cksum < "$2")" ]
}

# The generated tables are not committed, so a target OS container verifies the
# files that CI generated on the runner host. The banner is the container-safe
# part of that check: it proves the file is generator output and not a hand edit.
# The byte-for-byte comparison against data/ lives in tests/build-scripts.sh.
generated_files() {
    printf '%s\n' platform-table.sh bootstrap-table.sh distro-table.sh profile-table.sh
}

check_generated() {
    for NAME in $(generated_files); do
        if [ ! -f "$GEN_DIR/$NAME" ]; then
            printf '[build.sh] ERROR E_STALE: lib/generated/%s is missing. Generate it first: sh build.sh\n' "$NAME" >&2
            return 1
        fi
        if ! head -n 1 "$GEN_DIR/$NAME" | grep -q '^# Generated by build.sh from data/'; then
            printf '[build.sh] ERROR E_STALE: lib/generated/%s is not generator output. Run: sh build.sh\n' "$NAME" >&2
            return 1
        fi
        printf '[build.sh] lib/generated/%s is generator output\n' "$NAME"
    done
    return 0
}

# Regenerating the tables needs python3 3.11+ for tomllib. That is a development
# and CI dependency only: the published scripts contain the result, so --check
# never runs it and target OS containers stay parser-free.
generate_tables() {
    GENERATOR=''
    for CANDIDATE in python3 python; do
        if command -v "$CANDIDATE" >/dev/null 2>&1; then
            GENERATOR=$CANDIDATE
            break
        fi
    done
    [ -n "$GENERATOR" ] || {
        printf '[build.sh] ERROR E_TOOLCHAIN: python3 is required to regenerate the tables from data/. Install it, or run "sh build.sh --check" to verify the committed files.\n' >&2
        return 1
    }
    [ -f "$TOOLS_DIR/generate_tables.py" ] || {
        printf '[build.sh] ERROR E_TOOLCHAIN: Missing generator: tools/generate_tables.py\n' >&2
        return 1
    }
    "$GENERATOR" "$TOOLS_DIR/generate_tables.py" || return 1
}

assemble() {
    OUTPUT=$1
    FRAGMENTS=$2
    TMP=$(mktemp "${TMPDIR:-/tmp}/get-ros2-build.XXXXXXXX") || return 1
    for FRAGMENT in $(printf '%s\n' "$FRAGMENTS"); do
        [ -n "$FRAGMENT" ] || continue
        if [ ! -f "$LIB_DIR/$FRAGMENT" ]; then
            printf '[build.sh] ERROR E_FRAGMENT: Missing fragment: lib/%s\n' "$FRAGMENT" >&2
            rm -f "$TMP"
            return 1
        fi
        cat "$LIB_DIR/$FRAGMENT" >> "$TMP" || {
            rm -f "$TMP"
            return 1
        }
    done
    [ -s "$TMP" ] || {
        rm -f "$TMP"
        return 1
    }
    if [ "$CHECK" -eq 1 ]; then
        if [ ! -f "$ROOT/$OUTPUT" ]; then
            printf '[build.sh] ERROR E_STALE: %s is missing. Generate it first: sh build.sh\n' "$OUTPUT" >&2
            rm -f "$TMP"
            return 1
        fi
        if ! same_file "$TMP" "$ROOT/$OUTPUT"; then
            printf '[build.sh] ERROR E_STALE: %s does not match the fragments in lib/. Run: sh build.sh\n' "$OUTPUT" >&2
            rm -f "$TMP"
            return 1
        fi
        printf '[build.sh] %s matches lib/\n' "$OUTPUT"
        rm -f "$TMP"
        return 0
    fi
    cat "$TMP" > "$ROOT/$OUTPUT"
    chmod 755 "$ROOT/$OUTPUT"
    rm -f "$TMP"
    printf '[build.sh] Generated %s\n' "$OUTPUT"
}

if [ "$CHECK" -eq 1 ]; then
    check_generated || exit 1
else
    generate_tables || exit 1
    printf '[build.sh] Generated lib/generated/ from data/\n'
fi

assemble install.sh "$install_fragments" || exit 1
assemble setup-source.sh "$source_fragments" || exit 1
