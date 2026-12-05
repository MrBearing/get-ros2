detect_platform() {
    KERNEL=$(uname -s) || die E_DETECTION 'Unable to detect the operating system.' 3
    case "$KERNEL" in
        Linux) ;;
        Darwin)
            die E_OS 'Automatic installation on macOS is not supported. Follow the official source build instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/macOS-Development-Setup.html' 3 ;;
        MINGW*|MSYS*|CYGWIN*|Windows*)
            die E_OS 'On Windows, install Ubuntu 22.04, 24.04, or 26.04 on WSL 2 and run this script inside Ubuntu. For native Windows 11, the official ROS 2 installation uses pixi with conda-forge packages: binary install https://docs.ros.org/en/rolling/Installation/Windows-Install-Binary.html, source build https://docs.ros.org/en/rolling/Installation/Alternatives/Windows-Development-Setup.html, automated binary install https://get-ros2.com/setup-windows.ps1' 3 ;;
        *) die E_OS "Unsupported operating system: $KERNEL. See https://docs.ros.org/en/rolling/Installation.html" 3 ;;
    esac
    [ -r /etc/os-release ] || die E_OS 'Cannot detect the Linux distribution because /etc/os-release is missing or unreadable.' 3
    # os-release is a system-owned shell-compatible file, not a remote input.
    ID='' ID_LIKE='' VERSION_ID='' VERSION_CODENAME='' UBUNTU_CODENAME='' PRETTY_NAME='' PLATFORM_ID=''
    # shellcheck disable=SC1091
    . /etc/os-release
    case "$ID" in
        ubuntu) detect_ubuntu; return 0 ;;
        debian)
            die E_OS "Unsupported distribution: ${PRETTY_NAME:-Debian}. The official ROS 2 deb repository publishes Debian as a source build target only, without ros-<distro> binary packages. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3 ;;
        fedora)
            die E_OS "Unsupported distribution: ${PRETTY_NAME:-Fedora}. The official ROS 2 RPM repository publishes Fedora as a source build target only, without ros-<distro> binary packages. Official instructions: https://docs.ros.org/en/rolling/Installation/RHEL-Install-RPMs.html" 3 ;;
        opensuse-tumbleweed|opensuse-leap)
            die E_OS "Unsupported distribution: ${PRETTY_NAME:-openSUSE}. The official ROS 2 repository publishes no openSUSE packages at all. Run the source setup script instead: curl -fsSL https://get-ros2.com/setup-source.sh | sh. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3 ;;
        arch)
            die E_OS "Unsupported distribution: ${PRETTY_NAME:-Arch Linux}. The official ROS 2 repository publishes no Arch Linux packages at all. Run the source setup script instead: curl -fsSL https://get-ros2.com/setup-source.sh | sh. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3 ;;
        alpine)
            die E_OS "Unsupported distribution: ${PRETTY_NAME:-Alpine Linux}. The official ROS 2 repository publishes no Alpine Linux packages at all. Run the source setup script instead: curl -fsSL https://get-ros2.com/setup-source.sh | sh. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3 ;;
    esac
    case " $ID $ID_LIKE " in
        *' rhel '*|*' centos '*) detect_rhel; return 0 ;;
    esac
    # Ubuntu derivatives are not ROS 2 release platforms: rospkg detects them as
    # their own OS name (mint, pop, ...) and rosdep has no installer registered
    # for it, so neither this script nor setup-source.sh can support them.
    case " $ID $ID_LIKE " in
        *' linuxmint '*|*' LinuxMint '*|*' pop '*|*' pop-os '*|*' zorin '*|*' elementary '*|*' tuxedo '*)
            die E_OS "Unsupported distribution: ${PRETTY_NAME:-$ID}. Ubuntu derivatives are not official ROS 2 target platforms, and their repositories are not reused here. Install ROS 2 on native Ubuntu 22.04, 24.04, or 26.04 instead, for example in a container: docker run -it ubuntu:24.04. Official instructions: https://docs.ros.org/en/rolling/Installation.html" 3 ;;
    esac
    die E_OS "Unsupported distribution: ${PRETTY_NAME:-$ID}. This installer supports Ubuntu LTS and the RHEL 8, 9, and 10 family (including Rocky Linux, AlmaLinux, and CentOS Stream). Debian, Fedora, openSUSE, Arch Linux, and Alpine Linux are source build targets: run setup-source.sh. Official instructions: https://docs.ros.org/en/rolling/Installation.html" 3
}

