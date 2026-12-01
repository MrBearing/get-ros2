run() {
    STEP_NAME=$1
    shift
    say "$STEP_NAME"
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '  +'
        printf ' %s' "$@"
        printf '\n'
        return 0
    fi
    printf '\n### %s\n' "$STEP_NAME" >> "$LOG_FILE" || die E_LOG 'Unable to write to the log file.'
    : > "$STEP_LOG" || die E_LOG 'Unable to write to the step log.'
    : > "$STATUS_FILE" || die E_LOG 'Unable to save the command exit status.'
    # POSIX sh has no pipefail. Persist the command's status separately from tee.
    # stdin is /dev/null so child programs cannot consume the curl | sh stream.
    (
        "$@" </dev/null
        COMMAND_STATUS=$?
        printf '%s\n' "$COMMAND_STATUS" > "$STATUS_FILE"
        exit "$COMMAND_STATUS"
    ) 2>&1 | tee -a "$LOG_FILE" "$STEP_LOG"
    TEE_STATUS=$?
    [ "$TEE_STATUS" -eq 0 ] || die E_LOG 'Unable to write log output. Check available disk space and the output destination.'
    STEP_STATUS=$(cat "$STATUS_FILE")
    case "$STEP_STATUS" in
        ''|*[!0-9]*) die E_LOG 'Unable to retrieve the command exit status.' ;;
        0) return 0 ;;
        *)
            # A report step needs the command's status instead of a diagnosis, because
            # its result never changes what setup installs. TOLERATE_FAILURE is the
            # caller's explicit declaration that the status is its own to handle.
            [ "${TOLERATE_FAILURE:-0}" = 1 ] && return "$STEP_STATUS"
            diagnose_failure ;;
    esac
}

run_root() {
    ROOT_STEP=$1
    shift
    if [ "$USE_SUDO" -eq 1 ]; then
        run "$ROOT_STEP" sudo -n env LC_ALL=C DEBIAN_FRONTEND=noninteractive "$@"
    else
        run "$ROOT_STEP" env LC_ALL=C DEBIAN_FRONTEND=noninteractive "$@"
    fi
}

