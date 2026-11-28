#!/usr/bin/env bash
# Package-tool replacements for isolated regression tests only.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=/dev/null
source "$root/config"
name=${0##*/}
{
    printf '%s' "$name"
    printf ' %s' "$@"
    printf '\n'
} >> "$root/calls"
if [[ "$name" == "$MOCK_FAIL" && "$*" == *"$MOCK_CONTAINS"* ]]; then
    echo 'Connection timed out' >&2
    exit 28
fi
case "$name" in
    uname)
        case " $* " in
            *' -m '*) echo "$MOCK_ARCH_RHEL" ;;
            *) echo "$MOCK_KERNEL" ;;
        esac ;;
    id) echo "$MOCK_UID" ;;
    sudo)
        if [[ "$MOCK_SUDO_DENIED" == 1 ]]; then echo 'sudo: a password is required' >&2; exit 1; fi
        if [[ " $* " != *' -v '* ]]; then shift; exec "$@"; fi ;;
    dpkg) if [[ "$*" == --print-architecture ]]; then echo "$MOCK_ARCH"; fi ;;
    dpkg-query)
        [[ "$MOCK_EXISTING_SOURCE" == 1 ]] || exit 1
        echo installed ;;
    curl)
        while [[ "$1" != --output ]]; do shift; done
        if [[ "$MOCK_BAD_CHECKSUM" == 1 ]]; then
            echo corrupt > "$2"
        else
            printf 'test repository package\n' > "$2"
        fi ;;
    apt-get)
        [[ "$LC_ALL" == C && "$DEBIAN_FRONTEND" == noninteractive ]]
        [[ -z $(cat) ]] || { echo 'APT consumed installer input' >&2; exit 97; }
        if [[ " $* " == *' update '* ]]; then [[ "$*" == *APT::Update::Error-Mode=any* ]]; fi
        if [[ " $* " == *' install '* ]]; then [[ " $* " == *' --no-remove '* ]]; fi
        echo 'mock apt completed' ;;
    dnf)
        # DEBIAN_FRONTEND is APT-specific; install.sh only exports LC_ALL=C
        # globally, so require that alone for DNF.
        [[ "${LC_ALL:-}" == C ]]
        [[ -z $(cat) ]] || { echo 'DNF consumed installer input' >&2; exit 97; }
        if [[ " $* " == *' install '* ]]; then [[ " $* " == *' -y '* ]]; fi
        if [[ " $* " == *' repoquery '* ]]; then
            # Emulate 'dnf repoquery --whatprovides NAME': print the configured
            # providers for the requested package and nothing for the rest.
            requested=''
            for argument in "$@"; do
                case "$argument" in
                    -y|-q|--whatprovides|repoquery) continue ;;
                esac
                requested=$argument
            done
            if [[ -n "$requested" && "$MOCK_PROVIDES" == *"|${requested}|"* ]]; then
                printf '%s-0:1.0.0-1.el%s.noarch\n' "$requested" "$MOCK_RHEL_MAJOR"
            fi
            exit 0
        fi
        echo 'mock dnf completed' ;;
    rpm)
        if [[ " $* " == *' -q '* ]]; then
            [[ "$MOCK_EXISTING_RELEASE" == 1 ]] || exit 1
            echo 'ros2-release-1.3.0-1.el.noarch'
        fi ;;
    crb) echo 'mock crb enabled' ;;
    df)
        # The preflight reads field 4 of the second line of df -k and df -i.
        printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
        case "$*" in
            *-i*) printf 'overlay 1000000 100 %s 1%% /\n' "$MOCK_DF_INODES" ;;
            *-k*) printf 'overlay 1000000 100 %s 1%% /\n' "$MOCK_DF_KB" ;;
        esac ;;
    flock)
        [[ "$MOCK_LOCK_HELD" == 1 ]] && exit 1
        exit 0 ;;
    ros2)
        [[ "$*" == --help && -z "${ROS_DISTRO:-}" ]]
        echo 'usage: ros2' ;;
    locale-gen|add-apt-repository) ;;
    *) echo "Unexpected mock command: $name" >&2; exit 99 ;;
esac
