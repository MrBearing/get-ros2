# The official RHEL procedure warns that a partially updated system can fail to
# satisfy ROS 2 dependencies, so refresh the indexes before installing ROS 2.
refresh_rhel_indexes() {
    run_root 'Refresh package indexes' dnf -y makecache
    # Report missing dependencies before installing ROS 2, because dnf resolves
    # them one at a time and the first failure is hard to interpret.
    set -- "python3-lark-parser" "python3-osrf-pycommon" "python3-typing-extensions" "python3-yaml"
    if [ "$WITH_DEV_TOOLS" -eq 1 ]; then
        set -- "$@" cmake gcc-c++ git make patch python3-colcon-common-extensions \
            python3-rosdep python3-setuptools python3-vcstool wget
    fi
    MISSING=''
    for PACKAGE in "$@"; do
        [ "$DRY_RUN" -eq 0 ] || break
        if [ -z "$(dnf -y -q repoquery --whatprovides "$PACKAGE" 2>/dev/null)" ]; then
            MISSING="$MISSING $PACKAGE"
        fi
    done
    [ -z "$MISSING" ] || die E_DEPENDENCY "ROS 2 $DISTRO needs packages that no enabled repository provides:$MISSING. Enable the repositories that provide them (EPEL and CodeReady Builder are required) and try again. See https://docs.ros.org/en/rolling/Installation/RHEL-Install-RPMs.html"
}

