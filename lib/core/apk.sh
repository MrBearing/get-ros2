# Alpine Linux has no official ROS 2 repository, so apk serves the OS packages and
# the source-build prerequisites only. --no-cache fetches the repository indexes
# fresh for every transaction, and --quiet keeps the per-package progress lines out
# of the installer log.
apk_refresh() {
    run_root "$1" apk update --no-cache
}

apk_install() {
    INSTALL_STEP=$1
    shift
    run_root "$INSTALL_STEP" apk add --no-cache --quiet "$@"
}
