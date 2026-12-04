# FreeBSD has no official ROS 2 repository, so pkg serves the OS packages and the
# source-build prerequisites only. pkg 2.x rejects the short -q and -F flags its own
# manual page still documents (verified on pkg 2.6.2 / FreeBSD 15.1), so the long
# --quiet form keeps the per-package progress lines out of the installer log.
pkg_refresh() {
    run_root "$1" pkg --quiet update
}

pkg_install() {
    INSTALL_STEP=$1
    shift
    run_root "$INSTALL_STEP" pkg install -y --quiet "$@"
}
