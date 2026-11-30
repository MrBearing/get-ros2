# openSUSE has no official ROS 2 repository, so zypper serves the OS packages and
# the source-build prerequisites only. --non-interactive keeps every transaction
# unattended, and -q suppresses the repository progress table the installer logs.
zypper_refresh() {
    run_root "$1" zypper --non-interactive -q refresh
}

zypper_install() {
    INSTALL_STEP=$1
    shift
    run_root "$INSTALL_STEP" zypper --non-interactive -q install -y "$@"
}
