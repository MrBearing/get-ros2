prepare_source_environment() {
    # User caches must be writable by the developer, including when launched via sudo.
    # The child shell checks the selected developer's HOME.
    # shellcheck disable=SC2016
    run_user 'Check the developer home directory' sh -c \
        'test -d "$HOME" && test -w "$HOME" || { echo "Permission denied: HOME must be an existing writable directory" >&2; exit 1; }'
    if [ "$OS_IS_OPENSUSE" = 1 ]; then
        zypper_refresh 'Update the OS package indexes'
        # openSUSE ships no locale-gen, and its base images have no awk, compiler, or
        # Python. gawk restores the tool preflight uses, glibc-locale provides the UTF-8
        # locale the next steps export, and python3-pip supplies the ROS 2 developer
        # tools the distribution does not package. There is no ROS 2 repository to add.
        zypper_install 'Install prerequisite packages' \
            gawk glibc-locale ca-certificates curl cmake git make patch wget gcc gcc-c++ \
            python3 python3-devel python3-pip
    elif [ "$OS_IS_ARCH" = 1 ]; then
        pacman_refresh 'Update the OS package indexes'
        # Arch's base image has no compiler, Python, or make, and its locale file
        # ships every entry commented out like Debian's. glibc-locales provides the
        # UTF-8 locale the next steps export, and python-pip supplies the ROS 2
        # developer tools the distribution does not package. There is no ROS 2
        # repository to add.
        pacman_install 'Install prerequisite packages' \
            ca-certificates curl cmake git make patch wget gcc python python-pip glibc-locales
        # Arch's locale-gen reads /etc/locale.gen only and ignores command-line locales.
        run_root 'Enable the UTF-8 locale in the locale list' sh -c \
            'grep -q "^en_US.UTF-8 " /etc/locale.gen || printf "en_US.UTF-8 UTF-8\n" >> /etc/locale.gen'
        run_root 'Generate the UTF-8 locale' locale-gen
    elif [ "$OS_IS_ALPINE" = 1 ]; then
        apk_refresh 'Update the OS package indexes'
        # Alpine ships no locale-gen and has no locale archive to generate: musl treats
        # every locale as UTF-8, so the locale the next steps export needs no setup.
        # build-base provides the cc and c++ wrappers, and py3-pip supplies the ROS 2
        # developer tools the distribution does not package. There is no ROS 2
        # repository to add.
        apk_install 'Install prerequisite packages' \
            ca-certificates curl build-base cmake git make patch wget python3 python3-dev py3-pip
    elif [ "$OS_IS_FREEBSD" = 1 ]; then
        pkg_refresh 'Update the OS package indexes'
        # FreeBSD base ships clang (cc / c++), make, and patch but no Python, cmake,
        # or git, and its container images have no root certificate bundle. gmake is
        # the GNU make some ports of the ROS 2 closure expect. There is no locale
        # step: base ships every UTF-8 locale and there is no locale-gen. pip comes
        # from the interpreter itself because FreeBSD has no distribution-wide pip
        # package name that survives Python upgrades. There is no ROS 2 repository
        # to add.
        pkg_install 'Install prerequisite packages' \
            ca_root_nss curl wget cmake git gmake patch python3 sudo
        run_root 'Bootstrap pip in the system interpreter' python3 -m ensurepip --upgrade
        # mypy depends on the Rust-backed ast-serialize binding, which has no
        # FreeBSD wheel and cannot build under pip without a Rust toolchain, so
        # the ports collection supplies the type checker under the active Python
        # version's flavour. A dry run must not execute the interpreter, so it
        # prints the flavour placeholder instead.
        if [ "$DRY_RUN" -eq 1 ]; then
            FREEBSD_PYFLAVOUR=pyNN
        else
            FREEBSD_PYFLAVOUR=$(python3 -c 'import sys; print(f"py3{sys.version_info[1]}")')
        fi
        pkg_install 'Install the type checker from the ports collection' "$FREEBSD_PYFLAVOUR-mypy"
    elif [ "$OS_IS_FEDORA" = 1 ]; then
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
    if [ "$OS_IS_OPENSUSE" = 1 ]; then
        say 'openSUSE is an experimental source-only target: the official ROS 2 repository publishes no openSUSE packages, so every ROS 2 dependency is built from source.'
    fi
    if [ "$OS_IS_ARCH" = 1 ]; then
        say 'Arch Linux is an experimental source-only target: the official ROS 2 repository publishes no Arch Linux packages, so every ROS 2 dependency is built from source.'
    fi
    if [ "$OS_IS_ALPINE" = 1 ]; then
        say 'Alpine Linux is an experimental source-only target: the official ROS 2 repository publishes no Alpine Linux packages, so every ROS 2 dependency is built from source.'
    fi
    if [ "$OS_IS_FREEBSD" = 1 ]; then
        say 'FreeBSD is an experimental source-only target: the official ROS 2 repository publishes no FreeBSD packages, so every ROS 2 dependency is built from source.'
    fi
    if [ "$DISTRO" = humble ] && [ "$OS_IS_FEDORA" != 1 ] && [ "$OS_IS_OPENSUSE" != 1 ] && [ "$OS_IS_ARCH" != 1 ] && [ "$OS_IS_ALPINE" != 1 ] && [ "$OS_IS_FREEBSD" != 1 ]; then
        apt_install 'Upgrade systemd and udev packages on Ubuntu 22.04' \
            --only-upgrade systemd systemd-sysv udev libudev1 libsystemd0
    fi
    # Follow each distribution's official source-build prerequisites.
    if [ "$OS_IS_OPENSUSE" = 1 ] || [ "$OS_IS_ARCH" = 1 ] || [ "$OS_IS_ALPINE" = 1 ] || [ "$OS_IS_FREEBSD" = 1 ]; then
        # None of these distributions publishes ros-dev-tools, python3-pytest-* packages,
        # or the ROS 2 developer tools, so pip supplies them. The names are the PyPI ones.
        set -- rosdep vcstool colcon-core colcon-common-extensions colcon-ros
    elif [ "$OS_IS_FEDORA" = 1 ]; then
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
    if [ "$OS_IS_OPENSUSE" = 1 ] || [ "$OS_IS_ARCH" = 1 ] || [ "$OS_IS_ALPINE" = 1 ] || [ "$OS_IS_FREEBSD" = 1 ]; then
        # None of these distributions publishes the python3-* development packages, so pip
        # supplies the same tools under their PyPI names: python3-pytest-mock is
        # pytest-mock. Keep the rosdep key form for the coverage report first.
        collect_dev_tool_keys "$@"
        PY_TOOLS=''
        for PY_NAME in "$@"; do
            PY_TOOLS="$PY_TOOLS${PY_TOOLS:+ }${PY_NAME#python3-}"
        done
        # Package names contain no spaces or glob characters, so the split is safe.
        # shellcheck disable=SC2086
        set -- $PY_TOOLS
        # pip installs into the system interpreter, so every user's PATH finds the tools.
        run_root "Install development tools for ROS 2 $DISTRO source builds" \
            python3 -m pip install --quiet --no-input --break-system-packages \
            --root-user-action=ignore "$@"
    elif [ "$OS_IS_FEDORA" = 1 ]; then
        collect_dev_tool_keys "$@"
        dnf_install "Install development tools for ROS 2 $DISTRO source builds" "$@"
    else
        collect_dev_tool_keys "$@"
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
    report_rosdep_coverage
}

