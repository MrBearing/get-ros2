# openSUSE is a source-build-only target, and the only one with no official ROS 2
# repository at all: packages.ros.org publishes deb and RPM repositories for Ubuntu,
# Debian, Fedora, and RHEL. rosdep supports openSUSE, so the source build works, and
# the development tools come from openSUSE plus PyPI. That is why these rows carry no
# bootstrap_key and are labelled experimental.
# Targets follow REP-2000: openSUSE Leap 16.1 -> Lyrical, and Rolling tracks Lyrical
# on Tumbleweed. Tumbleweed reports a snapshot date in VERSION_ID, so it is matched
# by its os-release id instead.
detect_opensuse_source() {
    case "$ID" in
        opensuse-tumbleweed) RELEASE=tumbleweed; NAME='openSUSE Tumbleweed' ;;
        opensuse-leap) RELEASE=${VERSION_ID:-}; NAME="openSUSE Leap ${RELEASE:-unknown}" ;;
        *) RELEASE=''; NAME='openSUSE' ;;
    esac
    ROW=$(platform_row opensuse "$RELEASE")
    [ -n "$ROW" ] ||
        die E_OS "$NAME is not supported. Use openSUSE Leap 16.1 for ROS 2 Lyrical, or openSUSE Tumbleweed for Rolling and Lyrical. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3
    [ "$(platform_field "$ROW" 12)" = eol ] &&
        die E_OS "$(platform_field "$ROW" 13)" 3
    EXPECTED_DISTRO=$(platform_field "$ROW" 8)
    ROLLING_RELEASE=$(platform_rolling_target opensuse)
    if [ "$DISTRO" = rolling ]; then
        [ "$RELEASE" = "$ROLLING_RELEASE" ] ||
            die E_DISTRO "Rolling source setup requires openSUSE Tumbleweed. On $NAME, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO)." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on $NAME. Rolling is supported only on openSUSE Tumbleweed." 3
    fi
    # No bootstrap_key: openSUSE has no official ROS 2 repository package to verify.
    OS_IS_OPENSUSE=1
    OS_LABEL="$(platform_field "$ROW" 11)"
    # rosdep has no version key for openSUSE, so the report passes the release this
    # script matched: tumbleweed for Tumbleweed, the openSUSE version for Leap.
    ROSDEP_OS_KEY="opensuse:$RELEASE"
}
