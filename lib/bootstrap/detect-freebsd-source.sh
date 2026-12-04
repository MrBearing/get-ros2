# FreeBSD is a source-build-only target with no official ROS 2 repository at all,
# like openSUSE, Arch Linux, and Alpine Linux: packages.ros.org publishes deb and
# RPM repositories only. rosdep supports pkg, and the ports toolchain FreeBSD ships
# builds the ROS 2 C++ dependency closure, so the source build works and the
# development tools FreeBSD does not publish under the expected names come from
# PyPI. That is why the row carries no bootstrap_key and is labelled experimental.
# FreeBSD reports a two-component version in VERSION_ID ("15.1"); matching it as a
# version prefix keeps -RELEASE-suffixed or patch versions on the same row.
detect_freebsd_source() {
    RELEASE=$(printf '%s\n' "${VERSION_ID:-}" | cut -d. -f1,2)
    case "$RELEASE" in
        [0-9]*.[0-9]*) ;;
        *) RELEASE='' ;;
    esac
    NAME="FreeBSD ${RELEASE:-unknown}"
    [ -n "$RELEASE" ] ||
        die E_OS "Pre-release FreeBSD versions are not supported. Use a released FreeBSD version for ROS 2 Rolling or Lyrical, or an Ubuntu LTS for the binary installation. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3
    ROW=$(platform_row freebsd "$RELEASE")
    [ -n "$ROW" ] ||
        die E_OS "$NAME is not supported. Use a supported FreeBSD release for ROS 2 Rolling or Lyrical, or an Ubuntu LTS for the binary installation. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3
    [ "$(platform_field "$ROW" 12)" = eol ] &&
        die E_OS "$(platform_field "$ROW" 13)" 3
    EXPECTED_DISTRO=$(platform_field "$ROW" 8)
    ROLLING_RELEASE=$(platform_rolling_target freebsd)
    if [ "$DISTRO" = rolling ]; then
        [ "$RELEASE" = "$ROLLING_RELEASE" ] ||
            die E_DISTRO "Rolling source setup requires a supported FreeBSD release. On $NAME, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO)." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on $NAME. Rolling is the only other distribution supported on FreeBSD." 3
    fi
    # No bootstrap_key: FreeBSD has no official ROS 2 repository package to verify.
    OS_IS_FREEBSD=1
    OS_LABEL="$(platform_field "$ROW" 11)"
    # rosdep keys FreeBSD by its two-component version, the same value matched here.
    ROSDEP_OS_KEY="freebsd:$RELEASE"
}
