apt_update() {
    run_root "$1" apt-get -o APT::Update::Error-Mode=any -o Acquire::Retries=3 \
        -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 update
}

apt_install() {
    INSTALL_STEP=$1
    shift
    run_root "$INSTALL_STEP" apt-get -y --no-remove -o DPkg::Lock::Timeout=60 \
        -o Dpkg::Use-Pty=0 -o Dpkg::Options::=--force-confdef \
        -o Dpkg::Options::=--force-confold -o Acquire::Retries=3 \
        -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 install "$@"
}

apt_upgrade() {
    INSTALL_STEP=$1
    shift
    run_root "$INSTALL_STEP" apt-get -y --no-remove -o DPkg::Lock::Timeout=60 \
        -o Dpkg::Use-Pty=0 -o Dpkg::Options::=--force-confdef \
        -o Dpkg::Options::=--force-confold -o Acquire::Retries=3 \
        -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 \
        install --only-upgrade "$@"
}

apt_enable_repository() {
    ENABLE_STEP=$1
    shift
    run_root "$ENABLE_STEP" add-apt-repository --yes --no-update "$@"
}
