dnf_install() {
    INSTALL_STEP=$1
    shift
    run_root "$INSTALL_STEP" dnf -y install "$@"
}

dnf_makecache() {
    run_root "$1" dnf -y makecache
}

