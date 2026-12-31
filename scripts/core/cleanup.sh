cleanup() {
    if [ -n "$WORK_DIR" ]; then
        rm -f "$WORK_DIR/ros2-apt-source.deb" "$WORK_DIR/repo-config.sha256" "$WORK_DIR/status" "$WORK_DIR/step.log"
    fi
}
