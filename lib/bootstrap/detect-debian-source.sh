# Debian is a source-build-only target: the official ROS 2 apt repository publishes
# development tools for Debian codenames, but no ros-<distro>-* metapackages.
# Targets follow REP-2000: Debian 12 (bookworm) → Jazzy, Debian 13 (trixie) → Lyrical,
# and Rolling tracks Lyrical.
detect_debian_source() {
    ROW=$(platform_row_codename debian "${VERSION_CODENAME:-}")
    [ -n "$ROW" ] ||
        die E_OS "Debian ${VERSION_CODENAME:-unknown} is not supported. Use Debian 12 (bookworm) for ROS 2 Jazzy, or Debian 13 (trixie) for Rolling and Lyrical. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3
    [ "$(platform_field "$ROW" 12)" = eol ] &&
        die E_OS "$(platform_field "$ROW" 13)" 3
    CODENAME=$(platform_field "$ROW" 5)
    DEBIAN_MAJOR=$(platform_field "$ROW" 4)
    EXPECTED_DISTRO=$(platform_field "$ROW" 8)
    BOOTSTRAP_SHA256=$(bootstrap_sha "$(platform_field "$ROW" 10)")
    RELEASE_CODENAME=$VERSION_CODENAME
    [ "$VERSION_ID" = "$DEBIAN_MAJOR" ] ||
        die E_OS "The OS version and codename do not match: ${VERSION_ID:-unknown} / $RELEASE_CODENAME. Check the state of your OS upgrade." 3
    ROLLING_CODENAME=$(platform_rolling_target debian)
    ROLLING_LABEL=$(platform_field "$(platform_row debian "$ROLLING_CODENAME")" 11)
    if [ "$DISTRO" = rolling ]; then
        [ "$CODENAME" = "$ROLLING_CODENAME" ] ||
            die E_DISTRO "Rolling source setup requires $ROLLING_LABEL. On Debian $CODENAME, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO)." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on Debian $CODENAME. Rolling is supported only on $ROLLING_LABEL." 3
    fi
    OS_IS_DEBIAN=1
    OS_LABEL="$(platform_field "$ROW" 11)"
    # rosdep keys Debian by codename, so the coverage report uses the same key.
    ROSDEP_OS_KEY="debian:$CODENAME"
}
