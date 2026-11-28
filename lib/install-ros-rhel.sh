install_ros_rhel() {
    # Minimal RHEL/CentOS images ship curl-minimal, which conflicts with the full
    # curl package. --allowerasing replaces it, and is a no-op where curl is present.
    run_root 'Install prerequisite packages' dnf -y --allowerasing install curl langpacks-en glibc-langpack-en
    # Only this process uses this locale; preserve the user's system-wide locale.
    LANG=en_US.UTF-8
    export LANG
    enable_rhel_repositories
    setup_repository
    refresh_rhel_indexes
    # The generated profile table prints one package per line; package names
    # never contain whitespace, so splitting the list is safe.
    # shellcheck disable=SC2046
    set -- $(profile_packages "$VARIANT" dnf "$DISTRO")
    if [ "$WITH_DEV_TOOLS" -eq 1 ]; then
        # shellcheck disable=SC2046
        set -- "$@" $(dev_tools_packages dnf)
    fi
    dnf_install "Install ROS 2 $DISTRO" "$@"
    verify_ros
}

