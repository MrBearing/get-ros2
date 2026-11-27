report_platform() {
    if [ -z "$DISTRO" ]; then DISTRO=$EXPECTED_DISTRO; fi
    say "Detected: $1 / $ARCH → ROS 2 $DISTRO ($VARIANT)"
    if [ -n "${ROS_DISTRO:-}" ] && [ "$ROS_DISTRO" != "$DISTRO" ]; then
        say "Note: ROS $ROS_DISTRO is already loaded in this shell. After installation, open a new shell and load $DISTRO."
    fi
}

