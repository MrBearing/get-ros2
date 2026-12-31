main() {
    parse_args "$@"
    LC_ALL=C
    export LC_ALL
    detect_platform
    confirm_installation
    require_privileges
    select_user
    init_log
    prepare_source_environment
    if [ "$DRY_RUN" -eq 1 ]; then
        say 'Dry run completed. The listed commands were not executed.'
    else
        say "ROS 2 $DISTRO source-build environment setup completed."
        say "The rosdep cache belongs to $TARGET_USER. No ROS 2 workspace was created or built."
        say "Detailed log: $LOG_FILE"
    fi
    next_steps
}

main "$@"
}
