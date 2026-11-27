prepare_source_environment() {
    # User caches must be writable by the developer, including when launched via sudo.
    # The child shell checks the selected developer's HOME.
    # shellcheck disable=SC2016
    run_user 'Check the developer home directory' sh -c \
        'test -d "$HOME" && test -w "$HOME" || { echo "Permission denied: HOME must be an existing writable directory" >&2; exit 1; }'
    apt_update 'Update Ubuntu package indexes'
    apt_install 'Install prerequisite packages' ca-certificates curl locales software-properties-common
    run_root 'Generate the UTF-8 locale' locale-gen en_US.UTF-8
    # Keep setup diagnostics in C; the printed build steps activate the generated locale.
    run_root 'Enable Ubuntu Universe' add-apt-repository --yes --no-update universe
    setup_repository
    apt_update 'Update package indexes including ROS 2'
    if [ "$DISTRO" = humble ]; then
        apt_install 'Upgrade systemd and udev packages on Ubuntu 22.04' \
            --only-upgrade systemd systemd-sysv udev libudev1 libsystemd0
    fi
    # Follow each distribution's official Ubuntu source-build prerequisites.
    set -- build-essential cmake git python3-pip python3-pytest-cov ros-dev-tools
    case "$DISTRO" in
        humble)
            set -- "$@" python3-flake8-docstrings python3-flake8-blind-except \
                python3-flake8-builtins python3-flake8-class-newline python3-flake8-comprehensions \
                python3-flake8-deprecated python3-flake8-import-order python3-flake8-quotes \
                python3-pytest-repeat python3-pytest-rerunfailures ;;
        jazzy|lyrical|rolling)
            set -- "$@" python3-mypy python3-pytest python3-pytest-mock python3-pytest-repeat \
                python3-pytest-rerunfailures python3-pytest-runner python3-pytest-timeout
            if [ "$DISTRO" = jazzy ]; then
                set -- "$@" python3-flake8-blind-except python3-flake8-class-newline python3-flake8-deprecated
            fi ;;
    esac
    apt_install "Install development tools for ROS 2 $DISTRO source builds" "$@"
    # shellcheck disable=SC2016
    run_user 'Verify the source-build tools' sh -c \
        'for tool in cc c++ cmake git rosdep vcs colcon; do command -v "$tool" || exit 1; done; rosdep --version && vcs --version && colcon --help'
    if [ "$DRY_RUN" -eq 1 ] || [ ! -e /etc/ros/rosdep/sources.list.d/20-default.list ]; then
        run_root 'Initialize rosdep system sources' rosdep init
    else
        say 'Using the existing rosdep sources. Existing configuration will not be overwritten.'
    fi
    run_user 'Update the developer rosdep cache' rosdep update --rosdistro "$DISTRO"
}

