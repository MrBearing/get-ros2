# Alpine Linux is a source-build-only target with no official ROS 2 repository at
# all, like openSUSE and Arch Linux: packages.ros.org publishes deb and RPM
# repositories for Ubuntu, Debian, Fedora, and RHEL. rosdep supports apk, and the
# musl toolchain Alpine ships builds the ROS 2 C++ dependency closure, so the source
# build works and the development tools Alpine does not publish under the expected
# names come from PyPI. That is why the row carries no bootstrap_key and is labelled
# experimental.
# Alpine reports a patch version in VERSION_ID ("3.25.0"), while rosdep keys
# Alpine by the two-component version ("3.25"), so the release is matched as a
# version prefix. Alpine edge tracks the development branch and reports an alpha
# patch ("3.25.0_alpha20261128") whose prefix would otherwise match the released
# row, so a non-numeric patch component is rejected as a pre-release.
detect_alpine_source() {
    RELEASE=$(printf '%s\n' "${VERSION_ID:-}" | cut -d. -f1,2)
    case "$RELEASE" in
        [0-9]*.[0-9]*) ;;
        *) RELEASE='' ;;
    esac
    PATCH=$(printf '%s\n' "${VERSION_ID:-}" | cut -d. -f3)
    case "$PATCH" in
        '') ;;
        *[!0-9]*) RELEASE='' ;;
    esac
    NAME="Alpine Linux ${RELEASE:-unknown}"
    [ -n "$RELEASE" ] ||
        die E_OS "Alpine Linux edge and pre-release versions are not supported. Use a released Alpine Linux version for ROS 2 Rolling or Lyrical, or an Ubuntu LTS for the binary installation. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3
    ROW=$(platform_row alpine "$RELEASE")
    [ -n "$ROW" ] ||
        die E_OS "$NAME is not supported. Use Alpine Linux 3.25 for ROS 2 Rolling or Lyrical, or an Ubuntu LTS for the binary installation. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3
    [ "$(platform_field "$ROW" 12)" = eol ] &&
        die E_OS "$(platform_field "$ROW" 13)" 3
    EXPECTED_DISTRO=$(platform_field "$ROW" 8)
    ROLLING_RELEASE=$(platform_rolling_target alpine)
    if [ "$DISTRO" = rolling ]; then
        [ "$RELEASE" = "$ROLLING_RELEASE" ] ||
            die E_DISTRO "Rolling source setup requires a supported Alpine Linux release. On $NAME, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO)." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on $NAME. Rolling is the only other distribution supported on Alpine Linux." 3
    fi
    # No bootstrap_key: Alpine Linux has no official ROS 2 repository package to verify.
    OS_IS_ALPINE=1
    OS_LABEL="$(platform_field "$ROW" 11)"
    # rosdep keys Alpine by the two-component version, the same prefix this script matched.
    ROSDEP_OS_KEY="alpine:$RELEASE"
}
