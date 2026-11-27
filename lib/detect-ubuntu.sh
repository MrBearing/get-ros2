detect_ubuntu() {
    PKG_MGR=apt
    case "$VERSION_ID" in
        22.04)
            EXPECTED_DISTRO=humble; CODENAME=jammy
            BOOTSTRAP_SHA256=$BOOTSTRAP_SHA256_UBUNTU_JAMMY ;;
        24.04)
            EXPECTED_DISTRO=jazzy; CODENAME=noble
            BOOTSTRAP_SHA256=$BOOTSTRAP_SHA256_UBUNTU_NOBLE ;;
        26.04)
            EXPECTED_DISTRO=lyrical; CODENAME=resolute
            BOOTSTRAP_SHA256=$BOOTSTRAP_SHA256_UBUNTU_RESOLUTE ;;
        20.04) die E_OS 'ROS 2 Foxy for Ubuntu 20.04 has reached end of life. Upgrade to a supported Ubuntu LTS release before running this installer.' 3 ;;
        *) die E_OS "Ubuntu $VERSION_ID is not supported. Use Ubuntu 22.04, 24.04, or 26.04." 3 ;;
    esac
    RELEASE_CODENAME=${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}
    [ -z "$RELEASE_CODENAME" ] || [ "$RELEASE_CODENAME" = "$CODENAME" ] ||
        die E_OS "The OS version and codename do not match: $VERSION_ID / $RELEASE_CODENAME. Check the state of your OS upgrade." 3
    [ -z "$DISTRO" ] && DISTRO=$EXPECTED_DISTRO
    [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
        die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on Ubuntu $VERSION_ID. The $DISTRO packages are not built for this OS release." 3
    command -v apt-get >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'apt-get was not found. Run this installer in a standard Ubuntu environment.' 3
    command -v dpkg >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'dpkg was not found. Run this installer in a standard Ubuntu environment.' 3
    ARCH=$(dpkg --print-architecture) || die E_DETECTION 'Unable to detect the package architecture.' 3
    case "$ARCH" in
        amd64|arm64) ;;
        *) die E_ARCH "Unsupported CPU architecture: $ARCH. A 64-bit Ubuntu installation (amd64 or arm64) is required." 3 ;;
    esac
    report_platform "Ubuntu $VERSION_ID ($CODENAME)"
}

