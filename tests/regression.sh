#!/usr/bin/env bash
# Isolated platform, command-flow and terminal tests using Bash and Expect.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
installer=$(realpath "${1:-install.sh}")
unset GET_ROS2_DISTRO GET_ROS2_VARIANT
# Keep misleading TLS/HTTP substrings in paths to catch diagnostic false positives.
root=$(mktemp -d /tmp/get-ros2-regression.tlS404.XXXXXXXX)
trap 'rm -rf -- "$root"' EXIT
mkdir "$root/bin"
cp "$directory/mock-command.sh" "$root/bin/mock"
chmod +x "$root/bin/mock"
for name in uname id sudo dpkg dpkg-query curl apt-get locale-gen add-apt-repository ros2 dnf rpm crb df flock; do
    ln -s mock "$root/bin/$name"
done
export PATH="$root/bin:$PATH" ROS_DISTRO=other
sha=$(printf 'test repository package\n' | sha256sum)
sha=${sha%% *}
sed -E -e "s|/etc/os-release|$root/os-release|g" \
    -e "s|/opt/ros/|$root/opt/ros/|g" -e "s|/tmp/get-ros2\.|$root/run.|g" \
    -e "s|/var/lib/dpkg/lock-frontend|$root/lock-frontend|g" \
    -e "s|/var/lib/dpkg/lock|$root/lock|g" \
    -e "s|/var/lib/dnf/system-repo.lock|$root/system-repo.lock|g" \
    -e "s|/var/lib/dpkg/updates|$root/dpkg-updates|g" \
    -e "s/(BOOTSTRAP_SHA256[A-Z_]*)=[a-f0-9]{64}/\1=$sha/g" \
    "$installer" > "$root/install.sh"
for distro in humble jazzy lyrical; do
    mkdir -p "$root/opt/ros/$distro"
    # PATH is expanded later when the child shell sources this setup file.
    # shellcheck disable=SC2016
    printf 'export PATH="%s/bin:$PATH"\n' "$root" > "$root/opt/ros/$distro/setup.sh"
done
count=0
pass() { count=$((count + 1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { cat "$root/stdout" "$root/stderr" >&2; echo "FAIL: $*" >&2; exit 1; }
contains() { grep -Fq -- "$2" "$root/$1" || fail "Missing $2 in $1"; }
absent() { if grep -Fq -- "$2" "$root/$1"; then fail "Unexpected $2 in $1"; fi; }
set_os() {
    printf 'ID=%s\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "${3:-ubuntu}" "$1" "$2" > "$root/os-release"
}
set_rhel_os() {
    # $1 = major version, $2 = distribution id, $3 = ID_LIKE, $4 = pretty name
    printf 'ID=%s\nID_LIKE="%s"\nVERSION_ID=%s\nPLATFORM_ID="platform:el%s"\nPRETTY_NAME="%s"\n' \
        "$2" "$3" "$1" "$1" "$4" > "$root/os-release"
    printf 'MOCK_RHEL_MAJOR=%s\n' "$1" >> "$root/config"
}
reset() {
    cat > "$root/config" <<'CONFIG'
MOCK_KERNEL=Linux
MOCK_ARCH=amd64
MOCK_ARCH_RHEL=x86_64
MOCK_UID=0
MOCK_SUDO_DENIED=0
MOCK_EXISTING_SOURCE=0
MOCK_EXISTING_RELEASE=0
MOCK_BAD_CHECKSUM=0
MOCK_FAIL=''
MOCK_CONTAINS=''
MOCK_PROVIDES='|python3-lark-parser|python3-osrf-pycommon|python3-typing-extensions|python3-yaml|cmake|gcc-c++|git|make|patch|python3-colcon-common-extensions|python3-rosdep|python3-setuptools|python3-vcstool|wget|'
MOCK_RHEL_MAJOR=9
MOCK_DF_KB=99999900
MOCK_DF_INODES=99999900
MOCK_LOCK_HELD=0
CONFIG
    printf '%s\n' "$@" >> "$root/config"
    for name in uname id sudo dpkg dpkg-query curl apt-get locale-gen add-apt-repository ros2 dnf rpm crb df flock; do
        ln -sf mock "$root/bin/$name"
    done
    rm -rf -- "$root"/run.*
    : > "$root/calls"
    : > "$root/lock-frontend"
    : > "$root/lock"
    rm -rf -- "$root/dpkg-updates"
    mkdir -p "$root/dpkg-updates"
    set_os 24.04 noble
}
run() {
    local expected=$1 status=0
    shift
    : > "$root/calls"
    timeout 20s setsid --wait "$@" </dev/null > "$root/stdout" 2> "$root/stderr" || status=$?
    [[ "$status" == "$expected" ]] || fail "Expected exit $expected, got $status"
}
run_pipe() {
    local expected=$1 shell=$2 status=0
    shift 2
    : > "$root/calls"
    # A pipe is part of the behavior being tested.
    # shellcheck disable=SC2002
    cat "$root/install.sh" | timeout 20s setsid --wait "$shell" -s -- "$@" \
        > "$root/stdout" 2> "$root/stderr" || status=$?
    [[ "$status" == "$expected" ]] || fail "Expected exit $expected, got $status"
}
read_only() {
    if grep -Ev '^(uname|dpkg|df|flock) ' "$root/calls"; then fail 'Unexpected command before consent'; fi
    [[ -z $(find "$root" -maxdepth 1 -name 'run.*' -print) ]] || fail 'Unexpected files'
}
# Simulate a missing package manager on hosts that really provide it by building
# a PATH directory with every available command except the selected one.
path_without() {
    local command=$1 dir="$root/bin-min" d file name
    rm -rf -- "$dir"
    mkdir -p "$dir"
    local -a dirs
    IFS=':' read -ra dirs <<< "$PATH"
    for d in "${dirs[@]}"; do
        [[ -d "$d" && "$d" != "$root/bin" ]] || continue
        for file in "$d/"*; do
            [[ -f "$file" && -x "$file" ]] || continue
            name=${file##*/}
            [[ "$name" == "$command" ]] && continue
            [[ -e "$dir/$name" ]] || ln -s "$file" "$dir/$name"
        done
    done
    printf '%s' "$dir"
}

# /bin/dash is absent from RHEL-family images, so test it only when installed.
shells=(/bin/bash)
[[ -x /bin/dash ]] && shells=(/bin/dash /bin/bash)

for shell in "${shells[@]}"; do
    for spec in '22.04 jammy humble' '24.04 noble jazzy' '26.04 resolute lyrical'; do
        read -r version codename distro <<< "$spec"
        for arch in amd64 arm64; do
            reset "MOCK_ARCH=$arch"
            set_os "$version" "$codename"
            run_pipe 0 "$shell" --yes
            contains stdout 'installation completed.'
            contains calls "ros-$distro-desktop"
            contains calls 'ros2 --help'
            if [[ "$distro" == humble ]]; then contains calls --only-upgrade; else absent calls --only-upgrade; fi
            pass "pipe installation: $shell / $version / $arch"
        done
    done
done

reset MOCK_UID=1000
run_pipe 0 /bin/sh --yes --distro jazzy --variant ros-base --with-dev-tools
contains calls 'ros-jazzy-ros-base ros-dev-tools'
contains calls 'sudo -n'
pass 'variant, development tools and sudo'

# RHEL family: RHEL, Rocky Linux, AlmaLinux and CentOS Stream share the dnf code path.
for spec in '8|rhel|fedora|humble|Red Hat Enterprise Linux 8' \
            '9|rocky|rhel centos fedora|jazzy|Rocky Linux 9.9' \
            '10|almalinux|rhel centos fedora|lyrical|AlmaLinux 10.3' \
            '9|centos|rhel fedora|jazzy|CentOS Stream 9' \
            '10|centos|rhel fedora|lyrical|CentOS Stream 10'; do
    IFS='|' read -r major os_id id_like distro pretty <<< "$spec"
    reset "MOCK_ARCH_RHEL=x86_64"
    set_rhel_os "$major" "$os_id" "$id_like" "$pretty"
    run_pipe 0 /bin/sh --yes
    contains stdout "Detected: $pretty / x86_64"
    contains calls "ros-$distro-desktop"
    contains calls 'ros2 --help'
    contains calls 'epel-release-latest-'"$major"
    contains calls 'crb enable'
    contains calls 'dnf -y --allowerasing install curl langpacks-en glibc-langpack-en'
    contains calls 'ros2-release-1.3.0-1.el.noarch.rpm'
    absent calls 'apt-get'
    absent calls 'locale-gen'
    absent calls 'add-apt-repository'
    pass "RHEL family installation: /bin/sh / $os_id $major / x86_64"
    # The aarch64 binary repositories are empty upstream, so the installer must
    # refuse before it changes anything (E_ARCH names x86_64 as the only option).
    reset "MOCK_ARCH_RHEL=aarch64"
    set_rhel_os "$major" "$os_id" "$id_like" "$pretty"
    run 3 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_ARCH:'
    contains stderr 'x86_64'
    read_only
    pass "RHEL aarch64 refused before changes: /bin/sh / $os_id $major"
done

reset MOCK_UID=1000
set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
run_pipe 0 /bin/sh --yes --variant ros-base --with-dev-tools
contains calls 'ros-jazzy-ros-base ros-dev-tools'
contains calls 'sudo -n'
contains calls 'dnf-plugins-core'
pass 'RHEL variant, development tools and sudo'

reset
set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
run 0 /bin/sh "$root/install.sh" --dry-run
contains stdout 'Enable the EPEL repository'
contains stdout 'Enable the CodeReady Builder repository'
absent calls dnf
read_only
pass 'RHEL dry run performs no changes'

reset MOCK_EXISTING_RELEASE=1
set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
run 0 /bin/sh "$root/install.sh" --yes
absent calls 'curl --'
absent calls 'dnf -y install /'
contains stdout 'Using the installed ros2-release package.'
pass 'RHEL reuses the installed repository package'

reset MOCK_BAD_CHECKSUM=1
set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
run 1 /bin/sh "$root/install.sh" --yes
contains stderr 'ERROR E_CHECKSUM:'
absent calls 'dnf -y install /'
pass 'RHEL checksum failure stops before repository installation'

reset
set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
printf "MOCK_PROVIDES='|python3-osrf-pycommon|python3-typing-extensions|python3-yaml|'\n" >> "$root/config"
run 1 /bin/sh "$root/install.sh" --yes
contains stderr 'ERROR E_DEPENDENCY:'
contains stderr 'python3-lark-parser'
absent calls 'ros-jazzy-desktop'
pass 'RHEL missing dependency is reported before installation'

for arch in armhf i686; do
    reset "MOCK_ARCH_RHEL=$arch"
    set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
    run 3 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_ARCH:'
    read_only
    pass "unsupported RHEL architecture: $arch"
done

for spec in '11|rhel|fedora|Red Hat Enterprise Linux 11' '7|centos|rhel|CentOS 7'; do
    reset
    IFS='|' read -r major os_id id_like pretty <<< "$spec"
    set_rhel_os "$major" "$os_id" "$id_like" "$pretty"
    run 3 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_OS:'
    read_only
    pass "unsupported RHEL major: $major $os_id"
done

reset
set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
run 3 /bin/sh "$root/install.sh" --yes --distro humble
contains stderr 'ERROR E_DISTRO:'
read_only
pass 'incompatible ROS distribution on RHEL'

for spec in '12 bookworm debian' '43 43 fedora' '20260101 20260101 opensuse-tumbleweed' '20261130.0.633059 20261130.0.633059 arch' '3.25.0 3.25.0 alpine'; do
    reset
    read -r version codename os_id <<< "$spec"
    set_os "$version" "$codename" "$os_id"
    run 3 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_OS:'
    read_only
    pass "unsupported source-build-only distribution: $os_id"
done
reset
set_os 12 bookworm debian
run 3 /bin/sh "$root/install.sh" --yes --distro jazzy
contains stderr 'ERROR E_OS:'
contains stderr 'publishes Debian as a source build target only'
read_only
pass 'Debian has no binary packages even for a source-only distribution'
reset
set_os 13 trixie debian
run 3 /bin/sh "$root/install.sh" --yes --distro lyrical
contains stderr 'ERROR E_OS:'
read_only
pass 'Debian trixie is not a binary target'
reset
set_os 44 44 fedora
run 3 /bin/sh "$root/install.sh" --yes --distro lyrical
contains stderr 'ERROR E_OS:'
contains stderr 'publishes Fedora as a source build target only'
read_only
pass 'Fedora has no binary packages even for a source-only distribution'
# openSUSE has no official ROS 2 repository at all, so the binary installer must
# point at the source setup script instead of a repository.
reset
set_os 20260101 20260101 opensuse-tumbleweed
run 3 /bin/sh "$root/install.sh" --yes
contains stderr 'ERROR E_OS:'
contains stderr 'publishes no openSUSE packages at all'
contains stderr 'setup-source.sh'
read_only
pass 'openSUSE has no binary packages in any distribution'
reset
set_os 16.1 16.1 opensuse-leap
run 3 /bin/sh "$root/install.sh" --yes --distro lyrical
contains stderr 'ERROR E_OS:'
contains stderr 'publishes no openSUSE packages at all'
read_only
pass 'openSUSE Leap has no binary packages even for a source-only distribution'
# Arch Linux has no official ROS 2 repository at all, so the binary installer must
# point at the source setup script instead of a repository.
reset
set_os 20261130.0.633059 20261130.0.633059 arch
run 3 /bin/sh "$root/install.sh" --yes --distro lyrical
contains stderr 'ERROR E_OS:'
contains stderr 'publishes no Arch Linux packages at all'
contains stderr 'setup-source.sh'
read_only
pass 'Arch Linux has no binary packages in any distribution'
# Alpine Linux has no official ROS 2 repository at all, so the binary installer must
# point at the source setup script instead of a repository.
reset
set_os 3.25.0 3.25.0 alpine
run 3 /bin/sh "$root/install.sh" --yes --distro lyrical
contains stderr 'ERROR E_OS:'
contains stderr 'publishes no Alpine Linux packages at all'
contains stderr 'setup-source.sh'
read_only
pass 'Alpine Linux has no binary packages in any distribution'

for command in dnf rpm; do
    reset
    set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
    rm "$root/bin/$command"
    # RHEL hosts really provide dnf and rpm, so hide them from PATH as well.
    minimal_path=$(path_without "$command")
    run 3 env "PATH=$root/bin:$minimal_path" /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_PACKAGE_MANAGER:'
    read_only
    pass "missing package manager: $command"
done

for spec in 'dnf epel-release-latest' 'dnf ros-jazzy-desktop' 'curl --output'; do
    reset
    set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
    read -r command match <<< "$spec"
    printf 'MOCK_FAIL=%s\nMOCK_CONTAINS=%s\n' "$command" "$match" >> "$root/config"
    run 1 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_NETWORK:'
    contains stderr 'exit code: 28'
    absent stdout 'installation completed.'
    pass "RHEL failure at $command $match"
done

reset MOCK_UID=1000
set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
run 0 expect "$directory/confirm.exp" "$root" "$root/install.sh" /bin/sh y
contains calls dnf
pass 'RHEL terminal confirmation'

reset MOCK_UID=1000 MOCK_SUDO_DENIED=1
set_rhel_os 9 rocky 'rhel centos fedora' 'Rocky Linux 9.9'
run_pipe 4 /bin/sh --yes
contains stderr 'ERROR E_PRIVILEGE:'
absent calls dnf
pass 'RHEL sudo authentication failure'

reset MOCK_UID=1000 MOCK_SUDO_DENIED=1
run 0 /bin/sh "$root/install.sh" --dry-run
contains stdout 'This is an UNOFFICIAL installer, not an official ROS 2 installer.'
contains stdout 'Provided AS IS, WITHOUT WARRANTY OF ANY KIND.'
absent stdout '[y/N]'
read_only
pass 'dry run without consent or changes'
run 5 /bin/sh "$root/install.sh"
contains stderr 'ERROR E_CONFIRMATION:'
read_only
pass 'missing terminal stops before changes'
# The inner shell receives the installer path as its first positional argument.
# shellcheck disable=SC2016
run 5 /bin/sh -c 'printf "yes\n" | sh "$1"' sh "$root/install.sh"
contains stderr 'ERROR E_CONFIRMATION:'
read_only
pass 'piped yes is not interactive consent'
run_pipe 4 /bin/sh --yes
contains stderr 'ERROR E_PRIVILEGE:'
absent calls apt-get
pass 'sudo authentication failure'

for args in '--unknown' '--distro' '--variant invalid' '--distro rolling'; do
    reset
    read -ra arguments <<< "$args"
    run 2 /bin/sh "$root/install.sh" "${arguments[@]}"
    contains stderr 'ERROR E_ARGUMENT:'
    [[ ! -s "$root/calls" ]]
    pass "invalid arguments: $args"
done
run 0 /bin/sh "$root/install.sh" --help
contains stdout 'This is an UNOFFICIAL installer, not an official ROS 2 installer.'
contains stdout 'Provided AS IS, WITHOUT WARRANTY OF ANY KIND.'
[[ ! -s "$root/calls" ]]
pass help

for spec in '20.04 focal ubuntu' '25.10 questing ubuntu' '24.04 jammy ubuntu' '12 bookworm debian'; do
    reset
    read -r version codename os_id <<< "$spec"
    set_os "$version" "$codename" "$os_id"
    run 3 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_OS:'
    read_only
    pass "unsupported OS: $spec"
done
# Ubuntu derivatives are detected by rospkg as their own OS name, have no
# rosdep installer, and are not ROS 2 release platforms. They must be pointed
# at native Ubuntu, never at setup-source.sh (which rejects them too).
for derivative in linuxmint pop zorin elementary; do
    reset
    printf 'ID=%s\nID_LIKE="ubuntu debian"\nVERSION_ID=1\n' "$derivative" > "$root/os-release"
    run 3 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_OS:'
    contains stderr 'Ubuntu derivatives are not official ROS 2 target platforms'
    absent stderr 'run setup-source.sh'
    read_only
    pass "Ubuntu derivative rejected: $derivative"
done
# rosdep knows these distributions, but packages.ros.org publishes no archives
# for them and rosdistro lists them as no release platform.
for os_id in opensuse-leap gentoo nixos slackware; do
    reset
    set_os 1 '' "$os_id"
    run 3 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_OS:'
    contains stderr 'Unsupported distribution'
    read_only
    pass "rosdep-known distribution without ROS 2 packages: $os_id"
done
for kernel in Darwin MINGW64_NT FreeBSD; do
    reset "MOCK_KERNEL=$kernel"
    run 3 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_OS:'
    read_only
    pass "unsupported kernel: $kernel"
done
# Native Windows guidance must name the official pixi procedure, not just WSL.
reset "MOCK_KERNEL=MINGW64_NT"
run 3 /bin/sh "$root/install.sh" --yes
contains stderr 'pixi'
contains stderr 'Windows-Install-Binary.html'
contains stderr 'setup-windows.ps1'
read_only
pass "Windows rejection names the official pixi procedure and setup-windows.ps1"
for arch in armhf i386; do
    reset "MOCK_ARCH=$arch"
    run 3 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_ARCH:'
    read_only
    pass "unsupported architecture: $arch"
done
reset
run 3 /bin/sh "$root/install.sh" --distro humble
contains stderr 'ERROR E_DISTRO:'
read_only
pass 'incompatible ROS distribution'
rm "$root/os-release"
run 3 /bin/sh "$root/install.sh"
contains stderr 'ERROR E_OS:'
read_only
pass 'missing OS metadata'

for iteration in 1 2; do
    reset MOCK_EXISTING_SOURCE=1
    run 0 /bin/sh "$root/install.sh" --yes
    absent calls 'curl --'
    absent calls 'dpkg --install'
    pass "reuse existing repository package: $iteration"
done
reset MOCK_BAD_CHECKSUM=1
run 1 /bin/sh "$root/install.sh" --yes
contains stderr 'ERROR E_CHECKSUM:'
contains stderr 'The downloaded file does not match the expected SHA-256 checksum.'
absent calls 'dpkg --install'
pass 'checksum failure stops before repository installation'
for spec in 'curl --output' 'dpkg --install' 'apt-get ros-jazzy-desktop' 'ros2 --help'; do
    reset
    read -r command match <<< "$spec"
    printf 'MOCK_FAIL=%s\nMOCK_CONTAINS=%s\n' "$command" "$match" >> "$root/config"
    run 1 /bin/sh "$root/install.sh" --yes
    contains stderr 'ERROR E_NETWORK:'
    contains stderr 'exit code: 28'
    absent stdout 'installation completed.'
    pass "failure at $command $match"
done

reset
sed '$d' "$root/install.sh" > "$root/truncated.sh"
run 2 /bin/sh "$root/truncated.sh" --yes
[[ ! -s "$root/calls" ]]
pass 'truncated download cannot execute'

for shell in "${shells[@]}"; do
    for answer in y yes no empty invalid eof; do
        reset MOCK_UID=1000
        run 0 expect "$directory/confirm.exp" "$root" "$root/install.sh" "$shell" "$answer"
        if [[ "$answer" == y || "$answer" == yes ]]; then contains calls apt-get; else read_only; fi
        pass "terminal confirmation: $shell / $answer"
    done
done
for flag in --yes -y; do
    reset
    run_pipe 0 /bin/sh "$flag"
    contains stdout 'explicit --yes confirmation'
    contains stdout 'Provided AS IS, WITHOUT WARRANTY OF ANY KIND.'
    pass "explicit consent: $flag"
done

# Preflight: read-only checks must stop the installer before consent.
reset "MOCK_DF_KB=1000"
run 1 /bin/sh "$root/install.sh" --yes
contains stderr 'ERROR E_DISK:'
contains stderr 'The filesystem holding'
absent calls apt-get
read_only
pass 'preflight stops on a full filesystem'

reset "MOCK_DF_INODES=1000"
run 1 /bin/sh "$root/install.sh" --yes
contains stderr 'ERROR E_DISK:'
contains stderr 'free inodes'
absent calls apt-get
read_only
pass 'preflight stops on exhausted inodes'

reset "MOCK_DF_KB=1000"
run 1 /bin/sh "$root/install.sh" --dry-run
contains stderr 'ERROR E_DISK:'
read_only
pass 'preflight runs during a dry run'

reset "MOCK_LOCK_HELD=1"
run 1 /bin/sh "$root/install.sh" --yes
contains stderr 'ERROR E_APT_LOCK:'
absent calls apt-get
read_only
pass 'preflight stops on a held package lock'

# A held lock must be reported before the confirmation prompt is reached.
reset "MOCK_LOCK_HELD=1" MOCK_UID=1000
run 1 /bin/sh "$root/install.sh"
contains stderr 'ERROR E_APT_LOCK:'
absent stderr 'ERROR E_CONFIRMATION:'
read_only
pass 'preflight runs before consent'

reset
printf '20\n' > "$root/dpkg-updates/0050_libc6_2.39"
run 1 /bin/sh "$root/install.sh" --yes
contains stderr 'ERROR E_DPKG_INTERRUPTED:'
contains stderr 'sudo dpkg --configure -a'
absent calls apt-get
read_only
pass 'preflight stops on an interrupted dpkg state'

reset
run 0 /bin/sh "$root/install.sh" --yes
contains stdout 'ROS 2 jazzy is already present at'
contains stdout 'installation completed.'
pass 'preflight notes an existing ROS installation'

printf 'Passed %s shell regression cases\n' "$count"
