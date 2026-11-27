require_privileges() {
    [ "$DRY_RUN" -eq 0 ] || return 0
    CURRENT_UID=$(id -u) || die E_PRIVILEGE 'Unable to determine the invoking user.' 4
    [ "$CURRENT_UID" -ne 0 ] || return 0
    command -v sudo >/dev/null 2>&1 || die E_PRIVILEGE 'sudo was not found. Ask an administrator to configure sudo access, or run this installer as root.' 4
    USE_SUDO=1
    if sudo -n -v 2>/dev/null; then return 0; fi
    # Never read a password from the pipe containing this script.
    if ( : </dev/tty ) 2>/dev/null; then
        say 'Installing packages requires sudo privileges.'
        # The invoking user intentionally opens their own controlling terminal.
        # shellcheck disable=SC2024
        sudo -v </dev/tty || die E_PRIVILEGE 'sudo authentication failed. Check your password and sudo permissions.' 4
    else
        die E_PRIVILEGE 'sudo authentication is required, but no controlling terminal is available. Run sudo -v in an interactive terminal and try again, or run this installer as root.' 4
    fi
}

