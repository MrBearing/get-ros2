run_root() {
    ROOT_STEP=$1
    shift
    if [ "$USE_SUDO" -eq 1 ]; then
        run "$ROOT_STEP" sudo -n env LC_ALL=C DEBIAN_FRONTEND=noninteractive "$@"
    else
        run "$ROOT_STEP" env LC_ALL=C DEBIAN_FRONTEND=noninteractive "$@"
    fi
}
