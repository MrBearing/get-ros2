next_steps() {
    case "$DISTRO" in
        humble) SKIP_KEYS='fastcdr rti-connext-dds-6.0.1 urdfdom_headers' ;;
        jazzy) SKIP_KEYS='fastcdr rti-connext-dds-6.0.1 urdfdom_headers' ;;
        lyrical|rolling) SKIP_KEYS='fastcdr rti-connext-dds-7.7.0 urdfdom_headers' ;;
    esac
    say 'Next steps (not executed): use a fresh shell without any ROS installation sourced.'
    say 'Run as your normal user in a NEW workspace. Keep your OS packages up to date.'
    cat <<STEPS

export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
mkdir -p "\$HOME/ros2_$DISTRO/src" &&
cd "\$HOME/ros2_$DISTRO" &&
curl -fL --proto '=https' --proto-redir '=https' https://raw.githubusercontent.com/ros2/ros2/$DISTRO/ros2.repos -o ros2.repos &&
vcs import --input ros2.repos src &&
rosdep install --from-paths src --ignore-src --rosdistro $DISTRO -y --skip-keys "$SKIP_KEYS" &&
colcon build --symlink-install --cmake-args -DCMAKE_BUILD_TYPE=Release

# After a successful build, in each new terminal:
. "\$HOME/ros2_$DISTRO/install/local_setup.sh"
# Terminal 1:
ros2 run demo_nodes_cpp talker
# Terminal 2:
ros2 run demo_nodes_py listener
STEPS
    say 'The explicit Release build type avoids modifying your colcon mixin configuration.'
    say 'The source manifest tracks upstream branches. Record exact revisions with vcs export --exact src for reproducible builds.'
}

