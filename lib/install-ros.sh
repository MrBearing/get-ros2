install_ros() {
    if [ "$PKG_MGR" = dnf ]; then
        install_ros_rhel
        return 0
    fi
    apt_update 'Update Ubuntu package indexes'
    apt_install 'Install prerequisite packages' ca-certificates curl locales software-properties-common
    run_root 'Generate the UTF-8 locale' locale-gen en_US.UTF-8
    # Only this process uses this locale; preserve the user's system-wide locale.
    LANG=en_US.UTF-8
    export LANG
    run_root 'Enable Ubuntu Universe' add-apt-repository --yes --no-update universe
    setup_repository
    apt_update 'Update package indexes including ROS 2'
    if [ "$DISTRO" = humble ]; then
        # https://github.com/ros2/ros2/issues/1272 (early Ubuntu 22.04 images)
        apt_install 'Upgrade systemd and udev packages on Ubuntu 22.04' \
            --only-upgrade systemd systemd-sysv udev libudev1 libsystemd0
    fi
    # The generated profile table prints one package per line; package names
    # never contain whitespace, so splitting the list is safe.
    # shellcheck disable=SC2046
    set -- $(profile_packages "$VARIANT" apt "$DISTRO")
    if [ "$WITH_DEV_TOOLS" -eq 1 ]; then
        # shellcheck disable=SC2046
        set -- "$@" $(dev_tools_packages apt)
    fi
    apt_install "Install ROS 2 $DISTRO" "$@"
    verify_ros
}

