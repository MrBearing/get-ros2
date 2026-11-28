main() {
    parse_args "$@"
    # Stable English diagnostics from external commands, independent of host locale.
    LC_ALL=C
    export LC_ALL
    detect_platform
    preflight
    confirm_installation
    require_privileges
    init_log
    install_ros
    if [ "$DRY_RUN" -eq 1 ]; then
        say 'Dry run completed. The listed commands were not executed.'
    else
        say "ROS 2 $DISTRO installation completed."
        say "Run the following command in your current terminal: . /opt/ros/$DISTRO/setup.sh"
        say "For bash, you can also use source /opt/ros/$DISTRO/setup.bash; for zsh, use source /opt/ros/$DISTRO/setup.zsh."
        say "Detailed log: $LOG_FILE"
    fi
}

main "$@"
}
