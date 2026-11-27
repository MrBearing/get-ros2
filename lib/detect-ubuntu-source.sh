detect_ubuntu_source() {
    case "$VERSION_ID" in
        22.04)
            EXPECTED_DISTRO=humble; CODENAME=jammy
            BOOTSTRAP_SHA256=110b9a462d55252decb8b7c816f61c2ba0d9890ce5fb93ac504e97cae5860d76 ;;
        24.04)
            EXPECTED_DISTRO=jazzy; CODENAME=noble
            BOOTSTRAP_SHA256=f31d84adf5054c7d60ded0e82c0f776a77ea33af53d08f40b9ad7c94cca55296 ;;
        26.04)
            EXPECTED_DISTRO=lyrical; CODENAME=resolute
            BOOTSTRAP_SHA256=e70bc980395f4a3b366b9c5e7f8f9b4d63a4064fb115f6ff3bc52f7faa02ef69 ;;
        20.04) die E_OS 'ROS 2 Foxy for Ubuntu 20.04 has reached end of life. Upgrade to a supported Ubuntu LTS release before running this installer.' 3 ;;
        *) die E_OS "Ubuntu $VERSION_ID is not supported. Use Ubuntu 22.04, 24.04, or 26.04." 3 ;;
    esac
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
    OS_IS_UBUNTU=1
    OS_LABEL="Ubuntu $VERSION_ID ($CODENAME)"
}
