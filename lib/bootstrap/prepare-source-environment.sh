prepare_source_environment() {
    # User caches must be writable by the developer, including when launched via sudo.
    # The child shell checks the selected developer's HOME.
    # shellcheck disable=SC2016
    run_user 'Check the developer home directory' sh -c \
        'test -d "$HOME" && test -w "$HOME" || { echo "Permission denied: HOME must be an existing writable directory" >&2; exit 1; }'
    if [ "$OS_IS_FEDORA" = 1 ]; then
        dnf_makecache 'Update the OS package indexes'
        # Fedora has no locale-gen; the language pack ships the UTF-8 locales.
        dnf_install 'Install prerequisite packages' ca-certificates curl glibc-langpack-en
        setup_repository_fedora
        dnf_makecache 'Update package indexes including ROS 2'
    else
        apt_update 'Update the OS package indexes'
        if [ "$OS_IS_UBUNTU" = 1 ]; then
            # software-properties-common provides add-apt-repository, which Ubuntu needs for Universe.
            apt_install 'Install prerequisite packages' ca-certificates curl locales software-properties-common
        else
            apt_install 'Install prerequisite packages' ca-certificates curl locales
        fi
        if [ "$OS_IS_DEBIAN" = 1 ]; then
            # Debian's locale-gen reads /etc/locale.gen only and ignores command-line locales.
            run_root 'Enable the UTF-8 locale in the locale list' sh -c \
                'grep -q "^en_US.UTF-8 " /etc/locale.gen || printf "en_US.UTF-8 UTF-8\n" >> /etc/locale.gen'
            run_root 'Generate the UTF-8 locale' locale-gen
        else
            run_root 'Generate the UTF-8 locale' locale-gen en_US.UTF-8
        fi
        # Keep setup diagnostics in C; the printed build steps activate the generated locale.
        if [ "$OS_IS_UBUNTU" = 1 ]; then
            run_root 'Enable Ubuntu Universe' add-apt-repository --yes --no-update universe
        fi
        setup_repository
        apt_update 'Update package indexes including ROS 2'
    fi
    if [ "$OS_IS_DEBIAN" = 1 ]; then
        say 'Debian is a source-only target: the official ROS 2 repository publishes development tools, not ros-<distro>-* packages.'
    fi
    if [ "$OS_IS_FEDORA" = 1 ]; then
        say 'Fedora is a source-only target: the official ROS 2 repository publishes development tools, not ros-<distro>-* packages.'
    fi
    if [ "$DISTRO" = humble ] && [ "$OS_IS_FEDORA" != 1 ]; then
        apt_install 'Upgrade systemd and udev packages on Ubuntu 22.04' \
            --only-upgrade systemd systemd-sysv udev libudev1 libsystemd0
    fi
    # Follow each distribution's official source-build prerequisites.
    if [ "$OS_IS_FEDORA" = 1 ]; then
        set -- cmake git python3-pip python3-pytest-cov ros-dev-tools
    else
        set -- build-essential cmake git python3-pip python3-pytest-cov ros-dev-tools
    fi
    case "$DISTRO" in
        humble)
            set -- "$@" python3-flake8-docstrings python3-flake8-blind-except \
                python3-flake8-builtins python3-flake8-class-newline python3-flake8-comprehensions \
                python3-flake8-deprecated python3-flake8-import-order python3-flake8-quotes \
                python3-pytest-repeat python3-pytest-rerunfailures ;;
        jazzy|lyrical|rolling)
            set -- "$@" python3-mypy python3-pytest python3-pytest-mock python3-pytest-repeat \
                python3-pytest-rerunfailures python3-pytest-timeout
            # Fedora 44 retired the deprecated pytest-runner package; Fedora 43 still publishes it.
            if [ "$OS_IS_FEDORA" != 1 ] || [ "$VERSION_ID" != 44 ]; then
                set -- "$@" python3-pytest-runner
            fi
            if [ "$DISTRO" = jazzy ]; then
                set -- "$@" python3-flake8-blind-except python3-flake8-class-newline python3-flake8-deprecated
            fi ;;
    esac
    if [ "$OS_IS_FEDORA" = 1 ]; then
        dnf_install "Install development tools for ROS 2 $DISTRO source builds" "$@"
    else
        apt_install "Install development tools for ROS 2 $DISTRO source builds" "$@"
    fi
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

