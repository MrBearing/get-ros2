#!/usr/bin/env bash
# Exercise repository scripts through a pipe without running package tools or sudo.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(mktemp -d /tmp/get-ros2-environment.XXXXXXXX)
trap 'rm -r -- "$root"' EXIT
mkdir "$root/bin"
export TEST_ENV_ROOT=$root TEST_ENV_ARCH=amd64
unset GET_ROS2_DISTRO GET_ROS2_VARIANT ROS_DISTRO
cat > "$root/bin/mock" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
name=${0##*/}
printf '%s %s\n' "$name" "$*" >> "$TEST_ENV_ROOT/calls"
case "$name:$*" in
    uname:-s) echo "${TEST_ENV_KERNEL:-Linux}" ;;
    uname:-m) if [[ ${TEST_ENV_KERNEL:-Linux} == FreeBSD ]]; then echo "$TEST_ENV_ARCH"
        else case $TEST_ENV_ARCH in amd64) echo x86_64 ;; arm64) echo aarch64 ;; esac; fi ;;
    dpkg:--print-architecture) echo "$TEST_ENV_ARCH" ;;
    df:*)
        printf 'Filesystem 1024-blocks Used Available Capacity Mounted on\n'
        printf 'overlay 1000000 100 99999900 1%% /\n' ;;
    flock:*) exit 0 ;;
    *) echo 'Unexpected command: environment tests must not modify the system.' >&2; exit 99 ;;
esac
MOCK
chmod +x "$root/bin/mock"
for tool in uname dpkg apt-get sudo id curl dpkg-query locale-gen add-apt-repository rosdep runuser dnf zypper rpm pacman apk pkg df flock; do
    ln -s mock "$root/bin/$tool"
done
export PATH="$root/bin:$PATH"
for script in install.sh setup-source.sh; do
    sed "s|/etc/os-release|$root/os-release|g" "$directory/../$script" > "$root/$script"
done
count=0
pass() { count=$((count + 1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { cat "$root/stdout" "$root/stderr" >&2; echo "FAIL: $*" >&2; exit 1; }
contains() { grep -Fq -- "$2" "$root/$1" || fail "Missing $2 in $1"; }
set_os() { printf 'ID=ubuntu\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "$1" "$2" > "$root/os-release"; }
set_os_debian() { printf 'ID=debian\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "$1" "$2" > "$root/os-release"; }
set_os_fedora() { printf 'ID=fedora\nVERSION_ID=%s\n' "$1" > "$root/os-release"; }
set_os_opensuse() { printf 'ID=%s\nVERSION_ID=%s\n' "$1" "$2" > "$root/os-release"; }
set_os_arch() { printf 'ID=arch\nVERSION_ID=%s\n' "$1" > "$root/os-release"; }
set_os_alpine() { printf 'ID=alpine\nVERSION_ID=%s\n' "$1" > "$root/os-release"; }
set_os_freebsd() { printf 'ID=freebsd\nVERSION_ID=%s\n' "$1" > "$root/os-release"; }
run() {
    local expected=$1 script=$2 status=0
    shift 2
    local environment=()
    while [[ $1 != -- ]]; do environment+=("$1"); shift; done
    shift
    : > "$root/calls"
    # Assign configuration to the consuming shell, exactly as in curl | VAR=value sh.
    # shellcheck disable=SC2002
    cat "$root/$script" | env "${environment[@]}" timeout 20s setsid --wait "$shell" -s -- "$@" \
        > "$root/stdout" 2> "$root/stderr" || status=$?
    [[ $status == "$expected" ]] || fail "Expected exit $expected, got $status: $script / $shell"
    if grep -Ev '^(uname|dpkg|df|flock) ' "$root/calls"; then fail 'A modifying command was executed'; fi
}
selected() {
    local script=$1 distro=$2 variant=${3:-desktop}
    if [[ $script == install.sh ]]; then
        contains stdout "ROS 2 $distro ($variant)"
        contains stdout "ros-$distro-$variant"
    else
        contains stdout "ROS 2 $distro source-build environment"
        contains stdout "rosdep update --rosdistro $distro"
    fi
}
# /bin/dash is absent from RHEL-family images, so test it only when installed.
shells=(/bin/bash)
[[ -x /bin/dash ]] && shells=(/bin/dash /bin/bash)
for shell in "${shells[@]}"; do
    for script in install.sh setup-source.sh; do
        set_os 26.04 resolute
        TEST_ENV_ARCH=amd64
        default=lyrical
        [[ $script != setup-source.sh ]] || default=rolling
        run 0 "$script" -- --dry-run
        selected "$script" "$default"
        pass "unset environment uses defaults: $shell / $script"
        run 0 "$script" GET_ROS2_DISTRO= GET_ROS2_VARIANT= -- --dry-run
        selected "$script" "$default"
        pass "empty environment uses defaults: $shell / $script"
        run 0 "$script" ROS_DISTRO=humble -- --dry-run
        selected "$script" "$default"
        pass "inherited ROS_DISTRO does not configure installation: $shell / $script"

        specs=('22.04 jammy humble' '24.04 noble jazzy' '26.04 resolute lyrical')
        [[ $script != setup-source.sh ]] || specs+=('26.04 resolute rolling')
        for spec in "${specs[@]}"; do
            read -r version codename distro <<< "$spec"
            set_os "$version" "$codename"
            for TEST_ENV_ARCH in amd64 arm64; do
                run 0 "$script" "GET_ROS2_DISTRO=$distro" GET_ROS2_VARIANT=ros-base -- --dry-run
                selected "$script" "$distro" ros-base
                pass "environment selection: $shell / $script / $version / $TEST_ENV_ARCH / $distro"
            done
        done
        set_os 26.04 resolute
        TEST_ENV_ARCH=amd64
        arguments=(--dry-run --distro "$default")
        [[ $script != install.sh ]] || arguments+=(--variant ros-base)
        run 0 "$script" GET_ROS2_DISTRO=invalid GET_ROS2_VARIANT=invalid -- "${arguments[@]}"
        selected "$script" "$default" ros-base
        pass "CLI overrides invalid environment before validation: $shell / $script"
        run 0 "$script" GET_ROS2_DISTRO=jazzy -- --dry-run --distro "$default"
        selected "$script" "$default"
        pass "CLI overrides a valid but OS-incompatible environment value: $shell / $script"

        for value in invalid 'lyrical '; do
            run 2 "$script" "GET_ROS2_DISTRO=$value" -- --dry-run
            contains stderr 'ERROR E_ARGUMENT:'
            contains stderr 'GET_ROS2_DISTRO'
            [[ ! -s $root/calls ]] || fail 'Invalid environment reached platform detection'
            pass "invalid distro rejected before commands: $shell / $script / [$value]"
        done
        run 3 "$script" GET_ROS2_DISTRO=humble -- --dry-run
        contains stderr 'ERROR E_DISTRO:'
        pass "OS-incompatible environment distro rejected: $shell / $script"
        status=0
        [[ $script != setup-source.sh ]] || status=2
        run "$status" "$script" "GET_ROS2_DISTRO=$default" -- --dry-run --distro ''
        if [[ $script == install.sh ]]; then selected "$script" lyrical; else contains stderr 'ERROR E_ARGUMENT:'; fi
        pass "explicit empty CLI distro retains existing behavior: $shell / $script"

        run 0 "$script" GET_ROS2_DISTRO=invalid GET_ROS2_VARIANT=invalid -- --help
        contains stdout GET_ROS2_DISTRO
        [[ ! -s $root/calls ]] || fail 'Help executed commands'
        pass "help remains available with invalid environment: $shell / $script"
        run 5 "$script" GET_ROS2_YES=1 GET_ROS2_DRY_RUN=1 --
        contains stderr 'ERROR E_CONFIRMATION:'
        pass "environment cannot bypass consent or enable dry run: $shell / $script"

        if [[ $script == install.sh ]]; then
            for variant in desktop ros-base; do
                run 0 "$script" "GET_ROS2_VARIANT=$variant" -- --dry-run
                selected "$script" lyrical "$variant"
                pass "variant environment: $shell / $variant"
            done
            run 2 "$script" GET_ROS2_VARIANT=invalid -- --dry-run
            contains stderr 'ERROR E_ARGUMENT:'
            contains stderr GET_ROS2_VARIANT
            [[ ! -s $root/calls ]] || fail 'Invalid variant reached platform detection'
            pass "invalid variant rejected before commands: $shell"
            run 2 "$script" GET_ROS2_VARIANT=ros-base -- --dry-run --variant ''
            contains stderr 'ERROR E_ARGUMENT:'
            pass "explicit empty CLI variant overrides environment and fails: $shell"
        else
            run 0 "$script" GET_ROS2_VARIANT=invalid -- --dry-run
            selected "$script" rolling
            pass "source setup ignores binary variant configuration: $shell"
            for spec in '22.04 jammy' '24.04 noble'; do
                read -r version codename <<< "$spec"
                set_os "$version" "$codename"
                run 3 "$script" GET_ROS2_DISTRO= -- --dry-run
                contains stderr 'ERROR E_DISTRO:'
                pass "empty source environment still requires explicit stable selection: $shell / $version"
            done
            for spec in '13 trixie lyrical' '13 trixie rolling' '12 bookworm jazzy'; do
                read -r version codename distro <<< "$spec"
                set_os_debian "$version" "$codename"
                for TEST_ENV_ARCH in amd64 arm64; do
                    run 0 "$script" "GET_ROS2_DISTRO=$distro" -- --dry-run
                    selected "$script" "$distro"
                    contains stdout "Detected: Debian $version ($codename)"
                    pass "Debian environment selection: $shell / $script / $version / $TEST_ENV_ARCH / $distro"
                done
            done
            set_os_debian 13 trixie
            run 0 "$script" -- --dry-run
            selected "$script" rolling
            pass "Debian default environment uses Rolling: $shell / $script"
            set_os_debian 12 bookworm
            run 3 "$script" GET_ROS2_DISTRO= -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "empty Debian source environment requires explicit selection: $shell / $script / bookworm"
            set_os_debian 12 bookworm
            run 3 "$script" GET_ROS2_DISTRO=rolling -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "Rolling rejected on Debian 12 by environment: $shell / $script"
            set_os_debian 13 trixie
            run 3 "$script" GET_ROS2_DISTRO=humble -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "Debian-incompatible environment distro rejected: $shell / $script"
            for spec in '44 lyrical' '44 rolling' '43 lyrical'; do
                read -r version distro <<< "$spec"
                set_os_fedora "$version"
                for TEST_ENV_ARCH in amd64 arm64; do
                    run 0 "$script" "GET_ROS2_DISTRO=$distro" -- --dry-run
                    selected "$script" "$distro"
                    contains stdout "Detected: Fedora $version"
                    pass "Fedora environment selection: $shell / $script / $version / $TEST_ENV_ARCH / $distro"
                done
            done
            set_os_fedora 44
            run 0 "$script" -- --dry-run
            selected "$script" rolling
            pass "Fedora default environment uses Rolling: $shell / $script"
            set_os_fedora 43
            run 3 "$script" GET_ROS2_DISTRO= -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "empty Fedora source environment requires explicit selection: $shell / $script / 43"
            set_os_fedora 43
            run 3 "$script" GET_ROS2_DISTRO=rolling -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            contains stderr 'Rolling source setup requires Fedora 44'
            pass "Rolling rejected on Fedora 43 by environment: $shell / $script"
            set_os_fedora 44
            run 3 "$script" GET_ROS2_DISTRO=humble -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "Fedora-incompatible environment distro rejected: $shell / $script"
            for version in 42 45; do
                set_os_fedora "$version"
                run 3 "$script" GET_ROS2_DISTRO=lyrical -- --dry-run
                contains stderr 'ERROR E_OS:'
                pass "unsupported Fedora release rejected by environment: $shell / $script / $version"
            done
            # openSUSE is matched by its os-release id: Tumbleweed reports a snapshot date.
            for spec in 'opensuse-tumbleweed|20260101|tumbleweed|openSUSE Tumbleweed (experimental)|lyrical' \
                'opensuse-tumbleweed|20260101|tumbleweed|openSUSE Tumbleweed (experimental)|rolling' \
                'opensuse-leap|16.1|16.1|openSUSE Leap 16.1 (experimental)|lyrical'; do
                IFS='|' read -r os_id version release label distro <<< "$spec"
                set_os_opensuse "$os_id" "$version"
                for TEST_ENV_ARCH in amd64 arm64; do
                    run 0 "$script" "GET_ROS2_DISTRO=$distro" -- --dry-run
                    selected "$script" "$distro"
                    contains stdout "Detected: $label"
                    pass "openSUSE environment selection: $shell / $script / $release / $TEST_ENV_ARCH / $distro"
                done
            done
            set_os_opensuse opensuse-tumbleweed 20260101
            run 0 "$script" -- --dry-run
            selected "$script" rolling
            pass "openSUSE default environment uses Rolling: $shell / $script"
            set_os_opensuse opensuse-leap 16.1
            run 3 "$script" GET_ROS2_DISTRO= -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "empty openSUSE source environment requires explicit selection: $shell / $script / 16.1"
            set_os_opensuse opensuse-leap 16.1
            run 3 "$script" GET_ROS2_DISTRO=rolling -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            contains stderr 'Rolling source setup requires openSUSE Tumbleweed'
            pass "Rolling rejected on openSUSE Leap 16.1 by environment: $shell / $script"
            set_os_opensuse opensuse-tumbleweed 20260101
            run 3 "$script" GET_ROS2_DISTRO=humble -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "openSUSE-incompatible environment distro rejected: $shell / $script"
            for version in 15.6 16.0 16.2; do
                set_os_opensuse opensuse-leap "$version"
                run 3 "$script" GET_ROS2_DISTRO=lyrical -- --dry-run
                contains stderr 'ERROR E_OS:'
                pass "unsupported openSUSE release rejected by environment: $shell / $script / $version"
            done
            # Arch Linux is matched by its os-release id: its image reports a build date.
            for distro in lyrical rolling; do
                set_os_arch 20261130.0.633059
                for TEST_ENV_ARCH in amd64 arm64; do
                    run 0 "$script" "GET_ROS2_DISTRO=$distro" -- --dry-run
                    selected "$script" "$distro"
                    contains stdout 'Detected: Arch Linux (experimental)'
                    pass "Arch Linux environment selection: $shell / $script / $TEST_ENV_ARCH / $distro"
                done
            done
            set_os_arch 20261130.0.633059
            run 0 "$script" -- --dry-run
            selected "$script" rolling
            pass "Arch Linux default environment uses Rolling: $shell / $script"
            set_os_arch 20261130.0.633059
            run 3 "$script" GET_ROS2_DISTRO=humble -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "Arch Linux-incompatible environment distro rejected: $shell / $script"
            # Alpine Linux reports a patch version, so the row matches the 3.25 prefix.
            for distro in lyrical rolling; do
                set_os_alpine 3.25.0
                for TEST_ENV_ARCH in amd64 arm64; do
                    run 0 "$script" "GET_ROS2_DISTRO=$distro" -- --dry-run
                    selected "$script" "$distro"
                    contains stdout 'Detected: Alpine Linux 3.25 (experimental)'
                    pass "Alpine Linux environment selection: $shell / $script / $TEST_ENV_ARCH / $distro"
                done
            done
            set_os_alpine 3.25
            run 0 "$script" -- --dry-run
            selected "$script" rolling
            pass "Alpine Linux default environment uses Rolling: $shell / $script"
            set_os_alpine 3.25.0
            run 3 "$script" GET_ROS2_DISTRO=humble -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "Alpine Linux-incompatible environment distro rejected: $shell / $script"
            set_os_alpine 3.24.4
            run 3 "$script" GET_ROS2_DISTRO=lyrical -- --dry-run
            contains stderr 'ERROR E_OS:'
            contains stderr 'Alpine Linux 3.24 is no longer the supported Alpine Linux release'
            pass "retired Alpine release rejected by environment: $shell / $script / 3.24"
            for version in 3.20 3.26 edge; do
                set_os_alpine "$version"
                run 3 "$script" GET_ROS2_DISTRO=lyrical -- --dry-run
                contains stderr 'ERROR E_OS:'
                pass "unsupported Alpine release rejected by environment: $shell / $script / $version"
            done
            # FreeBSD reports a two-component VERSION_ID and a FreeBSD kernel name;
            # its uname -m reports amd64/arm64 rather than the Linux architecture names.
            for distro in lyrical rolling; do
                set_os_freebsd 15.1
                for TEST_ENV_ARCH in amd64 arm64; do
                    run 0 "$script" TEST_ENV_KERNEL=FreeBSD "GET_ROS2_DISTRO=$distro" -- --dry-run
                    selected "$script" "$distro"
                    contains stdout 'Detected: FreeBSD 15.1 (experimental)'
                    pass "FreeBSD environment selection: $shell / $script / $TEST_ENV_ARCH / $distro"
                done
            done
            set_os_freebsd 15.1
            run 0 "$script" TEST_ENV_KERNEL=FreeBSD -- --dry-run
            selected "$script" rolling
            pass "FreeBSD default environment uses Rolling: $shell / $script"
            set_os_freebsd 15.1
            run 3 "$script" TEST_ENV_KERNEL=FreeBSD GET_ROS2_DISTRO=humble -- --dry-run
            contains stderr 'ERROR E_DISTRO:'
            pass "FreeBSD-incompatible environment distro rejected: $shell / $script"
            for version in 14.4 15.2 16.0; do
                set_os_freebsd "$version"
                run 3 "$script" TEST_ENV_KERNEL=FreeBSD GET_ROS2_DISTRO=lyrical -- --dry-run
                contains stderr 'ERROR E_OS:'
                pass "unsupported FreeBSD release rejected by environment: $shell / $script / $version"
            done
            TEST_ENV_ARCH=amd64
        fi
    done
done
printf 'Passed %s environment configuration cases\n' "$count"
