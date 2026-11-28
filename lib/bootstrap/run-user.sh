run_user() {
    USER_STEP=$1
    shift
    if [ "$SWITCH_USER" -eq 1 ]; then
        run "$USER_STEP" runuser -u "$TARGET_USER" -- env -u ROS_HOME -u PYTHONPATH -u PYTHONHOME \
            HOME="$TARGET_HOME" USER="$TARGET_USER" LOGNAME="$TARGET_USER" "$@"
    else
        run "$USER_STEP" env -u ROS_HOME -u PYTHONPATH -u PYTHONHOME "$@"
    fi
}

