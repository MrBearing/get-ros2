install_ros() {
    pkg_update 'Update Ubuntu package indexes'
    pkg_install 'Install prerequisite packages' ca-certificates curl locales software-properties-common
    run_root 'Generate the UTF-8 locale' locale-gen en_US.UTF-8
    # Only this process uses this locale; preserve the user's system-wide locale.
    LANG=en_US.UTF-8
    export LANG
    pkg_enable_repository 'Enable Ubuntu Universe' universe
    setup_repository
    pkg_update 'Update package indexes including ROS 2'
    if [ "$DISTRO" = humble ]; then
        # https://github.com/ros2/ros2/issues/1272 (early Ubuntu 22.04 images)
        pkg_upgrade 'Upgrade systemd and udev packages on Ubuntu 22.04' \
            systemd systemd-sysv udev libudev1 libsystemd0
    fi
    set -- "ros-$DISTRO-$VARIANT"
    if [ "$WITH_DEV_TOOLS" -eq 1 ]; then set -- "$@" ros-dev-tools; fi
    pkg_install "Install ROS 2 $DISTRO" "$@"
    # The child sh expands $1 after receiving the setup path as an argument.
    # shellcheck disable=SC2016
    run 'Verify the ROS 2 command' env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
        HOME="${HOME:-/tmp}" LANG=en_US.UTF-8 sh -c \
        'test -r "$1" || { echo "ROS setup file is missing: $1" >&2; exit 1; }; . "$1"; command -v ros2 && ros2 --help' \
        sh "/opt/ros/$DISTRO/setup.sh"
}
