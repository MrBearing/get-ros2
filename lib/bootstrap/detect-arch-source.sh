# Arch Linux is a source-build-only target with no official ROS 2 repository at all,
# like openSUSE: packages.ros.org publishes deb and RPM repositories for Ubuntu,
# Debian, Fedora, and RHEL. rosdep supports pacman, so the source build works, and
# the development tools Arch does not publish under the expected names come from
# PyPI. That is why the row carries no bootstrap_key and is labelled experimental.
# Arch is a rolling distribution, so it supports Rolling and Lyrical. Its image
# reports a build date in VERSION_ID, so it is matched by its os-release id instead.
detect_arch_source() {
    RELEASE=arch
    NAME='Arch Linux'
    ROW=$(platform_row arch "$RELEASE")
    [ -n "$ROW" ] ||
        die E_OS "Arch Linux is not supported. Use Arch Linux for ROS 2 Rolling or Lyrical, or an Ubuntu LTS for the binary installation. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3
    [ "$(platform_field "$ROW" 12)" = eol ] &&
        die E_OS "$(platform_field "$ROW" 13)" 3
    EXPECTED_DISTRO=$(platform_field "$ROW" 8)
    ROLLING_RELEASE=$(platform_rolling_target arch)
    if [ "$DISTRO" = rolling ]; then
        [ "$RELEASE" = "$ROLLING_RELEASE" ] ||
            die E_DISTRO "Rolling source setup requires a supported Arch Linux release. On $NAME, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO)." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on $NAME. Rolling is the only other distribution supported on Arch Linux." 3
    fi
    # No bootstrap_key: Arch Linux has no official ROS 2 repository package to verify.
    OS_IS_ARCH=1
    OS_LABEL="$(platform_field "$ROW" 11)"
    # rosdep has no version key for Arch Linux, and its image reports a build date, so
    # the report uses the release this script matched.
    ROSDEP_OS_KEY="arch:$RELEASE"
}
