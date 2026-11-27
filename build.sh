#!/bin/sh
# Regenerate the published scripts from the fragments under lib/.
#
# install.sh and setup-source.sh are the artifacts users download, so they stay
# self-contained: no remote shell library is sourced at runtime. This script is
# the single place that defines which fragments each script is built from, in
# order. Run it after editing lib/, and run it with --check in CI to prove that
# the committed scripts match their sources.
#
# Usage:
#   sh build.sh            regenerate install.sh and setup-source.sh
#   sh build.sh --check    fail if a committed script differs from its fragments
set -u

# shellcheck disable=SC1007  # CPATH= is a command-prefix assignment, not an empty assignment.
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
LIB_DIR=$ROOT/lib
CHECK=0
if [ "${1:-}" = --check ]; then
    CHECK=1
elif [ -n "${1:-}" ]; then
    printf '[build.sh] ERROR E_ARGUMENT: Unknown argument: %s. Usage: sh build.sh [--check]\n' "$1" >&2
    exit 2
fi

# Fragment order for each generated script. Shared fragments are reused verbatim;
# OS-specific and script-specific logic lives in its own fragment.
install_fragments='header.sh
globals-install.sh
say-die.sh
usage-install.sh
parse-args-install.sh
detect-platform-install.sh
detect-ubuntu.sh
detect-rhel.sh
report-platform.sh
confirm-install.sh
privileges.sh
cleanup.sh
init-log.sh
matches.sh
diagnose.sh
run.sh
apt.sh
dnf.sh
enable-rhel-repositories.sh
setup-repository-apt.sh
setup-repository-rhel.sh
refresh-rhel-indexes.sh
verify-ros.sh
install-ros.sh
install-ros-rhel.sh
main-install.sh'

source_fragments='header.sh
globals-source.sh
say-die.sh
usage-source.sh
parse-args-source.sh
detect-platform-source.sh
detect-ubuntu-source.sh
detect-debian-source.sh
detect-fedora-source.sh
confirm-source.sh
privileges.sh
cleanup-source.sh
init-log-source.sh
matches.sh
diagnose-source.sh
run.sh
apt.sh
dnf.sh
setup-repository-source.sh
setup-repository-fedora.sh
select-user.sh
run-user.sh
prepare-source-environment.sh
next-steps.sh
main-source.sh'

# Compare two files without GNU extensions: cksum is POSIX and present on every
# supported OS, while cmp ships in diffutils and is absent from RHEL base images.
same_file() {
    [ "$(cksum < "$1")" = "$(cksum < "$2")" ]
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

assemble install.sh "$install_fragments" || exit 1
assemble setup-source.sh "$source_fragments" || exit 1
