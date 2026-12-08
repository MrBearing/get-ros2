#!/usr/bin/env bash
# Verify benchmark orchestration without Docker or changes to real images/containers.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
sandbox=$(mktemp -d /tmp/get-ros2-build-driver.XXXXXXXX)
trap 'rm -r -- "$sandbox"' EXIT
mkdir -p "$sandbox/bin" "$sandbox/work"
export TEST_DOCKER_CALLS=$sandbox/calls
cat > "$sandbox/bin/docker" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$TEST_DOCKER_CALLS"
case $1 in
    run)
        if [[ ${TEST_DOCKER_FAIL:-} == prepare && $* == *SOURCE_BUILD_PHASE=prepare* ]]; then exit 1; fi
        if [[ ${TEST_DOCKER_FAIL:-} == baseline && $* == *source-build-baseline* ]]; then exit 1; fi ;;
    commit) echo 'sha256:fixture' ;;
    cp) [[ $2 != *build-metrics.txt ]] || printf 'elapsed_seconds=42\n' > "$3/build-metrics.txt" ;;
    logs) echo 'fixture build log' ;;
    rm|image) ;;
    *) exit 99 ;;
esac
MOCK
chmod +x "$sandbox/bin/docker"
export PATH="$sandbox/bin:$PATH"
count=0
run() {
    local expected=$1 status=0
    : > "$TEST_DOCKER_CALLS"
    rm -rf -- "$sandbox/work/_ci"
    (cd "$sandbox/work" && bash "$directory/../.github/scripts/run-source-build.sh" /workspace/setup-source.sh) \
        > "$sandbox/stdout" 2> "$sandbox/stderr" || status=$?
    [[ $status == "$expected" ]] || { cat "$sandbox/stderr" >&2; exit 1; }
}
pass() { count=$((count+1)); printf 'ok %s - %s\n' "$count" "$*"; }
export UBUNTU_VERSION=24.04 SOURCE_BUILD_DISTRO='' SOURCE_BUILD_PROFILE=auto SOURCE_BUILD_WORKERS=2 SOURCE_BUILD_JOBS=2 SOURCE_BUILD_CACHE_MODE=off SOURCE_BUILD_ACTION=all
run 0
grep -Fq 'SOURCE_BUILD_WORKERS=2' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_JOBS=2' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_DISTRO=jazzy' "$TEST_DOCKER_CALLS"
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 1 ]]
pass 'normal run forwards settings without snapshotting'
SOURCE_BUILD_PROFILE=benchmark SOURCE_BUILD_WORKERS='' SOURCE_BUILD_JOBS=''
run 0
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 4 ]]
for profile in baseline auto low-memory; do
    grep -Fq "SOURCE_BUILD_PHASE=build -e SOURCE_BUILD_PROFILE=$profile" "$TEST_DOCKER_CALLS"
    grep -Fxq "rm source-build-$profile" "$TEST_DOCKER_CALLS"
    [[ -f $sandbox/work/_ci/source-build/source-build-$profile/build-metrics.txt ]]
done
grep -Fxq 'commit source-build-prepare get-ros2-source-benchmark' "$TEST_DOCKER_CALLS"
grep -Fxq 'image rm get-ros2-source-benchmark' "$TEST_DOCKER_CALLS"
pass 'benchmark clones one prepared image and retains measurements before cleanup'
export TEST_DOCKER_FAIL=baseline
run 1
grep -Fq 'source-build-low-memory' "$TEST_DOCKER_CALLS"
grep -Fxq 'image rm get-ros2-source-benchmark' "$TEST_DOCKER_CALLS"
pass 'failed build does not hide failure or prevent other profiles'
TEST_DOCKER_FAIL=prepare
run 1
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 1 ]]
pass 'preparation failure stops benchmark'
unset TEST_DOCKER_FAIL
SOURCE_BUILD_PROFILE=auto SOURCE_BUILD_CACHE_MODE=on
run 0
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 2 ]]
grep -Fq '/workspace:ro' "$TEST_DOCKER_CALLS"
grep -Fq '/cache' "$TEST_DOCKER_CALLS"
pass 'cached builds still prepare a fresh environment before mounting cache data'
SOURCE_BUILD_ACTION=prepare
run 0
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 1 ]]
if grep -q '^image rm' "$TEST_DOCKER_CALLS"; then exit 1; fi
pass 'separate preparation leaves its snapshot for cache restoration'
SOURCE_BUILD_ACTION=build
run 0
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 1 ]]
grep -Fq 'SOURCE_BUILD_PHASE=build' "$TEST_DOCKER_CALLS"
pass 'build stage uses the prepared snapshot'
SOURCE_BUILD_ACTION=all SOURCE_BUILD_CACHE_MODE=benchmark
run 0
for mode in no-cache cold warm; do
    grep -Fq "source-build-$mode" "$TEST_DOCKER_CALLS"
    [[ -f $sandbox/work/_ci/source-build/source-build-$mode/build-metrics.txt ]]
done
[[ $(grep -c 'source-cache:/cache' "$TEST_DOCKER_CALLS") == 2 ]]
pass 'cache comparison gives cold and warm a shared cache but leaves no-cache unmounted'
UBUNTU_VERSION=26.04 SOURCE_BUILD_DISTRO=rolling SOURCE_BUILD_CACHE_MODE=on
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=rolling' "$TEST_DOCKER_CALLS"
grep -Fq 'source-build-prepare:/home/builder/ros2_rolling/exact.repos' "$TEST_DOCKER_CALLS"
grep -Fq 'source-build-normal:/home/builder/ros2_rolling/talker.log' "$TEST_DOCKER_CALLS"
pass 'Rolling selection reaches setup and build containers and artifact collection'
SOURCE_BUILD_DISTRO=''
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
grep -Fq '/home/builder/ros2_lyrical/exact.repos' "$TEST_DOCKER_CALLS"
pass 'unspecified CI distribution retains the explicit stable selection'
SOURCE_BUILD_DISTRO=lyrical
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
pass 'Ubuntu 26.04 accepts the explicit Lyrical selection'
for combination in '24.04 rolling' '24.04 lyrical' '22.04 rolling' '22.04 jazzy' '26.04 humble' '26.04 invalid'; do
    read -r UBUNTU_VERSION SOURCE_BUILD_DISTRO <<< "$combination"
    run 2
    [[ ! -s $TEST_DOCKER_CALLS ]]
    grep -Fq 'is not offered for ubuntu' "$sandbox/stderr"
    pass "unsupported source selection rejected before Docker: $combination"
done
UBUNTU_VERSION=24.04 SOURCE_BUILD_DISTRO=''
SOURCE_BUILD_CACHE_MODE=off SOURCE_BUILD_PROFILE=benchmark
SOURCE_BUILD_WORKERS=2
run 2
[[ ! -s $TEST_DOCKER_CALLS ]]
grep -Fq 'numeric overrides are not allowed' "$sandbox/stderr"
pass 'benchmark rejects conflicting overrides before Docker'
SOURCE_BUILD_WORKERS='' UBUNTU_VERSION=20.04
run 2
[[ ! -s $TEST_DOCKER_CALLS ]]
pass 'unsupported Ubuntu rejected before Docker'
export SOURCE_BUILD_OS=debian SOURCE_BUILD_OS_VERSION=bookworm SOURCE_BUILD_WORKERS=2 SOURCE_BUILD_JOBS=2
SOURCE_BUILD_DISTRO='' SOURCE_BUILD_PROFILE=auto SOURCE_BUILD_CACHE_MODE=off SOURCE_BUILD_ACTION=all
run 0
grep -Fq 'debian:bookworm bash' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_DISTRO=jazzy' "$TEST_DOCKER_CALLS"
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 1 ]]
pass 'Debian bookworm defaults to the Jazzy source build'
SOURCE_BUILD_OS_VERSION=trixie SOURCE_BUILD_DISTRO=rolling SOURCE_BUILD_CACHE_MODE=on SOURCE_BUILD_ACTION=prepare
run 0
grep -Fq 'debian:trixie bash' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_DISTRO=rolling' "$TEST_DOCKER_CALLS"
grep -Fq 'source-build-prepare:/home/builder/ros2_rolling/exact.repos' "$TEST_DOCKER_CALLS"
pass 'Debian trixie supports Rolling'
SOURCE_BUILD_DISTRO=lyrical
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
grep -Fq '/home/builder/ros2_lyrical/exact.repos' "$TEST_DOCKER_CALLS"
pass 'Debian trixie supports Lyrical'
for combination in 'bookworm rolling' 'bookworm lyrical' 'trixie humble' 'trixie jazzy'; do
    read -r SOURCE_BUILD_OS_VERSION SOURCE_BUILD_DISTRO <<< "$combination"
    run 2
    [[ ! -s $TEST_DOCKER_CALLS ]]
    grep -Fq 'is not offered for debian' "$sandbox/stderr"
    pass "unsupported Debian source selection rejected before Docker: $combination"
done
SOURCE_BUILD_OS_VERSION=bullseye SOURCE_BUILD_DISTRO=''
run 2
[[ ! -s $TEST_DOCKER_CALLS ]]
grep -Fq 'SOURCE_BUILD_OS_VERSION must be bookworm or trixie' "$sandbox/stderr"
pass 'unsupported Debian release rejected before Docker'
export SOURCE_BUILD_OS=fedora SOURCE_BUILD_OS_VERSION=44 SOURCE_BUILD_DISTRO=''
run 0
grep -Fq 'fedora:44 bash' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_DISTRO=rolling' "$TEST_DOCKER_CALLS"
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 1 ]]
pass 'Fedora 44 defaults to the Rolling source build'
SOURCE_BUILD_DISTRO=lyrical SOURCE_BUILD_CACHE_MODE=on SOURCE_BUILD_ACTION=prepare
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
grep -Fq 'source-build-prepare:/home/builder/ros2_lyrical/exact.repos' "$TEST_DOCKER_CALLS"
pass 'Fedora 44 supports Lyrical and prepared snapshot collection'
SOURCE_BUILD_OS_VERSION=43 SOURCE_BUILD_DISTRO=lyrical
run 0
grep -Fq 'fedora:43 bash' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
pass 'Fedora 43 supports Lyrical'
SOURCE_BUILD_DISTRO=''
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
pass 'Fedora 43 defaults to Lyrical'
for combination in '43 rolling' '43 jazzy' '43 humble' '44 jazzy' '44 humble' '44 invalid'; do
    read -r SOURCE_BUILD_OS_VERSION SOURCE_BUILD_DISTRO <<< "$combination"
    run 2
    [[ ! -s $TEST_DOCKER_CALLS ]]
    grep -Fq 'is not offered for fedora' "$sandbox/stderr"
    pass "unsupported Fedora source selection rejected before Docker: $combination"
done
SOURCE_BUILD_OS_VERSION=42 SOURCE_BUILD_DISTRO=''
run 2
[[ ! -s $TEST_DOCKER_CALLS ]]
grep -Fq 'SOURCE_BUILD_OS_VERSION must be 43 or 44 for Fedora' "$sandbox/stderr"
pass 'unsupported Fedora release rejected before Docker'
SOURCE_BUILD_OS=gentoo SOURCE_BUILD_OS_VERSION=44 SOURCE_BUILD_DISTRO=''
run 2
[[ ! -s $TEST_DOCKER_CALLS ]]
grep -Fq 'SOURCE_BUILD_OS must be ubuntu, debian, fedora, opensuse, arch, or alpine' "$sandbox/stderr"
pass 'unsupported OS family rejected before Docker'
export SOURCE_BUILD_OS=opensuse SOURCE_BUILD_OS_VERSION=tumbleweed SOURCE_BUILD_DISTRO=''
run 0
grep -Fq 'opensuse/tumbleweed:latest bash' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_DISTRO=rolling' "$TEST_DOCKER_CALLS"
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 1 ]]
pass 'openSUSE Tumbleweed defaults to the Rolling source build'
SOURCE_BUILD_DISTRO=lyrical SOURCE_BUILD_CACHE_MODE=on SOURCE_BUILD_ACTION=prepare
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
grep -Fq 'source-build-prepare:/home/builder/ros2_lyrical/exact.repos' "$TEST_DOCKER_CALLS"
pass 'openSUSE Tumbleweed supports Lyrical and prepared snapshot collection'
SOURCE_BUILD_OS_VERSION=16.1 SOURCE_BUILD_DISTRO=''
run 0
grep -Fq 'opensuse/leap:16.1 bash' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
pass 'openSUSE Leap 16.1 defaults to Lyrical'
SOURCE_BUILD_DISTRO=lyrical
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
pass 'openSUSE Leap 16.1 supports Lyrical'
for combination in '16.1 rolling' '16.1 humble' 'tumbleweed jazzy' 'tumbleweed humble' 'tumbleweed invalid'; do
    read -r SOURCE_BUILD_OS_VERSION SOURCE_BUILD_DISTRO <<< "$combination"
    run 2
    [[ ! -s $TEST_DOCKER_CALLS ]]
    grep -Fq 'is not offered for opensuse' "$sandbox/stderr"
    pass "unsupported openSUSE source selection rejected before Docker: $combination"
done
SOURCE_BUILD_OS_VERSION=15.6 SOURCE_BUILD_DISTRO=''
run 2
[[ ! -s $TEST_DOCKER_CALLS ]]
grep -Fq 'SOURCE_BUILD_OS_VERSION must be tumbleweed or 16.1 for openSUSE' "$sandbox/stderr"
pass 'unsupported openSUSE release rejected before Docker'
export SOURCE_BUILD_OS=arch SOURCE_BUILD_OS_VERSION=arch SOURCE_BUILD_DISTRO=''
run 0
grep -Fq 'archlinux/archlinux:latest bash' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_DISTRO=rolling' "$TEST_DOCKER_CALLS"
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 1 ]]
pass 'Arch Linux defaults to the Rolling source build'
SOURCE_BUILD_DISTRO=lyrical SOURCE_BUILD_CACHE_MODE=on SOURCE_BUILD_ACTION=prepare
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
grep -Fq 'source-build-prepare:/home/builder/ros2_lyrical/exact.repos' "$TEST_DOCKER_CALLS"
pass 'Arch Linux supports Lyrical and prepared snapshot collection'
for combination in 'arch humble' 'arch jazzy' 'arch invalid'; do
    SOURCE_BUILD_DISTRO=${combination#arch }
    run 2
    [[ ! -s $TEST_DOCKER_CALLS ]]
    grep -Fq 'is not offered for arch' "$sandbox/stderr"
    pass "unsupported Arch Linux source selection rejected before Docker: $combination"
done
SOURCE_BUILD_OS_VERSION=rolling SOURCE_BUILD_DISTRO=''
run 2
[[ ! -s $TEST_DOCKER_CALLS ]]
grep -Fq 'SOURCE_BUILD_OS_VERSION must be arch for Arch Linux' "$sandbox/stderr"
pass 'unsupported Arch Linux release rejected before Docker'
export SOURCE_BUILD_OS=alpine SOURCE_BUILD_OS_VERSION=3.25 SOURCE_BUILD_DISTRO=''
run 0
grep -Fq 'alpine:3.25 sh -c apk add --no-cache --quiet bash >/dev/null; exec bash "$@" sh tests/source-build.sh' "$TEST_DOCKER_CALLS"
grep -Fq 'SOURCE_BUILD_DISTRO=rolling' "$TEST_DOCKER_CALLS"
[[ $(grep -c '^run ' "$TEST_DOCKER_CALLS") == 1 ]]
pass 'Alpine Linux defaults to the Rolling source build'
SOURCE_BUILD_DISTRO=lyrical SOURCE_BUILD_CACHE_MODE=on SOURCE_BUILD_ACTION=prepare
run 0
grep -Fq 'SOURCE_BUILD_DISTRO=lyrical' "$TEST_DOCKER_CALLS"
grep -Fq 'source-build-prepare:/home/builder/ros2_lyrical/exact.repos' "$TEST_DOCKER_CALLS"
pass 'Alpine Linux supports Lyrical and prepared snapshot collection'
for combination in '3.25 humble' '3.25 jazzy' '3.25 invalid'; do
    SOURCE_BUILD_DISTRO=${combination#3.25 }
    run 2
    [[ ! -s $TEST_DOCKER_CALLS ]]
    grep -Fq 'is not offered for alpine' "$sandbox/stderr"
    pass "unsupported Alpine Linux source selection rejected before Docker: $combination"
done
SOURCE_BUILD_OS_VERSION=3.20 SOURCE_BUILD_DISTRO=''
run 2
[[ ! -s $TEST_DOCKER_CALLS ]]
grep -Fq 'SOURCE_BUILD_OS_VERSION must be 3.25 for Alpine Linux' "$sandbox/stderr"
pass 'unsupported Alpine Linux release rejected before Docker'
unset SOURCE_BUILD_OS SOURCE_BUILD_OS_VERSION
printf 'Passed %s build orchestration cases\n' "$count"
