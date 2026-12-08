#!/usr/bin/env bash
# Resolve SOURCE_BUILD_OS + SOURCE_BUILD_OS_VERSION (and optionally
# SOURCE_BUILD_DISTRO) into a ROS 2 distribution name, printed on stdout.
# This is the single place that knowledge lives: the check-source workflow,
# run-source-build.sh, source-cache-key.sh, and upstream-nightly-gate.sh all
# defer to it instead of matching their own colon-joined strings.
#
# The table mirrors data/platforms.toml (supported source-mode releases).
# "offered" lists the distributions that release supports; with no explicit
# SOURCE_BUILD_DISTRO the release's default is chosen. Rolling-capable
# releases default to their stable distribution; only releases whose sole
# offering is Rolling default to rolling.
#
#   ubuntu 22.04        -> humble
#   ubuntu 24.04        -> jazzy
#   ubuntu 26.04        -> lyrical or rolling (default: lyrical)
#   debian bookworm     -> jazzy
#   debian trixie       -> lyrical or rolling (default: rolling)
#   fedora 43           -> lyrical
#   fedora 44           -> lyrical or rolling (default: rolling)
#   opensuse 16.1       -> lyrical
#   opensuse tumbleweed -> lyrical or rolling (default: rolling)
#   arch arch           -> lyrical or rolling (default: rolling)
#   alpine 3.25         -> lyrical or rolling (default: rolling)
#
# An explicit SOURCE_BUILD_DISTRO outside the offered list exits 2 with a
# message on stderr, so a typo fails loudly instead of silently building the
# wrong distribution.
set -euo pipefail
os=${SOURCE_BUILD_OS:-ubuntu}
os_version=${SOURCE_BUILD_OS_VERSION:-${UBUNTU_VERSION:-}}
requested=${SOURCE_BUILD_DISTRO:-}
case "$os" in
    ubuntu)
        case "$os_version" in
            22.04) default=humble; offered='humble' ;;
            24.04) default=jazzy; offered='jazzy' ;;
            # Resolute is the first Ubuntu to carry an explicit Rolling CI job
            # (ci-ubuntu-26-04.yml runs stable and rolling side by side), so an
            # unspecified selection keeps the stable default, like every other
            # supported release.
            26.04) default=lyrical; offered='lyrical rolling' ;;
            *) echo "SOURCE_BUILD_OS_VERSION must be 22.04, 24.04, or 26.04 for Ubuntu." >&2; exit 2 ;;
        esac ;;
    debian)
        case "$os_version" in
            bookworm) default=jazzy; offered='jazzy' ;;
            trixie) default=rolling; offered='lyrical rolling' ;;
            *) echo "SOURCE_BUILD_OS_VERSION must be bookworm or trixie for Debian." >&2; exit 2 ;;
        esac ;;
    fedora)
        # Fedora's repository publishes one release series per Fedora release.
        case "$os_version" in
            43) default=lyrical; offered='lyrical' ;;
            44) default=rolling; offered='lyrical rolling' ;;
            *) echo "SOURCE_BUILD_OS_VERSION must be 43 or 44 for Fedora." >&2; exit 2 ;;
        esac ;;
    opensuse)
        case "$os_version" in
            16.1) default=lyrical; offered='lyrical' ;;
            tumbleweed) default=rolling; offered='lyrical rolling' ;;
            *) echo "SOURCE_BUILD_OS_VERSION must be tumbleweed or 16.1 for openSUSE." >&2; exit 2 ;;
        esac ;;
    arch)
        case "$os_version" in
            arch) default=rolling; offered='lyrical rolling' ;;
            *) echo "SOURCE_BUILD_OS_VERSION must be arch for Arch Linux." >&2; exit 2 ;;
        esac ;;
    alpine)
        case "$os_version" in
            3.25) default=rolling; offered='lyrical rolling' ;;
            *) echo "SOURCE_BUILD_OS_VERSION must be 3.25 for Alpine Linux." >&2; exit 2 ;;
        esac ;;
    *)
        echo "SOURCE_BUILD_OS must be ubuntu, debian, fedora, opensuse, arch, or alpine." >&2
        exit 2 ;;
esac
if [[ -n $requested ]]; then
    case " $offered " in
        *" $requested "*) ;;
        *) echo "SOURCE_BUILD_DISTRO=$requested is not offered for $os $os_version (offered: $offered)." >&2; exit 2 ;;
    esac
    distro=$requested
else
    distro=$default
fi
printf '%s\n' "$distro"