detect_ubuntu_source() {
    ROW=$(platform_row ubuntu "$VERSION_ID")
    [ -n "$ROW" ] || die E_OS "Ubuntu $VERSION_ID is not supported. Use Ubuntu 22.04, 24.04, or 26.04." 3
    [ "$(platform_field "$ROW" 12)" = eol ] &&
        die E_OS "$(platform_field "$ROW" 13)" 3
    CODENAME=$(platform_field "$ROW" 5)
    EXPECTED_DISTRO=$(platform_field "$ROW" 8)
    BOOTSTRAP_SHA256=$(bootstrap_sha "$(platform_field "$ROW" 10)")
    RELEASE_CODENAME=${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}
    [ -z "$RELEASE_CODENAME" ] || [ "$RELEASE_CODENAME" = "$CODENAME" ] ||
        die E_OS "The OS version and codename do not match: $VERSION_ID / $RELEASE_CODENAME. Check the state of your OS upgrade." 3
    ROLLING_RELEASE=$(platform_rolling_target ubuntu)
    if [ "$DISTRO" = rolling ]; then
        [ "$VERSION_ID" = "$ROLLING_RELEASE" ] ||
            die E_DISTRO "Rolling source setup requires Ubuntu $ROLLING_RELEASE. On Ubuntu $VERSION_ID, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO), or upgrade to Ubuntu $ROLLING_RELEASE for Rolling." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on Ubuntu $VERSION_ID. Rolling is supported only on Ubuntu $ROLLING_RELEASE." 3
    fi
    OS_IS_UBUNTU=1
    OS_LABEL="$(platform_field "$ROW" 11)"
    # rosdep keys Ubuntu by codename, so the coverage report uses the same key.
    ROSDEP_OS_KEY="ubuntu:$RELEASE_CODENAME"
}
