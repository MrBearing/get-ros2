#!/usr/bin/env bash
# Run only inside a disposable Ubuntu or Debian container: prepare, build, and exercise ROS 2.
set -euo pipefail
[[ ${SOURCE_BUILD_TEST_CONTAINER:-} == 1 ]] || { echo 'Run this test in a disposable container with SOURCE_BUILD_TEST_CONTAINER=1.' >&2; exit 1; }
directory=$(cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=tests/build-parallelism.sh
source "$directory/build-parallelism.sh"
source_build_configure
# shellcheck source=tests/build-cache.sh
source "$directory/build-cache.sh"
source_cache_validate
phase=${SOURCE_BUILD_PHASE:-all}
case "$phase" in all|prepare|build) ;; *) source_build_error 'SOURCE_BUILD_PHASE must be all, prepare, or build.'; exit 2 ;; esac
setup_script=${1:-$directory/../setup-source.sh}
# CI selects stable distributions explicitly; an unset value exercises Rolling's default.
# shellcheck source=tests/build-parallelism.sh
source /etc/os-release
case "${ID:?Unsupported container image:} $VERSION_ID:${SOURCE_BUILD_DISTRO:-}" in
    ubuntu\ 22.04:|ubuntu\ 22.04:humble) distro=humble ;;
    ubuntu\ 24.04:|ubuntu\ 24.04:jazzy) distro=jazzy ;;
    ubuntu\ 26.04:) distro=rolling ;;
    ubuntu\ 26.04:lyrical|ubuntu\ 26.04:rolling) distro=$SOURCE_BUILD_DISTRO ;;
    debian\ 12:|debian\ 12:jazzy) distro=jazzy ;;
    debian\ 13:) distro=rolling ;;
    debian\ 13:lyrical|debian\ 13:rolling) distro=$SOURCE_BUILD_DISTRO ;;
    fedora\ 43:|fedora\ 43:lyrical) distro=lyrical ;;
    fedora\ 44:) distro=rolling ;;
    fedora\ 44:lyrical|fedora\ 44:rolling) distro=$SOURCE_BUILD_DISTRO ;;
    # Tumbleweed reports a snapshot date as VERSION_ID, so only its id identifies it.
    opensuse-tumbleweed\ *) distro=${SOURCE_BUILD_DISTRO:-rolling} ;;
    opensuse-leap\ 16.1:|opensuse-leap\ 16.1:lyrical) distro=lyrical ;;
    # Arch Linux reports its image build date as VERSION_ID, so only its id identifies it.
    arch\ *) distro=${SOURCE_BUILD_DISTRO:-rolling} ;;
    # Alpine Linux reports a patch version, so the row matches the 3.24 prefix.
    alpine\ 3.24*:) distro=rolling ;;
    alpine\ 3.24*:lyrical|alpine\ 3.24*:rolling) distro=$SOURCE_BUILD_DISTRO ;;
    *) echo 'Unsupported OS/source distribution combination.' >&2; exit 2 ;;
esac
setup_args=(--yes --distro "$distro")
[[ -n ${SOURCE_BUILD_DISTRO:-} ]] || [[ $distro != rolling ]] || setup_args=(--yes)
case "$distro" in
    humble|jazzy) skip='fastcdr rti-connext-dds-6.0.1 urdfdom_headers' ;;
    lyrical|rolling) skip='fastcdr rti-connext-dds-7.7.0 urdfdom_headers' ;;
esac
if [[ $phase != build ]]; then
    cp "$setup_script" /tmp/source-setup-under-test.sh
    setup_script=/tmp/source-setup-under-test.sh
    if [[ $ID == fedora ]]; then
        # The setup script installs the ROS 2 toolchain; only these test helpers are extra.
        # util-linux provides runuser, and time reports the build measurements.
        dnf -y install sudo time util-linux
    elif [[ $ID == opensuse-tumbleweed || $ID == opensuse-leap ]]; then
        zypper --non-interactive -q refresh
        zypper --non-interactive -q install -y sudo time util-linux shadow
    elif [[ $ID == arch ]]; then
        pacman -Sy --noconfirm
        pacman -S --needed --noconfirm sudo time util-linux shadow
    elif [[ $ID == alpine ]]; then
        apk update --no-cache
        apk add --no-cache --quiet sudo time util-linux shadow
    else
        apt-get -o APT::Update::Error-Mode=any update
        apt-get install -y --no-install-recommends sudo ca-certificates time
    fi
    if ! id builder >/dev/null 2>&1; then useradd --create-home --shell /bin/bash builder; fi
    printf 'builder ALL=(ALL) NOPASSWD:ALL\n' > /etc/sudoers.d/source-build-test
    chmod 440 /etc/sudoers.d/source-build-test
    # Exercise both user entry points; the second run must reuse system configuration.
    runuser -u builder -- sh "$setup_script" "${setup_args[@]}"
    runuser -u builder -- sudo sh "$setup_script" "${setup_args[@]}"
    if [[ ${SOURCE_BUILD_CACHE:-off} == on ]]; then source_cache_install; fi
    [[ $(stat -c %U /home/builder/.ros/rosdep/sources.cache) == builder ]]
fi
if [[ ${SOURCE_BUILD_CACHE:-off} == on && -d /cache ]]; then
    chown -R -h builder:builder /cache
fi
runuser -u builder -- env DISTRO="$distro" SKIP_KEYS="$skip" BUILD_HELPER="$directory/build-parallelism.sh" CACHE_HELPER="$directory/build-cache.sh" BUILD_PHASE="$phase" bash <<'BUILD'
set -euo pipefail
cd "$HOME"
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
# musl treats every locale as UTF-8 and ships no locale utility to confirm it.
if command -v locale >/dev/null 2>&1; then [[ $(locale charmap) == UTF-8 ]]; fi
packages=(demo_nodes_cpp demo_nodes_py ros2run)
if [[ $BUILD_PHASE != build ]]; then
    mkdir -p "ros2_$DISTRO/src"
    cd "ros2_$DISTRO"
    curl -fL --proto '=https' --proto-redir '=https' "https://raw.githubusercontent.com/ros2/ros2/$DISTRO/ros2.repos" -o ros2.repos
    vcs import --recursive --input ros2.repos src
    vcs export --exact src > exact.repos
    # Resolve only the packages exercised below and their recursive dependencies.
    # Do not require binary dependencies of unrelated GUI/examples in the manifest.
    colcon list --packages-up-to "${packages[@]}" --paths-only > build-package-paths.txt
    mapfile -t dependency_paths < build-package-paths.txt
    ((${#dependency_paths[@]} > 0)) || { echo 'No source packages selected for the communication check.' >&2; exit 2; }
    rosdep install --from-paths "${dependency_paths[@]}" --ignore-src --rosdistro "$DISTRO" -y --skip-keys "$SKIP_KEYS"
    # shellcheck source=tests/build-cache.sh
    source "$CACHE_HELPER"
    if [[ ${SOURCE_BUILD_CACHE:-off} == on ]]; then source_cache_context; fi
    touch .source-build-prepared
    if [[ $BUILD_PHASE == prepare ]]; then exit 0; fi
else
    cd "ros2_$DISTRO"
    [[ -f .source-build-prepared ]] || { echo 'Missing prepared source workspace.' >&2; exit 2; }
fi
# Build the C++ and Python demos, CLI, and their complete dependency closure from source.
# shellcheck source=tests/build-parallelism.sh
source "$BUILD_HELPER"
source_build_configure
# shellcheck source=tests/build-cache.sh
source "$CACHE_HELPER"
source_cache_enable
# Sample total container memory, including page cache; time's RSS is per process.
memory_file=/sys/fs/cgroup/memory.current
[[ -r $memory_file ]] || memory_file=/sys/fs/cgroup/memory/memory.usage_in_bytes
monitor=
if [[ -r $memory_file ]]; then
    (
        peak=0
        while true; do
            current=$(cat "$memory_file")
            if ((current > peak)); then peak=$current; printf '%s\n' "$peak" > build-memory-peak.txt; fi
            sleep 1
        done
    ) &
    monitor=$!
fi
stop_monitor() {
    if [[ -n $monitor ]]; then kill "$monitor" 2>/dev/null || true; wait "$monitor" 2>/dev/null || true; fi
}
trap stop_monitor EXIT
build_status=0
/usr/bin/time -o build-metrics.txt -f 'elapsed_seconds=%e\nmax_process_rss_kib=%M' \
    colcon build --symlink-install "${BUILD_COLCON_ARGS[@]}" \
    --packages-up-to "${packages[@]}" \
    --cmake-args -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF || build_status=$?
stop_monitor
trap - EXIT
{
    printf 'profile=%s\npackage_workers=%s\ncompiler_jobs=%s\ncargo_jobs=%s\n' \
        "$BUILD_PROFILE" "$BUILD_WORKERS" "$BUILD_JOBS" "${CARGO_BUILD_JOBS:-default}"
    printf 'effective_cpus=%s\neffective_memory_bytes=%s\n' "$BUILD_CPUS" "$BUILD_MEMORY_BYTES"
    printf 'cache_mode=%s\n' "${SOURCE_BUILD_CACHE:-off}"
    printf 'sampled_peak_container_bytes=%s\nbuild_exit_code=%s\n' "$(cat build-memory-peak.txt 2>/dev/null || echo unavailable)" "$build_status"
} >> build-metrics.txt
cat build-metrics.txt
source_cache_stats
((build_status == 0)) || exit "$build_status"
set +u
source install/local_setup.bash
set -u
export ROS_DOMAIN_ID=83
ros2 run demo_nodes_cpp talker > talker.log 2>&1 &
talker=$!
ros2 run demo_nodes_py listener > listener.log 2>&1 &
listener=$!
trap 'kill "$talker" "$listener" 2>/dev/null || true; wait "$talker" "$listener" 2>/dev/null || true' EXIT
for ((attempt=0; attempt<60; attempt++)); do
    if grep -q 'I heard:' listener.log && grep -q 'Publishing:' talker.log; then
        echo 'Source-built C++ talker and Python listener communicated successfully.'
        exit 0
    fi
    kill -0 "$talker" "$listener" || { cat talker.log listener.log >&2; exit 1; }
    sleep 1
done
cat talker.log listener.log >&2
echo 'Timed out waiting for source-built nodes to communicate.' >&2
exit 1
BUILD
