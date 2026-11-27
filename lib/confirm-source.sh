confirm_installation() {
    say 'This is an UNOFFICIAL installer, not an official ROS 2 installer.'
    say 'Provided AS IS, WITHOUT WARRANTY OF ANY KIND.'
    [ "$DRY_RUN" -eq 0 ] || return 0
    if [ "$ASSUME_YES" -eq 1 ]; then
        say 'Proceeding with your explicit --yes confirmation.'
        return 0
    fi
    # Read from the controlling terminal, never from the script input stream.
    if ! ( : </dev/tty ) 2>/dev/null; then
        die E_CONFIRMATION 'Confirmation requires an interactive terminal. Rerun from a terminal, or use --yes to explicitly accept the UNOFFICIAL / WITHOUT WARRANTY notice.' 5
    fi
    printf 'Continue preparing the ROS 2 %s source-build environment with this UNOFFICIAL installer, provided WITHOUT WARRANTY? [y/N] ' "$DISTRO" >/dev/tty ||
        die E_CONFIRMATION 'Unable to display the confirmation prompt. No changes were made.' 5
    CONFIRMATION=''
    IFS= read -r CONFIRMATION </dev/tty || CONFIRMATION=''
    case "$CONFIRMATION" in
        [yY]|[yY][eE][sS]) return 0 ;;
        *) die E_CANCELLED 'Installation cancelled. No changes were made.' 5 ;;
    esac
}

