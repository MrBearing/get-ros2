detect_platform() {
    KERNEL=$(uname -s) || die E_DETECTION 'Unable to detect the operating system.' 3
    case "$KERNEL" in
        Linux) ;;
        Darwin)
            die E_OS 'Automatic installation on macOS is not supported. Follow the official source build instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/macOS-Development-Setup.html' 3 ;;
        MINGW*|MSYS*|CYGWIN*|Windows*)
            die E_OS 'On Windows, install Ubuntu 22.04, 24.04, or 26.04 on WSL 2 and run this script inside Ubuntu. For native Windows installation, see: https://docs.ros.org/en/rolling/Installation.html' 3 ;;
        *) die E_OS "Unsupported operating system: $KERNEL. See https://docs.ros.org/en/rolling/Installation.html" 3 ;;
    esac
    [ -r /etc/os-release ] || die E_OS 'Cannot detect the Linux distribution because /etc/os-release is missing or unreadable.' 3
    # os-release is a system-owned shell-compatible file, not a remote input.
    ID='' VERSION_ID='' VERSION_CODENAME='' UBUNTU_CODENAME='' PRETTY_NAME=''
    # shellcheck disable=SC1091
    . /etc/os-release
    case "$ID" in
        ubuntu) detect_ubuntu_source ;;
        debian) detect_debian_source ;;
        fedora) detect_fedora_source ;;
        *)
            die E_OS "Unsupported distribution: ${PRETTY_NAME:-$ID}. This installer supports Ubuntu LTS, Debian, and Fedora for source builds, and does not support RHEL-based distributions, Linux Mint, or other derivatives. Official instructions: https://docs.ros.org/en/rolling/Installation.html" 3 ;;
    esac
    if [ "$OS_IS_FEDORA" = 1 ]; then
        # Fedora has no dpkg, and its os-release has no codename to query.
        command -v dnf >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'dnf was not found. Run this installer in a standard Fedora environment.' 3
        command -v rpm >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'rpm was not found. Run this installer in a standard Fedora environment.' 3
        ARCH=$(uname -m) || die E_DETECTION 'Unable to detect the package architecture.' 3
        case "$ARCH" in
            x86_64|aarch64) ;;
            *) die E_ARCH "Unsupported CPU architecture: $ARCH. A 64-bit Fedora installation (x86_64 or aarch64) is required." 3 ;;
        esac
    else
        command -v apt-get >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'apt-get was not found. Run this installer in a standard Ubuntu or Debian environment.' 3
        command -v dpkg >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'dpkg was not found. Run this installer in a standard Ubuntu or Debian environment.' 3
        ARCH=$(dpkg --print-architecture) || die E_DETECTION 'Unable to detect the package architecture.' 3
        case "$ARCH" in
            amd64|arm64) ;;
            *) die E_ARCH "Unsupported CPU architecture: $ARCH. A 64-bit Ubuntu or Debian installation (amd64 or arm64) is required." 3 ;;
        esac
    fi
    say "Detected: $OS_LABEL / $ARCH → ROS 2 $DISTRO source-build environment"
    if [ "$DISTRO" = rolling ]; then
        say 'Rolling tracks ongoing development; its target platforms and dependencies may change.'
    fi
    if [ -n "${ROS_DISTRO:-}${AMENT_PREFIX_PATH:-}${CMAKE_PREFIX_PATH:-}" ]; then
        say 'Note: an existing build environment is loaded. Use a fresh shell without any ROS installation sourced when building ROS 2.'
    fi
}

