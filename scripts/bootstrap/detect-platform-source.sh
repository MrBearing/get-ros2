detect_platform() {
    KERNEL=$(uname -s) || die E_DETECTION 'Unable to detect the operating system.' 3
    case "$KERNEL" in
        Linux) ;;
        Darwin)
            die E_OS 'Automatic installation on macOS is not supported. Follow the official source build instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/macOS-Development-Setup.html' 3 ;;
        MINGW*|MSYS*|CYGWIN*|Windows*)
            die E_OS 'On Windows, install #@wsl_versions@ on WSL 2 and run this script inside Ubuntu. For native Windows installation, see: https://docs.ros.org/en/rolling/Installation.html' 3 ;;
        *) die E_OS "Unsupported operating system: $KERNEL. See https://docs.ros.org/en/rolling/Installation.html" 3 ;;
    esac
    [ -r /etc/os-release ] || die E_OS 'Cannot detect the Linux distribution because /etc/os-release is missing or unreadable.' 3
    # os-release is a system-owned shell-compatible file, not a remote input.
    ID='' VERSION_ID='' VERSION_CODENAME='' UBUNTU_CODENAME='' PRETTY_NAME=''
    # shellcheck disable=SC1091
    . /etc/os-release
    [ "$ID" = ubuntu ] || die E_OS "Unsupported distribution: ${PRETTY_NAME:-$ID}. This installer uses official Ubuntu LTS deb packages and does not support Debian, RHEL-based distributions, or Ubuntu derivatives. Official instructions: https://docs.ros.org/en/rolling/Installation.html" 3
    #@pkg_mgr_case@
    #@platform_case ubuntu@
    RELEASE_CODENAME=${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}
    [ -z "$RELEASE_CODENAME" ] || [ "$RELEASE_CODENAME" = "$CODENAME" ] ||
        die E_OS "The OS version and codename do not match: $VERSION_ID / $RELEASE_CODENAME. Check the state of your OS upgrade." 3
    if [ "$DISTRO" = rolling ]; then
        [ "$VERSION_ID" = 26.04 ] ||
            die E_DISTRO "Rolling source setup requires Ubuntu 26.04. On Ubuntu $VERSION_ID, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO), or upgrade to Ubuntu 26.04 for Rolling." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on Ubuntu $VERSION_ID. Rolling is supported only on Ubuntu 26.04." 3
    fi
    command -v apt-get >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'apt-get was not found. Run this installer in a standard Ubuntu environment.' 3
    command -v dpkg >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'dpkg was not found. Run this installer in a standard Ubuntu environment.' 3
    ARCH=$(dpkg --print-architecture) || die E_DETECTION 'Unable to detect the package architecture.' 3
    #@arch_case ubuntu@
    say "Detected: Ubuntu $VERSION_ID ($CODENAME) / $ARCH → ROS 2 $DISTRO source-build environment"
    if [ "$DISTRO" = rolling ]; then
        say 'Rolling tracks ongoing development; its target platforms and dependencies may change.'
    fi
    if [ -n "${ROS_DISTRO:-}${AMENT_PREFIX_PATH:-}${CMAKE_PREFIX_PATH:-}" ]; then
        say 'Note: an existing build environment is loaded. Use a fresh shell without any ROS installation sourced when building ROS 2.'
    fi
}
