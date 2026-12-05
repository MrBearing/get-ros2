#!/usr/bin/env bash
# Isolated source-setup tests; never modify the host's APT or rosdep configuration.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
installer=$(realpath "${1:-$directory/../setup-source.sh}")
root=$(mktemp -d /tmp/get-ros2-source-tests.tlS404.XXXXXXXX)
trap 'rm -r -- "$root"' EXIT
mkdir "$root/bin" "$root/home"
export TEST_SOURCE_ROOT=$root HOME=$root/home
unset SUDO_USER SUDO_UID ROS_DISTRO AMENT_PREFIX_PATH CMAKE_PREFIX_PATH GET_ROS2_DISTRO GET_ROS2_VARIANT
cat > "$root/bin/mock" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=/dev/null
source "$TEST_SOURCE_ROOT/config"
name=${0##*/}
printf '%s %s\n' "$name" "$*" >> "$TEST_SOURCE_ROOT/calls"
if [[ $name == "$FAIL_TOOL" && $* == *"$FAIL_MATCH"* ]]; then
    printf '%s\n' "$FAIL_TEXT" >&2
    exit 28
fi
case "$name" in
    uname)
        if [[ $1 == -m ]]; then
            if [[ $KERNEL == FreeBSD ]]; then
                # FreeBSD's uname -m reports the kernel port names as-is.
                echo "$ARCH"
            else
                case $ARCH in amd64) echo x86_64 ;; arm64) echo aarch64 ;; *) echo "$ARCH" ;; esac
            fi
        else
            echo "$KERNEL"
        fi ;;
    dpkg) if [[ $* == --print-architecture ]]; then echo "$ARCH"; fi ;;
    dpkg-query)
        [[ $EXISTING_APT == 1 ]] || exit 1
        if [[ $* == *'${Version}'* ]]; then echo "$APT_VERSION"; else echo installed; fi ;;
    rpm)
        [[ $* == '-q ros2-release' ]] || exit 1
        [[ $EXISTING_RPM == 1 ]] || exit 1 ;;
    dnf)
        [[ $LC_ALL == C && $DEBIAN_FRONTEND == noninteractive ]]
        [[ -z $(cat) ]] ;;
    zypper)
        [[ $LC_ALL == C && $DEBIAN_FRONTEND == noninteractive ]]
        [[ -z $(cat) ]] ;;
    pacman)
        [[ $LC_ALL == C && $DEBIAN_FRONTEND == noninteractive ]]
        [[ -z $(cat) ]] ;;
    apk)
        [[ $LC_ALL == C && $DEBIAN_FRONTEND == noninteractive ]]
        [[ -z $(cat) ]] ;;
    pkg)
        [[ $LC_ALL == C && $DEBIAN_FRONTEND == noninteractive ]]
        [[ -z $(cat) ]] ;;
    id)
        if [[ $1 == -un ]]; then echo developer
        elif [[ $# == 2 ]]; then echo 1000
        else echo "$USER_ID"; fi ;;
    getent) printf 'developer:x:1000:1000::%s/home:/bin/sh\n' "$TEST_SOURCE_ROOT" ;;
    runuser) [[ $1 == -u && $2 == developer && $3 == -- ]]; shift 3; exec "$@" ;;
    sudo) [[ $* != '-n -v' ]] || exit 0; [[ $1 == -n ]]; shift; exec "$@" ;;
    curl)
        while [[ $1 != --output ]]; do shift; done
        printf 'test repository package\n' > "$2" ;;
    apt-get)
        [[ $LC_ALL == C && $DEBIAN_FRONTEND == noninteractive ]]
        [[ -z $(cat) ]]
        [[ $* != *install* || $* == *--no-remove* ]] ;;
    rosdep)
        case "$1" in
            init) touch "$TEST_SOURCE_ROOT/rosdep-default.list" ;;
            update) [[ $HOME == "$TEST_SOURCE_ROOT/home" ]]; [[ -z ${ROS_HOME:-} ]]; touch "$HOME/cache-updated" ;;
            --version) echo 'rosdep test version' ;;
            db)
                # rosdep db prints "<key> -> <packages>" for the keys the OS has entries for.
                [[ $2 == --os=* ]] || exit 9
                if [[ $DB_FAIL == 1 ]]; then exit 3; fi
                for db_key in $DB_KEYS; do
                    if [[ $db_key == "$DB_DROP" ]]; then continue; fi
                    printf '%s -> %s\n' "$db_key" "$db_key"
                done ;;
            *) exit 99 ;;
        esac ;;
    cc|c++|cmake|git|vcs|colcon|locale-gen|add-apt-repository) ;;
    python3)
        # FreeBSD derives the ports flavour from the active interpreter.
        if [[ $1 == -c ]]; then echo pyNN; fi ;;
    *) exit 99 ;;
esac
MOCK
chmod +x "$root/bin/mock"
for tool in uname dpkg dpkg-query rpm dnf zypper pacman apk pkg id getent runuser sudo curl apt-get rosdep cc c++ cmake git vcs colcon locale-gen add-apt-repository python3; do ln -s mock "$root/bin/$tool"; done
export PATH="$root/bin:$PATH"
sha=$(printf 'test repository package\n' | sha256sum); sha=${sha%% *}
sed -E -e "s|/etc/os-release|$root/os-release|g" \
    -e "s|/etc/ros/rosdep/sources.list.d/20-default.list|$root/rosdep-default.list|g" \
    -e "s|/etc/apt/sources.list.d/ros2.sources|$root/ros2.sources|g" \
    -e "s|/etc/yum.repos.d/ros2.repo|$root/ros2.repo|g" \
    -e "s|/etc/locale.gen|$root/locale.gen|g" \
    -e "s|/tmp/get-ros2-source\.|$root/run.|g" \
    -e "s/(BOOTSTRAP_SHA256[A-Z_]*)=[a-f0-9]{64}/\\1=$sha/g" "$installer" > "$root/setup.sh"
reset() {
    cat > "$root/config" <<'CONFIG'
KERNEL=Linux
ARCH=amd64
USER_ID=1000
EXISTING_APT=0
EXISTING_RPM=0
APT_VERSION=1.3.0~resolute
FAIL_TOOL=''
FAIL_MATCH=''
FAIL_TEXT='Connection timed out'
DB_KEYS='cmake git python3-pip python3-pytest-cov python3-mypy python3-pytest python3-pytest-mock python3-pytest-timeout python3-flake8-docstrings python3-flake8-blind-except python3-flake8-builtins python3-flake8-class-newline python3-flake8-comprehensions python3-flake8-deprecated python3-flake8-import-order python3-flake8-quotes'
DB_DROP=''
DB_FAIL=0
CONFIG
    printf '%s\n' "$@" >> "$root/config"
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$root/os-release"
    printf 'Suites: resolute\n' > "$root/ros2.sources"
    # Fedora's repository file keeps $releasever and $basearch literal.
    cat > "$root/ros2.repo" <<'REPO'
[ros2]
name=ROS 2 - $basearch
enabled=1
baseurl=http://packages.ros.org/ros2/fedora/$releasever/$basearch/
gpgcheck=0
repo_gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-ROS2
REPO
    # Debian ships this file with every locale commented out.
    printf '# en_US.UTF-8 UTF-8\n' > "$root/locale.gen"
    find "$root" -maxdepth 1 -name 'run.*' -type d -exec rm -r -- {} +
    rm -f "$root/rosdep-default.list" "$HOME/cache-updated"
    : > "$root/calls"
}
run() {
    local expected=$1 status=0
    shift
    : > "$root/calls"
    timeout 30s setsid --wait "$@" </dev/null > "$root/stdout" 2> "$root/stderr" || status=$?
    [[ $status == "$expected" ]] || { cat "$root/stdout" "$root/stderr" >&2; echo "Expected $expected, got $status" >&2; exit 1; }
}
contains() { grep -Fq -- "$2" "$root/$1" || { cat "$root/$1" >&2; echo "Missing: $2" >&2; exit 1; }; }
absent() { if grep -Fq -- "$2" "$root/$1"; then cat "$root/$1" >&2; exit 1; fi; }
# The coverage report must stay read-only: rosdep db is the only verb it may use.
report_is_read_only() {
    absent calls 'rosdep install'
    absent calls 'rosdep keys'
    absent calls 'rosdep resolve'
    absent calls 'rosdep check'
}
# Development tool keys rosdistro can resolve, per distribution. The pip and colcon
# names, build-essential, ros-dev-tools, and the retired pytest packages have no
# rosdep rule on any operating system, so the report skips them.
tool_count_for() {
    case "$1" in
        humble) echo 12 ;;
        jazzy) echo 11 ;;
        lyrical | rolling) echo 8 ;;
    esac
}
# The pip-based targets install rosdep, vcstool, and colcon under their PyPI names,
# which no rosdep rule covers, so only the python3-* keys are counted: mypy, pytest,
# pytest-mock, and pytest-timeout.
pip_tool_count_for() {
    case "$1" in
        lyrical | rolling) echo 4 ;;
    esac
}
count=0
pass() { count=$((count+1)); printf 'ok %s - %s\n' "$count" "$*"; }
# Expected hints come from the script under test, so the shared failure fixtures
# stay valid for every installer even when their wording differs.
hints=$(awk -F"'" '/FAILURE_CODE=/{code=$0; sub(/^.*FAILURE_CODE=/,"",code)}
    /FAILURE_HINT=/{printf "%s\t%s\n", code, $2}' "$installer")
hint_for() { printf '%s\n' "$hints" | awk -F'\t' -v code="$1" '$1 == code { print $2; exit }'; }
# The first apt step names the OS, so derive it from the script under test.
first_step=$(sed -n "s/^ *apt_update '\([^']*\)'.*/\1/p" "$installer" | sed -n 1p)
[[ -n $first_step ]] || { echo 'No apt_update step found in the script under test' >&2; exit 1; }
# /bin/dash is absent from RHEL-family images, so test it only when installed.
shells=(/bin/bash)
[[ -x /bin/dash ]] && shells=(/bin/dash /bin/bash)
for shell in "${shells[@]}"; do
    for spec in '22.04 jammy humble' '24.04 noble jazzy' '26.04 resolute lyrical' '26.04 resolute rolling'; do
        read -r version codename distro <<< "$spec"
        for arch in amd64 arm64; do
            reset "ARCH=$arch"
            printf 'ID=ubuntu\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "$version" "$codename" > "$root/os-release"
            run 0 "$shell" "$root/setup.sh" --yes --distro "$distro"
            contains calls 'ros-dev-tools'
            contains calls "rosdep update --rosdistro $distro"
            contains stdout "ROS 2 $distro source-build environment setup completed."
            contains calls 'locale-gen en_US.UTF-8'
            contains stdout 'export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8'
            absent calls "ros-$distro-desktop"
            absent calls 'vcs import'
            absent calls 'colcon build'
            [[ -f $HOME/cache-updated ]]
            if [[ $distro == humble ]]; then contains calls python3-flake8-quotes; fi
            if [[ $distro == jazzy ]]; then contains calls python3-flake8-deprecated; fi
            if [[ $distro == lyrical || $distro == rolling ]]; then absent calls python3-flake8; fi
            contains stdout "https://raw.githubusercontent.com/ros2/ros2/$distro/ros2.repos"
            contains stdout "rosdep install --from-paths src --ignore-src --rosdistro $distro"
            # rosdep keys Ubuntu by codename, and the mock database covers every key
            # setup installs for this distribution.
            tool_count=$(tool_count_for "$distro")
            contains calls "rosdep db --os=ubuntu:$codename"
            contains stdout "rosdep coverage for ubuntu:$codename: $tool_count of $tool_count development tool keys resolve."
            report_is_read_only
            pass "$shell / $version / $arch / $distro"
        done
    done
    for arch in amd64 arm64; do
        reset "ARCH=$arch"
        run 0 env ROS_DISTRO=jazzy "$shell" "$root/setup.sh" --yes
        contains calls 'rosdep update --rosdistro rolling'
        contains stdout 'ros2_rolling'
        contains stdout 'Rolling tracks ongoing development'
        contains stdout 'UNOFFICIAL'
        contains stdout 'WITHOUT WARRANTY'
        pass "Rolling default ignores inherited ROS_DISTRO: $shell / $arch"
    done
    for spec in '22.04 jammy humble' '24.04 noble jazzy'; do
        read -r version codename distro <<< "$spec"
        for selection in default explicit; do
            reset
            printf 'ID=ubuntu\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "$version" "$codename" > "$root/os-release"
            arguments=(--yes)
            [[ $selection != explicit ]] || arguments+=(--distro rolling)
            run 3 "$shell" "$root/setup.sh" "${arguments[@]}"
            contains stderr "explicitly select --distro $distro"
            absent calls apt-get
            absent calls sudo
            absent calls rosdep
            pass "Rolling rejects unsupported Ubuntu before changes: $shell / $version / $selection"
        done
    done
    for spec in '13 trixie rolling' '13 trixie lyrical' '12 bookworm jazzy'; do
        read -r version codename distro <<< "$spec"
        for arch in amd64 arm64; do
            reset "ARCH=$arch"
            printf 'ID=debian\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "$version" "$codename" > "$root/os-release"
            printf 'Suites: %s\n' "$codename" > "$root/ros2.sources"
            run 0 "$shell" "$root/setup.sh" --yes --distro "$distro"
            contains stdout "Detected: Debian $version ($codename) / $arch"
            contains calls "ros2-apt-source_1.3.0.${codename}_all.deb"
            contains calls 'ros-dev-tools'
            contains calls "rosdep update --rosdistro $distro"
            contains stdout 'Enable the UTF-8 locale in the locale list'
            contains calls 'locale-gen'
            absent calls 'locale-gen en_US.UTF-8'
            grep -q '^en_US.UTF-8 UTF-8$' "$root/locale.gen" || { cat "$root/locale.gen"; echo 'Missing en_US.UTF-8 locale entry' >&2; exit 1; }
            contains stdout "ROS 2 $distro source-build environment setup completed."
            contains stdout 'Debian is a source-only target'
            contains stdout "https://raw.githubusercontent.com/ros2/ros2/$distro/ros2.repos"
            contains calls "rosdep db --os=debian:$codename"
            tool_count=$(tool_count_for "$distro")
            contains stdout "rosdep coverage for debian:$codename: $tool_count of $tool_count development tool keys resolve."
            report_is_read_only
            absent calls 'add-apt-repository'
            absent calls 'software-properties-common'
            absent calls "ros-$distro-desktop"
            absent calls 'vcs import'
            absent calls 'colcon build'
            [[ -f $HOME/cache-updated ]]
            if [[ $codename == trixie ]]; then contains calls python3-mypy; fi
            if [[ $codename == bookworm ]]; then contains calls python3-flake8-deprecated; fi
            pass "Debian source setup: $shell / $version / $arch / $distro"
        done
    done
    for spec in '12 bookworm rolling' '12 bookworm lyrical' '13 trixie humble' '13 trixie jazzy'; do
        read -r version codename distro <<< "$spec"
        reset
        printf 'ID=debian\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "$version" "$codename" > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro "$distro"
        contains stderr 'ERROR E_DISTRO:'
        absent calls apt-get
        pass "Debian rejects an unsupported distribution: $shell / $codename / $distro"
    done
    for selection in default explicit; do
        reset
        printf 'ID=debian\nVERSION_ID=12\nVERSION_CODENAME=bookworm\n' > "$root/os-release"
        arguments=(--yes)
        [[ $selection != explicit ]] || arguments+=(--distro rolling)
        run 3 "$shell" "$root/setup.sh" "${arguments[@]}"
        contains stderr 'Rolling source setup requires Debian 13 (trixie)'
        contains stderr 'explicitly select --distro jazzy'
        absent calls apt-get
        pass "Rolling rejects Debian 12 before changes: $shell / $selection"
    done
    for spec in '44 rolling' '44 lyrical' '43 lyrical'; do
        read -r version distro <<< "$spec"
        for arch in x86_64 aarch64; do
            reset "ARCH=$arch"
            printf 'ID=fedora\nVERSION_ID=%s\n' "$version" > "$root/os-release"
            run 0 "$shell" "$root/setup.sh" --yes --distro "$distro"
            contains stdout "Detected: Fedora $version / $arch"
            contains calls 'ros2-release-1.3.0-1.fc.noarch.rpm'
            contains calls 'dnf -y install'
            contains calls 'dnf -y makecache'
            contains calls 'ros-dev-tools'
            contains calls 'glibc-langpack-en'
            contains calls "rosdep update --rosdistro $distro"
            contains stdout 'Fedora is a source-only target'
            contains stdout "ROS 2 $distro source-build environment setup completed."
            contains calls "rosdep db --os=fedora:$version"
            tool_count=$(tool_count_for "$distro")
            contains stdout "rosdep coverage for fedora:$version: $tool_count of $tool_count development tool keys resolve."
            report_is_read_only
            contains stdout "https://raw.githubusercontent.com/ros2/ros2/$distro/ros2.repos"
            absent calls 'locale-gen'
            absent calls 'apt-get'
            absent calls 'dpkg'
            absent calls 'add-apt-repository'
            absent calls 'software-properties-common'
            absent calls 'build-essential'
            absent calls "ros-$distro-desktop"
            absent calls 'vcs import'
            absent calls 'colcon build'
            [[ -f $HOME/cache-updated ]]
            if [[ $distro == lyrical || $distro == rolling ]]; then absent calls python3-flake8; fi
            # Fedora 44 retired pytest-runner; Fedora 43 still publishes it.
            if [[ $version == 44 ]]; then
                absent calls python3-pytest-runner
            else
                contains calls python3-pytest-runner
            fi
            pass "Fedora source setup: $shell / $version / $arch / $distro"
        done
    done
    for spec in '44 humble' '44 jazzy' '43 rolling' '43 humble' '43 jazzy'; do
        read -r version distro <<< "$spec"
        reset
        printf 'ID=fedora\nVERSION_ID=%s\n' "$version" > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro "$distro"
        contains stderr 'ERROR E_DISTRO:'
        absent calls dnf
        pass "Fedora rejects an unsupported distribution: $shell / $version / $distro"
    done
    for selection in default explicit; do
        reset
        printf 'ID=fedora\nVERSION_ID=43\n' > "$root/os-release"
        arguments=(--yes)
        [[ $selection != explicit ]] || arguments+=(--distro rolling)
        run 3 "$shell" "$root/setup.sh" "${arguments[@]}"
        contains stderr 'Rolling source setup requires Fedora 44'
        contains stderr 'explicitly select --distro lyrical'
        absent calls dnf
        pass "Rolling rejects Fedora 43 before changes: $shell / $selection"
    done
    for version in 41 42 45; do
        reset
        printf 'ID=fedora\nVERSION_ID=%s\n' "$version" > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro lyrical
        contains stderr 'ERROR E_OS:'
        absent calls dnf
        pass "Fedora rejects an unsupported release: $shell / $version"
    done
    # openSUSE has no official ROS 2 repository at all, so the installer must add no
    # repository package and must supply the developer tools through pip.
    for spec in 'opensuse-tumbleweed|20260101|tumbleweed|openSUSE Tumbleweed (experimental)|rolling' \
        'opensuse-tumbleweed|20260101|tumbleweed|openSUSE Tumbleweed (experimental)|lyrical' \
        'opensuse-leap|16.1|16.1|openSUSE Leap 16.1 (experimental)|lyrical'; do
        IFS='|' read -r os_id version release label distro <<< "$spec"
        for arch in x86_64 aarch64; do
            reset "ARCH=$arch"
            printf 'ID=%s\nVERSION_ID=%s\n' "$os_id" "$version" > "$root/os-release"
            run 0 "$shell" "$root/setup.sh" --yes --distro "$distro"
            contains stdout "Detected: $label / $arch"
            contains calls 'zypper --non-interactive -q refresh'
            contains calls 'zypper --non-interactive -q install -y gawk glibc-locale'
            contains calls 'python3 -m pip install --quiet --no-input --break-system-packages'
            contains calls 'pip install --quiet --no-input --break-system-packages --root-user-action=ignore rosdep vcstool colcon-core colcon-common-extensions colcon-ros'
            contains calls "rosdep update --rosdistro $distro"
            contains stdout 'openSUSE is an experimental source-only target'
            contains stdout "ROS 2 $distro source-build environment setup completed."
            # The report uses the openSUSE release rosdep is queried with, and the mock
            # database covers every python3-* key pip installs.
            tool_count=$(pip_tool_count_for "$distro")
            contains calls "rosdep db --os=opensuse:$release"
            contains stdout "rosdep coverage for opensuse:$release: $tool_count of $tool_count development tool keys resolve."
            report_is_read_only
            contains stdout "https://raw.githubusercontent.com/ros2/ros2/$distro/ros2.repos"
            # PyPI names replace the distribution packages openSUSE does not publish.
            contains calls 'mypy pytest pytest-mock pytest-repeat pytest-rerunfailures pytest-timeout pytest-runner'
            absent calls python3-mypy
            absent calls python3-pytest
            absent calls 'locale-gen'
            absent calls 'apt-get'
            absent calls 'dpkg'
            absent calls dnf
            absent calls 'add-apt-repository'
            absent calls 'ros2-release'
            absent calls 'ros-dev-tools'
            absent calls 'build-essential'
            absent calls "ros-$distro-desktop"
            absent calls 'vcs import'
            absent calls 'colcon build'
            [[ -f $HOME/cache-updated ]]
            pass "openSUSE source setup: $shell / $release / $arch / $distro"
        done
    done
    for spec in 'opensuse-tumbleweed|20260101|tumbleweed|humble' 'opensuse-tumbleweed|20260101|tumbleweed|jazzy' \
        'opensuse-leap|16.1|16.1|rolling' 'opensuse-leap|16.1|16.1|humble' 'opensuse-leap|16.1|16.1|jazzy'; do
        IFS='|' read -r os_id version release distro <<< "$spec"
        reset
        printf 'ID=%s\nVERSION_ID=%s\n' "$os_id" "$version" > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro "$distro"
        contains stderr 'ERROR E_DISTRO:'
        absent calls zypper
        pass "openSUSE rejects an unsupported distribution: $shell / $release / $distro"
    done
    for selection in default explicit; do
        reset
        printf 'ID=opensuse-leap\nVERSION_ID=16.1\n' > "$root/os-release"
        arguments=(--yes)
        [[ $selection != explicit ]] || arguments+=(--distro rolling)
        run 3 "$shell" "$root/setup.sh" "${arguments[@]}"
        contains stderr 'Rolling source setup requires openSUSE Tumbleweed'
        contains stderr 'explicitly select --distro lyrical'
        absent calls zypper
        pass "Rolling rejects openSUSE Leap 16.1 before changes: $shell / $selection"
    done
    reset
    printf 'ID=opensuse-leap\nVERSION_ID=15.6\n' > "$root/os-release"
    run 3 "$shell" "$root/setup.sh" --yes --distro lyrical
    contains stderr 'ERROR E_OS:'
    contains stderr 'openSUSE Leap 15.x has no supported ROS 2 source-build target'
    absent calls zypper
    pass "openSUSE Leap 15.6 is rejected as end of life: $shell"
    for version in 15.5 16.0 16.2; do
        reset
        printf 'ID=opensuse-leap\nVERSION_ID=%s\n' "$version" > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro lyrical
        contains stderr 'ERROR E_OS:'
        absent calls zypper
        pass "openSUSE rejects an unsupported release: $shell / $version"
    done
    # Arch Linux has no official ROS 2 repository at all and publishes none of the
    # python3-* development packages, so pip supplies the developer tools.
    for distro in rolling lyrical; do
        for arch in x86_64 aarch64; do
            reset "ARCH=$arch"
            printf 'ID=arch\nVERSION_ID=20261130.0.633059\n' > "$root/os-release"
            run 0 "$shell" "$root/setup.sh" --yes --distro "$distro"
            contains stdout "Detected: Arch Linux (experimental) / $arch"
            contains calls 'pacman -Sy --noconfirm'
            contains calls 'pacman -S --needed --noconfirm ca-certificates curl cmake git make patch wget gcc python python-pip glibc-locales'
            contains calls 'python3 -m pip install --quiet --no-input --break-system-packages'
            contains calls 'pip install --quiet --no-input --break-system-packages --root-user-action=ignore rosdep vcstool colcon-core colcon-common-extensions colcon-ros'
            contains calls "rosdep update --rosdistro $distro"
            contains stdout 'Arch Linux is an experimental source-only target'
            contains stdout "ROS 2 $distro source-build environment setup completed."
            tool_count=$(pip_tool_count_for "$distro")
            contains calls 'rosdep db --os=arch:arch'
            contains stdout "rosdep coverage for arch:arch: $tool_count of $tool_count development tool keys resolve."
            report_is_read_only
            contains stdout "https://raw.githubusercontent.com/ros2/ros2/$distro/ros2.repos"
            # Arch's locale-gen reads /etc/locale.gen only, like Debian's.
            contains stdout 'Enable the UTF-8 locale in the locale list'
            contains calls 'locale-gen'
            absent calls 'locale-gen en_US.UTF-8'
            grep -q '^en_US.UTF-8 UTF-8$' "$root/locale.gen" || { cat "$root/locale.gen"; echo 'Missing en_US.UTF-8 locale entry' >&2; exit 1; }
            # PyPI names replace the distribution packages Arch does not publish.
            contains calls 'mypy pytest pytest-mock pytest-repeat pytest-rerunfailures pytest-timeout pytest-runner'
            absent calls python3-mypy
            absent calls python3-pytest
            absent calls 'apt-get'
            absent calls 'dpkg'
            absent calls dnf
            absent calls zypper
            absent calls rpm
            absent calls 'add-apt-repository'
            absent calls 'ros2-apt-source'
            absent calls 'ros2-release'
            absent calls 'ros-dev-tools'
            absent calls 'build-essential'
            absent calls "ros-$distro-desktop"
            absent calls 'vcs import'
            absent calls 'colcon build'
            [[ -f $HOME/cache-updated ]]
            pass "Arch Linux source setup: $shell / $arch / $distro"
        done
    done
    for distro in humble jazzy; do
        reset
        printf 'ID=arch\nVERSION_ID=20261130.0.633059\n' > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro "$distro"
        contains stderr 'ERROR E_DISTRO:'
        absent calls pacman
        pass "Arch Linux rejects an unsupported distribution: $shell / $distro"
    done
    # Alpine Linux publishes no ROS 2 packages and none of the python3-* development
    # packages, so pip supplies the developer tools. musl treats every locale as UTF-8
    # and ships no locale-gen, so setup must not touch the locale at all.
    for distro in rolling lyrical; do
        for arch in x86_64 aarch64; do
            reset "ARCH=$arch"
            printf 'ID=alpine\nVERSION_ID=3.25.0\n' > "$root/os-release"
            run 0 "$shell" "$root/setup.sh" --yes --distro "$distro"
            contains stdout "Detected: Alpine Linux 3.25 (experimental) / $arch"
            contains calls 'apk update --no-cache'
            contains calls 'apk add --no-cache --quiet ca-certificates curl build-base cmake git make patch wget python3 python3-dev py3-pip'
            contains calls 'python3 -m pip install --quiet --no-input --break-system-packages'
            contains calls 'pip install --quiet --no-input --break-system-packages --root-user-action=ignore rosdep vcstool colcon-core colcon-common-extensions colcon-ros'
            contains calls "rosdep update --rosdistro $distro"
            contains stdout 'Alpine Linux is an experimental source-only target'
            contains stdout "ROS 2 $distro source-build environment setup completed."
            # rosdep keys Alpine by the two-component version, not the patch version.
            tool_count=$(pip_tool_count_for "$distro")
            contains calls 'rosdep db --os=alpine:3.25'
            contains stdout "rosdep coverage for alpine:3.25: $tool_count of $tool_count development tool keys resolve."
            report_is_read_only
            contains stdout "https://raw.githubusercontent.com/ros2/ros2/$distro/ros2.repos"
            # PyPI names replace the distribution packages Alpine does not publish.
            contains calls 'mypy pytest pytest-mock pytest-repeat pytest-rerunfailures pytest-timeout pytest-runner'
            absent calls python3-mypy
            absent calls python3-pytest
            # musl has no locale archive to generate.
            absent calls 'locale-gen'
            absent stdout 'Enable the UTF-8 locale in the locale list'
            absent calls 'apt-get'
            absent calls 'dpkg'
            absent calls dnf
            absent calls zypper
            absent calls pacman
            absent calls rpm
            absent calls 'add-apt-repository'
            absent calls 'ros2-apt-source'
            absent calls 'ros2-release'
            absent calls 'ros-dev-tools'
            absent calls 'build-essential'
            absent calls "ros-$distro-desktop"
            absent calls 'vcs import'
            absent calls 'colcon build'
            [[ -f $HOME/cache-updated ]]
            pass "Alpine Linux source setup: $shell / $arch / $distro"
        done
    done
    for distro in humble jazzy; do
        reset
        printf 'ID=alpine\nVERSION_ID=3.25.0\n' > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro "$distro"
        contains stderr 'ERROR E_DISTRO:'
        absent calls apk
        pass "Alpine Linux rejects an unsupported distribution: $shell / $distro"
    done
    # 3.24 was the supported release until Alpine Linux 3.25 replaced it.
    reset
    printf 'ID=alpine\nVERSION_ID=3.24.4\n' > "$root/os-release"
    run 3 "$shell" "$root/setup.sh" --yes --distro lyrical
    contains stderr 'ERROR E_OS:'
    contains stderr 'Alpine Linux 3.24 is no longer the supported Alpine Linux release'
    absent calls apk
    pass "Alpine Linux 3.24 is rejected as end of life: $shell"
    for version in 3.20 3.21 3.22 3.23 3.26 3.26.0_alpha20261201; do
        reset
        printf 'ID=alpine\nVERSION_ID=%s\n' "$version" > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro lyrical
        contains stderr 'ERROR E_OS:'
        absent calls apk
        pass "Alpine Linux rejects an unsupported release: $shell / $version"
    done
    reset
    printf 'ID=alpine\nVERSION_ID=edge\n' > "$root/os-release"
    run 3 "$shell" "$root/setup.sh" --yes --distro lyrical
    contains stderr 'ERROR E_OS:'
    contains stderr 'Alpine Linux edge and pre-release versions are not supported'
    absent calls apk
    pass "Alpine Linux edge is rejected: $shell"
    # FreeBSD publishes no ROS 2 packages and none of the python3-* development
    # packages, so pip (bootstrapped with ensurepip) supplies the developer tools.
    # Base ships every UTF-8 locale and no locale-gen, so setup must not touch
    # the locale at all. uname -m reports amd64/arm64 rather than the Linux names.
    for distro in rolling lyrical; do
        for arch in amd64 arm64; do
            reset "KERNEL=FreeBSD" "ARCH=$arch"
            printf 'ID=freebsd\nVERSION_ID=15.1\n' > "$root/os-release"
            run 0 "$shell" "$root/setup.sh" --yes --distro "$distro"
            contains stdout "Detected: FreeBSD 15.1 (experimental) / $arch"
            contains calls 'pkg update --quiet'
            contains calls 'pkg install -y --quiet ca_root_nss curl wget cmake git gmake patch python3 sudo'
            contains calls 'python3 -m ensurepip --upgrade'
            # The mock interpreter reports pyNN, so the ports type checker name is derived.
            contains calls 'pkg install -y --quiet pyNN-mypy'
            contains calls 'python3 -m pip install --quiet --no-input --break-system-packages'
            contains calls 'pip install --quiet --no-input --break-system-packages --root-user-action=ignore rosdep vcstool colcon-core colcon-common-extensions colcon-ros'
            contains calls "rosdep update --rosdistro $distro"
            contains stdout 'FreeBSD is an experimental source-only target'
            contains stdout "ROS 2 $distro source-build environment setup completed."
            # rosdep keys FreeBSD by its two-component version.
            tool_count=$(pip_tool_count_for "$distro")
            contains calls 'rosdep db --os=freebsd:15.1'
            contains stdout "rosdep coverage for freebsd:15.1: $tool_count of $tool_count development tool keys resolve."
            report_is_read_only
            contains stdout "https://raw.githubusercontent.com/ros2/ros2/$distro/ros2.repos"
            # PyPI names replace the distribution packages FreeBSD does not publish.
            contains calls 'mypy pytest pytest-mock pytest-repeat pytest-rerunfailures pytest-timeout pytest-runner'
            absent calls python3-mypy
            absent calls python3-pytest
            # FreeBSD base has no locale archive to generate.
            absent calls 'locale-gen'
            absent stdout 'Enable the UTF-8 locale in the locale list'
            absent calls 'apt-get'
            absent calls 'dpkg'
            absent calls dnf
            absent calls zypper
            absent calls pacman
            absent calls apk
            absent calls rpm
            absent calls 'add-apt-repository'
            absent calls 'ros2-apt-source'
            absent calls 'ros2-release'
            absent calls 'ros-dev-tools'
            absent calls 'build-essential'
            absent calls "ros-$distro-desktop"
            absent calls 'vcs import'
            absent calls 'colcon build'
            [[ -f $HOME/cache-updated ]]
            pass "FreeBSD source setup: $shell / $arch / $distro"
        done
    done
    for distro in humble jazzy; do
        reset "KERNEL=FreeBSD"
        printf 'ID=freebsd\nVERSION_ID=15.1\n' > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro "$distro"
        contains stderr 'ERROR E_DISTRO:'
        absent calls pkg
        pass "FreeBSD rejects an unsupported distribution: $shell / $distro"
    done
    for version in 13.4 14.4 15.2 16.0; do
        reset "KERNEL=FreeBSD"
        printf 'ID=freebsd\nVERSION_ID=%s\n' "$version" > "$root/os-release"
        run 3 "$shell" "$root/setup.sh" --yes --distro lyrical
        contains stderr 'ERROR E_OS:'
        absent calls pkg
        pass "FreeBSD rejects an unsupported release: $shell / $version"
    done
    # A patch version stays on the 15.1 row through the prefix match.
    reset "KERNEL=FreeBSD"
    printf 'ID=freebsd\nVERSION_ID=15.1.2\n' > "$root/os-release"
    run 0 "$shell" "$root/setup.sh" --yes --distro lyrical
    contains stdout 'Detected: FreeBSD 15.1 (experimental) / amd64'
    pass "FreeBSD patch version matches the prefix row: $shell"
    # The coverage report is a report: a key rosdep cannot resolve must be named
    # without changing what setup installs, and a rosdep failure must not stop setup.
    reset 'DB_DROP=python3-pytest-timeout'
    run 0 "$shell" "$root/setup.sh" --yes
    contains stdout 'rosdep coverage for ubuntu:resolute: 7 of 8 development tool keys resolve.'
    contains stdout 'rosdep has no entry for these setup tool keys on ubuntu:resolute: python3-pytest-timeout.'
    contains stdout 'A workspace '"'"'rosdep install'"'"' stops on any key rosdep cannot resolve for this OS.'
    contains stdout 'ROS 2 rolling source-build environment setup completed.'
    contains calls 'ros-dev-tools'
    report_is_read_only
    pass "coverage report names an uncovered key: $shell"
    reset 'DB_DROP=python3-pytest-timeout' 'DB_FAIL=0'
    printf 'ID=alpine\nVERSION_ID=3.25.0\n' > "$root/os-release"
    run 0 "$shell" "$root/setup.sh" --yes
    contains stdout 'rosdep coverage for alpine:3.25: 3 of 4 development tool keys resolve.'
    contains stdout 'rosdep has no entry for these setup tool keys on alpine:3.25: python3-pytest-timeout.'
    contains calls 'pip install --quiet --no-input --break-system-packages --root-user-action=ignore'
    contains stdout 'ROS 2 rolling source-build environment setup completed.'
    report_is_read_only
    pass "coverage report names an uncovered pip tool key: $shell"
    reset 'DB_FAIL=1'
    run 0 "$shell" "$root/setup.sh" --yes
    contains stdout 'The rosdep coverage report for ubuntu:resolute was unavailable (exit 3). Setup is unaffected.'
    contains stdout 'ROS 2 rolling source-build environment setup completed.'
    absent stdout 'development tool keys resolve'
    report_is_read_only
    pass "coverage report failure does not stop setup: $shell"
    for answer in y yes no empty invalid eof; do
        reset
        # Reuse the terminal driver with this script's completion message.
        sed 's/{installation completed\.}/{source-build environment setup completed.}/' "$directory/confirm.exp" > "$root/confirm.exp"
        run 0 expect "$root/confirm.exp" "$root" "$root/setup.sh" "$shell" "$answer"
        pass "consent: $shell / $answer"
    done
done
reset
run 0 sh "$root/setup.sh" --dry-run
absent calls apt-get
absent calls rosdep
absent calls sudo
absent stdout 'development tool keys resolve'
[[ ! -f $HOME/cache-updated && -z $(find "$root" -maxdepth 1 -name 'run.*') ]]
pass 'dry run makes no changes'
run 5 sh "$root/setup.sh"
contains stderr 'ERROR E_CONFIRMATION:'
absent calls apt-get
pass 'missing terminal requires explicit consent'
reset USER_ID=0
run 0 env SUDO_USER=developer SUDO_UID=1000 sh "$root/setup.sh" --yes
contains calls 'runuser -u developer -- env'
contains stdout 'cache belongs to developer'
pass 'sudo entry point uses developer cache'
run 4 env SUDO_USER=developer SUDO_UID=999 sh "$root/setup.sh" --yes
contains stderr 'ERROR E_USER:'
absent calls apt-get
pass 'inconsistent sudo identity rejected'
reset EXISTING_APT=1
run 0 sh "$root/setup.sh" --yes
run 0 sh "$root/setup.sh" --yes
absent calls 'rosdep init'
absent calls 'curl --'
contains calls 'rosdep update'
pass 'repeat run preserves existing configuration'
for scenario in old_package missing_source disabled_source old_suite; do
    reset EXISTING_APT=1
    case "$scenario" in
        old_package) printf 'APT_VERSION=1.3.0~jammy\n' >> "$root/config" ;;
        missing_source) rm "$root/ros2.sources" ;;
        disabled_source) printf 'Enabled: no\n' >> "$root/ros2.sources" ;;
        old_suite) printf 'Suites: jammy\n' > "$root/ros2.sources" ;;
    esac
    run 0 sh "$root/setup.sh" --yes
    contains calls 'ros2-apt-source_1.3.0.resolute_all.deb'
    contains calls 'dpkg --install'
    pass "refresh repository after Ubuntu upgrade: $scenario"
done
for scenario in old_package missing_source; do
    reset EXISTING_APT=1
    printf 'ID=debian\nVERSION_ID=13\nVERSION_CODENAME=trixie\n' > "$root/os-release"
    printf 'Suites: trixie\n' > "$root/ros2.sources"
    case "$scenario" in
        old_package) printf 'APT_VERSION=1.3.0~bookworm\n' >> "$root/config" ;;
        missing_source) rm "$root/ros2.sources" ;;
    esac
    run 0 sh "$root/setup.sh" --yes
    contains calls 'ros2-apt-source_1.3.0.trixie_all.deb'
    contains calls 'dpkg --install'
    pass "refresh repository after Debian upgrade: $scenario"
done
reset EXISTING_APT=1
printf 'APT_VERSION=1.3.0~trixie\n' >> "$root/config"
printf 'ID=debian\nVERSION_ID=13\nVERSION_CODENAME=trixie\n' > "$root/os-release"
printf 'Suites: trixie\n' > "$root/ros2.sources"
run 0 sh "$root/setup.sh" --yes
absent calls 'curl --'
absent calls 'dpkg --install'
contains stdout 'Using the installed ros2-apt-source package for this OS release.'
pass 'reuse the Debian repository package already installed'
for scenario in missing_repo disabled_repo broken_baseurl; do
    reset EXISTING_RPM=1
    printf 'ID=fedora\nVERSION_ID=44\n' > "$root/os-release"
    case "$scenario" in
        missing_repo) rm "$root/ros2.repo" ;;
        disabled_repo) sed -i 's/^enabled=1$/enabled=0/' "$root/ros2.repo" ;;
        broken_baseurl) sed -i 's|/ros2/fedora/|/ros2/rpm/|' "$root/ros2.repo" ;;
    esac
    run 0 sh "$root/setup.sh" --yes
    contains calls 'ros2-release-1.3.0-1.fc.noarch.rpm'
    contains calls 'ros2-release.rpm'
    pass "refresh the Fedora repository after a change: $scenario"
done
reset EXISTING_RPM=1
printf 'ID=fedora\nVERSION_ID=44\n' > "$root/os-release"
run 0 sh "$root/setup.sh" --yes
absent calls 'curl --'
absent calls 'ros2-release.rpm'
contains stdout 'Using the installed ros2-release package for this OS release.'
pass 'reuse the Fedora repository package already installed'
reset EXISTING_RPM=1
printf 'ID=fedora\nVERSION_ID=43\n' > "$root/os-release"
run 0 sh "$root/setup.sh" --yes --distro lyrical
absent calls 'curl --'
contains stdout 'Using the installed ros2-release package for this OS release.'
pass 'one Fedora repository package covers every supported release'
for args in '--distro' '--distro invalid' '--variant desktop'; do
    reset
    read -ra arguments <<< "$args"
    run 2 sh "$root/setup.sh" "${arguments[@]}"
    contains stderr 'ERROR E_ARGUMENT:'
    [[ ! -s $root/calls ]]
    pass "arguments: $args"
done
reset
run 2 sh "$root/setup.sh" --distro ''
contains stderr 'ERROR E_ARGUMENT:'
[[ ! -s $root/calls ]]
pass 'empty explicit distribution rejected'
run 0 sh "$root/setup.sh" --help
contains stdout 'default: rolling'
contains stdout 'explicit --distro or GET_ROS2_DISTRO required'
[[ ! -s $root/calls ]]
pass 'help explains default and explicit stable selection'
reset
run 3 sh "$root/setup.sh" --distro humble --yes
contains stderr 'ERROR E_DISTRO:'
absent calls apt-get
pass 'distribution mismatch'
for spec in 'KERNEL=Darwin' 'ARCH=armhf'; do
    reset "$spec"
    run 3 sh "$root/setup.sh" --yes
    absent calls apt-get
    pass "unsupported $spec"
done
# The source installer's native Windows rejection must name the official pixi
# procedure and this project's PowerShell helper, mirroring install.sh.
reset 'KERNEL=MINGW64_NT'
run 3 sh "$root/setup.sh" --yes
contains stderr 'pixi'
contains stderr 'Windows-Install-Binary.html'
contains stderr 'setup-windows.ps1'
absent calls apt-get
pass 'Windows rejection names the pixi procedure and setup-windows.ps1'
reset
sed -i s/ubuntu/linuxmint/ "$root/os-release"
run 3 sh "$root/setup.sh" --yes
contains stderr 'ERROR E_OS:'
pass 'unsupported distribution'
# RHEL-family hosts install binaries from the official RPM repository, so the
# source installer must not run their dnf workflow.
for os_id in centos rocky almalinux; do
    reset
    printf 'ID=%s\nID_LIKE="rhel fedora"\nVERSION_ID=9\nPLATFORM_ID="platform:el9"\nPRETTY_NAME="%s 9"\n' \
        "$os_id" "${os_id^}" > "$root/os-release"
    run 3 sh "$root/setup.sh" --yes
    contains stderr 'ERROR E_OS:'
    contains stderr 'does not support RHEL-based distributions'
    absent calls dnf
    absent calls apt-get
    pass "RHEL-family source build rejected: $os_id"
done
for os_id in gentoo nixos slackware; do
    reset
    printf 'ID=%s\nVERSION_ID=1\nVERSION_CODENAME=release\n' "$os_id" > "$root/os-release"
    run 3 sh "$root/setup.sh" --yes
    contains stderr 'ERROR E_OS:'
    contains stderr 'supports Ubuntu LTS, Debian, Fedora, openSUSE, Arch Linux, Alpine Linux, and FreeBSD for source builds'
    absent calls dnf
    absent calls apt-get
    pass "rosdep-known distribution rejected for source builds: $os_id"
done
for codename in bullseye buster sarge; do
    reset
    printf 'ID=debian\nVERSION_ID=11\nVERSION_CODENAME=%s\n' "$codename" > "$root/os-release"
    run 3 sh "$root/setup.sh" --yes
    contains stderr 'ERROR E_OS:'
    absent calls apt-get
    pass "unsupported Debian codename: $codename"
done
reset
printf 'ID=debian\nVERSION_ID=12\nVERSION_CODENAME=trixie\n' > "$root/os-release"
run 3 sh "$root/setup.sh" --yes --distro jazzy
contains stderr 'ERROR E_OS:'
contains stderr 'The OS version and codename do not match'
absent calls apt-get
pass 'Debian version and codename mismatch'
for spec in 'curl --output E_NETWORK' 'rosdep init E_ROSDEP' 'rosdep update E_ROSDEP' 'vcs --version E_TOOLS'; do
    read -r tool match code <<< "$spec"
    reset "FAIL_TOOL=$tool" "FAIL_MATCH=$match" "FAIL_TEXT='test tool failure'"
    if [[ $tool == curl ]]; then printf "FAIL_TEXT='Connection timed out'\n" >> "$root/config"; fi
    run 1 sh "$root/setup.sh" --yes
    contains stderr "ERROR $code:"
    absent stdout 'setup completed.'
    log=$(sed -n 's/^Detailed log: //p' "$root/stderr")
    [[ -f $log && $(stat -c %a "$log") == 600 ]]
    pass "failure: $tool $match"
done
reset
sed '$d' "$root/setup.sh" > "$root/truncated.sh"
run 2 sh "$root/truncated.sh" --yes
[[ ! -s $root/calls ]]
pass 'truncated script cannot execute'
while IFS=$'\t' read -r code raw _; do
    [[ -n $code && $code != \#* ]] || continue
    reset 'FAIL_TOOL=apt-get' 'FAIL_MATCH=update'
    printf 'FAIL_TEXT=%q\n' "$raw" >> "$root/config"
    hint=$(hint_for "$code")
    [[ -n $hint ]] || { echo "No diagnostic hint for $code in the script under test" >&2; exit 1; }
    run 1 sh "$root/setup.sh" --yes
    expected="[get-ros2-source] ERROR $code: $first_step failed (exit code: 28). $hint"
    grep -Fxq -- "$expected" "$root/stderr" || { cat "$root/stderr" >&2; exit 1; }
    absent calls 'rosdep update'
    log=$(sed -n 's/^Detailed log: //p' "$root/stderr")
    grep -Fxq -- "$raw" "$log"
    [[ $(stat -c %a "$log") == 600 ]]
    pass "exact diagnostic and preserved log: $code"
done < "$directory/fixtures/source-errors.tsv"
printf 'Passed %s source setup regression cases\n' "$count"
