dnf_install() {
    INSTALL_STEP=$1
    shift
    run_root "$INSTALL_STEP" dnf -y install "$@"
}

