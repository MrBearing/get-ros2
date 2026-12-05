init_log() {
    [ "$DRY_RUN" -eq 0 ] || return 0
    WORK_DIR=$(mktemp -d /tmp/get-ros2-source.XXXXXXXX) || die E_LOG 'Unable to create a temporary directory. Check free space and permissions on /tmp.'
    LOG_FILE=$WORK_DIR/install.log
    STEP_LOG=$WORK_DIR/step.log
    STATUS_FILE=$WORK_DIR/status
    (umask 077; : > "$LOG_FILE") || die E_LOG 'Unable to create the log file.'
    trap cleanup 0
    if [ "${OS_IS_FEDORA:-0}" = 1 ]; then
        REPAIR_HINT='sudo dnf -y distro-sync'
    elif [ "${OS_IS_OPENSUSE:-0}" = 1 ]; then
        REPAIR_HINT='sudo zypper --non-interactive verify'
    elif [ "${OS_IS_ARCH:-0}" = 1 ]; then
        REPAIR_HINT='sudo pacman -Syu'
    elif [ "${OS_IS_ALPINE:-0}" = 1 ]; then
        REPAIR_HINT='sudo apk fix'
    elif [ "${OS_IS_FREEBSD:-0}" = 1 ]; then
        REPAIR_HINT='sudo pkg upgrade -f'
    else
        REPAIR_HINT='sudo dpkg --configure -a'
    fi
    trap 'die E_INTERRUPTED "Installation was interrupted. Check the log and, if necessary, repair the package state with '"$REPAIR_HINT"'." 130' INT
    trap 'die E_INTERRUPTED "Installation was interrupted by a termination signal. Check the log." 143' TERM
    trap 'die E_INTERRUPTED "Installation was interrupted by a terminal hangup. Check the log." 129' HUP
    say "Detailed log: $LOG_FILE"
}

