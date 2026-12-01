# Fedora is a source-build-only target: the official ROS 2 RPM repository publishes
# development tools for Fedora releases, but no ros-<distro>-* metapackages.
# Targets follow REP-2000: Fedora 43 → Lyrical, and Rolling tracks Lyrical on Fedora 44.
# Fedora's /etc/os-release has no VERSION_CODENAME, so the release number is the target.
detect_fedora_source() {
    ROW=$(platform_row fedora "${VERSION_ID:-}")
    [ -n "$ROW" ] ||
        die E_OS "Fedora ${VERSION_ID:-unknown} is not supported. Use Fedora 43 for ROS 2 Lyrical, or Fedora 44 for Rolling and Lyrical. Fedora releases newer than 44 have no published ROS 2 repository yet. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3
    [ "$(platform_field "$ROW" 12)" = eol ] &&
        die E_OS "$(platform_field "$ROW" 13)" 3
    EXPECTED_DISTRO=$(platform_field "$ROW" 8)
    ROLLING_RELEASE=$(platform_rolling_target fedora)
    if [ "$DISTRO" = rolling ]; then
        [ "$VERSION_ID" = "$ROLLING_RELEASE" ] ||
            die E_DISTRO "Rolling source setup requires Fedora $ROLLING_RELEASE. On Fedora $VERSION_ID, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO)." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on Fedora $VERSION_ID. Rolling is supported only on Fedora $ROLLING_RELEASE." 3
    fi
    BOOTSTRAP_SHA256=$(bootstrap_sha "$(platform_field "$ROW" 10)")
    OS_IS_FEDORA=1
    OS_LABEL="$(platform_field "$ROW" 11)"
    # rosdep keys Fedora by release number, which is the target this script matches on.
    ROSDEP_OS_KEY="fedora:$VERSION_ID"
}
