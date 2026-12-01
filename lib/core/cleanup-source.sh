cleanup() {
    if [ -n "$WORK_DIR" ]; then
        rm -f "$WORK_DIR/ros2-apt-source.deb" "$WORK_DIR/ros2-release.rpm" \
            "$WORK_DIR/bootstrap.sha256" "$WORK_DIR/status" "$WORK_DIR/step.log" \
            "$WORK_DIR/rosdep-coverage.txt" "$WORK_DIR/rosdep-coverage.err"
    fi
}

