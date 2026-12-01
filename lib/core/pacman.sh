# Arch Linux has no official ROS 2 repository, so pacman serves the OS packages and
# the source-build prerequisites only. --noconfirm keeps every transaction
# unattended, and --needed skips packages that are already at the requested version.
pacman_refresh() {
    run_root "$1" pacman -Sy --noconfirm
}

pacman_install() {
    INSTALL_STEP=$1
    shift
    run_root "$INSTALL_STEP" pacman -S --needed --noconfirm "$@"
}
