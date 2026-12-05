#!/usr/bin/env bash
# Prepare a fresh environment, then build with optional compiler/download caches.
set -euo pipefail
# SOURCE_BUILD_OS selects the container image family; UBUNTU_VERSION stays the
# Ubuntu shorthand so existing callers keep working.
os=${SOURCE_BUILD_OS:-ubuntu}
os_version=${SOURCE_BUILD_OS_VERSION:-${UBUNTU_VERSION:-}}
case "$os" in ubuntu|debian|fedora|opensuse|arch|alpine) ;; *) echo 'SOURCE_BUILD_OS must be ubuntu, debian, fedora, opensuse, arch, or alpine.' >&2; exit 2 ;; esac
if [[ $os == ubuntu ]]; then
    case ${os_version:-} in 22.04|24.04|26.04) ;; *) echo 'UBUNTU_VERSION must be 22.04, 24.04, or 26.04.' >&2; exit 2 ;; esac
    case "$os_version:${SOURCE_BUILD_DISTRO:-}" in
        22.04:|22.04:humble) distro=humble ;;
        24.04:|24.04:jazzy) distro=jazzy ;;
        26.04:|26.04:lyrical) distro=lyrical ;;
        26.04:rolling) distro=rolling ;;
        *) echo 'Unsupported Ubuntu/source distribution combination.' >&2; exit 2 ;;
    esac
elif [[ $os == debian ]]; then
    case ${os_version:-} in bookworm|trixie) ;; *) echo 'SOURCE_BUILD_OS_VERSION must be bookworm or trixie for Debian.' >&2; exit 2 ;; esac
    case "$os_version:${SOURCE_BUILD_DISTRO:-}" in
        bookworm:|bookworm:jazzy) distro=jazzy ;;
        trixie:|trixie:lyrical|trixie:rolling) distro=${SOURCE_BUILD_DISTRO:-rolling} ;;
        *) echo 'Unsupported Debian/source distribution combination.' >&2; exit 2 ;;
    esac
elif [[ $os == fedora ]]; then
    # Fedora's repository publishes one release series per Fedora release, matching setup-source.sh.
    case ${os_version:-} in 43|44) ;; *) echo 'SOURCE_BUILD_OS_VERSION must be 43 or 44 for Fedora.' >&2; exit 2 ;; esac
    case "$os_version:${SOURCE_BUILD_DISTRO:-}" in
        44:|44:lyrical|44:rolling) distro=${SOURCE_BUILD_DISTRO:-rolling} ;;
        43:|43:lyrical) distro=lyrical ;;
        *) echo 'Unsupported Fedora/source distribution combination.' >&2; exit 2 ;;
    esac
elif [[ $os == opensuse ]]; then
    # openSUSE has no ROS 2 repository package, so the image name differs from the OS shorthand.
    case ${os_version:-} in tumbleweed|16.1) ;; *) echo 'SOURCE_BUILD_OS_VERSION must be tumbleweed or 16.1 for openSUSE.' >&2; exit 2 ;; esac
    case "$os_version:${SOURCE_BUILD_DISTRO:-}" in
        tumbleweed:|tumbleweed:lyrical|tumbleweed:rolling) distro=${SOURCE_BUILD_DISTRO:-rolling} ;;
        16.1:|16.1:lyrical) distro=lyrical ;;
        *) echo 'Unsupported openSUSE/source distribution combination.' >&2; exit 2 ;;
    esac
elif [[ $os == arch ]]; then
    # Arch Linux publishes no ROS 2 packages at all, and its image is named after the distro.
    case ${os_version:-} in arch) ;; *) echo 'SOURCE_BUILD_OS_VERSION must be arch for Arch Linux.' >&2; exit 2 ;; esac
    case "$os_version:${SOURCE_BUILD_DISTRO:-}" in
        arch:|arch:lyrical|arch:rolling) distro=${SOURCE_BUILD_DISTRO:-rolling} ;;
        *) echo 'Unsupported Arch Linux/source distribution combination.' >&2; exit 2 ;;
    esac
else
    # Alpine Linux publishes no ROS 2 packages at all, and its image carries the release.
    case ${os_version:-} in 3.25) ;; *) echo 'SOURCE_BUILD_OS_VERSION must be 3.25 for Alpine Linux.' >&2; exit 2 ;; esac
    case "$os_version:${SOURCE_BUILD_DISTRO:-}" in
        3.25:|3.25:lyrical|3.25:rolling) distro=${SOURCE_BUILD_DISTRO:-rolling} ;;
        *) echo 'Unsupported Alpine Linux/source distribution combination.' >&2; exit 2 ;;
    esac
fi
# The container image to run: "$os:$os_version" everywhere except openSUSE and Arch Linux,
# whose published images are named after the distribution rather than the data/ id.
base_image=$os:$os_version
if [[ $os == opensuse ]]; then
    if [[ $os_version == tumbleweed ]]; then base_image=opensuse/tumbleweed:latest; else base_image=opensuse/leap:16.1; fi
elif [[ $os == arch ]]; then
    base_image=archlinux/archlinux:latest
fi
profile=${SOURCE_BUILD_PROFILE:-auto}
cache=${SOURCE_BUILD_CACHE_MODE:-off}
action=${SOURCE_BUILD_ACTION:-all}
case "$cache" in on|off|benchmark) ;; *) echo 'SOURCE_BUILD_CACHE_MODE must be on, off, or benchmark.' >&2; exit 2 ;; esac
case "$action" in prepare|build|all) ;; *) exit 2 ;; esac
if [[ $profile == benchmark ]]; then
    [[ $cache != benchmark ]] || { echo 'Compare concurrency and caching in separate runs.' >&2; exit 2; }
    cache=off
    [[ -z ${SOURCE_BUILD_WORKERS:-} && -z ${SOURCE_BUILD_JOBS:-} ]] || {
        echo 'The benchmark profile compares fixed baseline, auto, and low-memory settings; numeric overrides are not allowed.' >&2; exit 2;
    }
fi
installer=${1:?Usage: run-source-build.sh SETUP_SCRIPT}
# shellcheck disable=SC2191  # the docker -e arguments are literal "NAME=value" strings.
common=(--init -e SOURCE_BUILD_TEST_CONTAINER=1 -e DEBIAN_FRONTEND=noninteractive
    -v "$PWD:/workspace:ro" -w /workspace)
# Azure DNS timed out on hosted runners; public resolvers answered in diagnostics.
# Scope the workaround to CI containers, retaining local Docker DNS settings.
if [[ ${GITHUB_ACTIONS:-} == true ]]; then
    common+=(--dns 1.1.1.1 --dns 8.8.8.8)
fi
# shellcheck disable=SC2191  # the docker -e arguments are literal "NAME=value" strings.
settings=(-e SOURCE_BUILD_WORKERS="${SOURCE_BUILD_WORKERS:-}" -e SOURCE_BUILD_JOBS="${SOURCE_BUILD_JOBS:-}" -e SOURCE_BUILD_DISTRO="$distro")
# The Alpine base image ships busybox ash only, so install bash before the test script runs.
# The prepared image keeps bash, so only the first phase pays for the installation.
test_command=(bash)
if [[ $os == alpine ]]; then
    test_command=(sh -c 'apk add --no-cache --quiet bash >/dev/null; exec bash "$@"' sh)
fi
collect() {
    local container=$1 target="_ci/source-build/$1" item
    mkdir -p "$target"
    docker logs "$container" > "$target/container.log" 2>&1 || true
    for item in exact.repos build-package-paths.txt log talker.log listener.log build-metrics.txt build-memory-peak.txt cache-context.txt cache-toolchain.txt ccache-stats.txt sccache-stats.json sccache-stop.txt; do
        docker cp "$container:/home/builder/ros2_$distro/$item" "$target/" || true
    done
}
# Keep the direct uncached invocation available for local checks.
if [[ $action == all && $cache == off && $profile != benchmark ]]; then
    docker run --name source-build "${common[@]}" "${settings[@]}" -e SOURCE_BUILD_CACHE=off \
        -e SOURCE_BUILD_PROFILE="$profile" "$base_image" "${test_command[@]}" tests/source-build.sh "$installer"
    exit 0
fi
image=get-ros2-source-benchmark
if [[ $action != build ]]; then
    prepare_started=$SECONDS
    prepare_cache=off
    [[ $cache == off ]] || prepare_cache=on
    prepare_profile=$profile
    [[ $profile != benchmark ]] || prepare_profile=auto
    docker run --name source-build-prepare "${common[@]}" "${settings[@]}" \
        -e SOURCE_BUILD_PHASE=prepare -e SOURCE_BUILD_CACHE="$prepare_cache" -e SOURCE_BUILD_PROFILE="$prepare_profile" \
        "$base_image" "${test_command[@]}" tests/source-build.sh "$installer"
    docker commit source-build-prepare "$image" >/dev/null
    collect source-build-prepare
    printf 'prepare_seconds=%s\n' "$((SECONDS - prepare_started))" > _ci/source-build/source-build-prepare/phase-metrics.txt
    docker rm source-build-prepare >/dev/null
    if [[ $action == prepare ]]; then exit 0; fi
fi
trap 'docker image rm "$image" >/dev/null 2>&1 || true' EXIT
mkdir -p _ci/source-cache
if [[ $cache == benchmark && -n $(find _ci/source-cache -mindepth 1 -print -quit) ]]; then
    echo 'A cache benchmark requires an empty _ci/source-cache directory.' >&2; exit 2
fi
modes=(normal)
[[ $profile != benchmark ]] || modes=(baseline auto low-memory)
[[ $cache != benchmark ]] || modes=(no-cache cold warm)
status=0
for mode in "${modes[@]}"; do
    build_started=$SECONDS
    build_profile=$profile build_cache=$cache
    [[ $profile != benchmark ]] || build_profile=$mode
    if [[ $cache == benchmark ]]; then
        build_cache=on
        [[ $mode != no-cache ]] || build_cache=off
    fi
    container=source-build-$mode
    mount=()
    if [[ $build_cache == on ]]; then mount=(-v "$PWD/_ci/source-cache:/cache"); fi
    docker run --name "$container" "${common[@]}" "${settings[@]}" "${mount[@]}" \
        -e SOURCE_BUILD_PHASE=build -e SOURCE_BUILD_PROFILE="$build_profile" -e SOURCE_BUILD_CACHE="$build_cache" \
        "$image" "${test_command[@]}" tests/source-build.sh "$installer" || status=1
    collect "$container"
    printf 'container_seconds=%s\n' "$((SECONDS - build_started))" > "_ci/source-build/$container/phase-metrics.txt"
    docker rm "$container" >/dev/null
done
exit "$status"
