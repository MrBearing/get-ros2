# A standalone download must include these helpers; no remote shell library is sourced.
select_user() {
    [ "$DRY_RUN" -eq 0 ] || return 0
    TARGET_USER=$(id -un) || die E_USER 'Unable to determine the invoking user.' 4
    TARGET_HOME=${HOME:-}
    if [ "$CURRENT_UID" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
        TARGET_UID=$(id -u "$SUDO_USER") || die E_USER 'The sudo invoking user no longer exists. Run this script directly as your normal user.' 4
        [ "$TARGET_UID" = "${SUDO_UID:-}" ] || die E_USER 'The sudo user identity is inconsistent. Run this script directly as your normal user.' 4
        TARGET_USER=$SUDO_USER
        TARGET_HOME=$(getent passwd "$TARGET_USER" | cut -d: -f6)
        command -v runuser >/dev/null 2>&1 || die E_USER 'runuser is required when invoking this script through sudo. Run this script directly as your normal user instead.' 4
        SWITCH_USER=1
    fi
    case "$TARGET_HOME" in
        /*) ;;
        *) die E_USER 'A valid absolute HOME directory is required for the rosdep cache. Run this script from your normal login shell.' 4 ;;
    esac
}
