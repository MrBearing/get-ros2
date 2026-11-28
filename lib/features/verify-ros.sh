verify_ros() {
    # The child sh expands $1 after receiving the setup path as an argument.
    # shellcheck disable=SC2016
    run 'Verify the ROS 2 command' env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
        HOME="${HOME:-/tmp}" LANG=en_US.UTF-8 sh -c \
        'test -r "$1" || { echo "ROS setup file is missing: $1" >&2; exit 1; }; . "$1"; command -v ros2 && ros2 --help' \
        sh "/opt/ros/$DISTRO/setup.sh"
}

