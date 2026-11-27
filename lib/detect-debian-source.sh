# Debian is a source-build-only target: the official ROS 2 apt repository publishes
# development tools for Debian codenames, but no ros-<distro>-* metapackages.
# Targets follow REP-2000: Debian 12 (bookworm) → Jazzy, Debian 13 (trixie) → Lyrical,
# and Rolling tracks Lyrical.
detect_debian_source() {
    case "${VERSION_CODENAME:-}" in
        bookworm)
            EXPECTED_DISTRO=jazzy; CODENAME=bookworm; DEBIAN_MAJOR=12
            BOOTSTRAP_SHA256=$BOOTSTRAP_SHA256_DEBIAN_BOOKWORM ;;
        trixie)
            EXPECTED_DISTRO=lyrical; CODENAME=trixie; DEBIAN_MAJOR=13
            BOOTSTRAP_SHA256=$BOOTSTRAP_SHA256_DEBIAN_TRIXIE ;;
        bullseye|buster)
            die E_OS "Debian $VERSION_CODENAME has no supported ROS 2 source-build target. Use Debian 12 (bookworm) for Jazzy, or Debian 13 (trixie) for Rolling and Lyrical. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3 ;;
        *)
            die E_OS "Debian ${VERSION_CODENAME:-unknown} is not supported. Use Debian 12 (bookworm) for ROS 2 Jazzy, or Debian 13 (trixie) for Rolling and Lyrical. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3 ;;
    esac
    RELEASE_CODENAME=$VERSION_CODENAME
    [ "$VERSION_ID" = "$DEBIAN_MAJOR" ] ||
        die E_OS "The OS version and codename do not match: ${VERSION_ID:-unknown} / $RELEASE_CODENAME. Check the state of your OS upgrade." 3
    if [ "$DISTRO" = rolling ]; then
        [ "$CODENAME" = trixie ] ||
            die E_DISTRO "Rolling source setup requires Debian 13 (trixie). On Debian $CODENAME, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO)." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on Debian $CODENAME. Rolling is supported only on Debian 13 (trixie)." 3
    fi
    OS_IS_DEBIAN=1
    OS_LABEL="Debian $VERSION_ID ($CODENAME)"
}
