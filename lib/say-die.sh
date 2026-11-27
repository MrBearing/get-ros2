say() { printf '[%s] %s\n' "$PROGRAM" "$*"; }

die() {
    printf '[%s] ERROR %s: %s\n' "$PROGRAM" "$1" "$2" >&2
    if [ -n "$LOG_FILE" ]; then
        printf 'Detailed log: %s\n' "$LOG_FILE" >&2
    fi
    exit "${3:-1}"
}

