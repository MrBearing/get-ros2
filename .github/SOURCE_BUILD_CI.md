# Source-build CI controls

The source-build checks compile the C++/Python demos, CLI, and their dependency closure on Ubuntu 22.04, 24.04, and 26.04, on Debian 12 (bookworm) and 13 (trixie), on Fedora 43 and 44, on the experimental openSUSE Tumbleweed and openSUSE Leap 16.1 targets, and on the experimental Arch Linux target, using native amd64/arm64 and x86_64/aarch64 runners. Every normal run starts with a clean `ubuntu:`, `debian:`, `fedora:`, `opensuse/tumbleweed:`, `opensuse/leap:`, or `archlinux/archlinux:` container and runs source environment setup. These controls configure the CI build, not `setup-source.sh` itself.

CI explicitly selects Humble on 22.04, Jazzy on 24.04, and Lyrical on 26.04. Ubuntu 26.04 repository CI also builds Rolling on both architectures. Debian and Fedora are source-only targets: the official ROS 2 repository packages publish development tools for their supported releases and no `ros-<distro>-*` binary packages, so they have no published-installer checks and appear only in source-build workflows. Debian CI selects Jazzy on bookworm and Rolling on trixie, and `published-source-debian-trixie.yml` checks Lyrical on the published script. Fedora CI selects Lyrical on 43 and Rolling on 44, and `published-source-fedora-44.yml` and `published-source-fedora-43.yml` check Rolling and Lyrical on the published script. openSUSE is an experimental source-only target with no published openSUSE packages at all, so it has no published-installer checks either; openSUSE CI selects Rolling on Tumbleweed and Lyrical on Leap 16.1, and `published-source-opensuse-tumbleweed.yml`, `published-source-opensuse-rolling.yml`, and `published-source-opensuse-leap-16-1.yml` check Lyrical, Rolling, and Leap Lyrical on the published script. Arch Linux is an experimental source-only target with no published Arch Linux packages at all, so it has no published-installer checks either; Arch Linux CI selects Rolling and also accepts Lyrical, and `published-source-arch.yml` and `published-source-arch-rolling.yml` check Lyrical and Rolling on the published script. Alpine Linux is an experimental source-only target with no published Alpine Linux packages at all, so it has no published-installer checks either; Alpine Linux CI selects Rolling on 3.25 and also accepts Lyrical, and `published-source-alpine.yml` and `published-source-alpine-rolling.yml` check Lyrical and Rolling on the published script. Alpine Linux has **no compiled source build in CI yet**: the rosdistro rosdep database lists only a few hundred Alpine entries against roughly two thousand for Ubuntu, and the demo dependency closure needs `python3-flake8-quotes`, `python3-osrf-pycommon`, `python3-pytest-timeout`, `python3-typing-extensions`, `python3-types-pyyaml`, `clang`, `liblttng-ust-dev`, `pybind11-dev`, `acl`, `benchmark`, and `nlohmann-json-dev`, none of which has an Alpine entry, so `rosdep install` stops before compilation. Alpine setup, apk diagnostics, the `alpine:3.25` container image, the driver combinations, and the cache prefixes are wired and tested; enable the `source-build` job in `check-alpine.yml` when the upstream rosdistro coverage lands. `published-source-rolling.yml` and `published-source-debian-rolling.yml` check the verified published script separately, with cache-free scheduled builds. They can fail until a release with Rolling support is deployed. The reusable `check-source.yml` accepts a `distro` input; empty keeps the OS-matching stable CI selection. Source-build artifacts include the selected distribution in their names to separate stable and Rolling results.

Debian checks run through the reusable `check-debian.yml`, Fedora checks through the reusable `check-fedora.yml`, openSUSE checks through the reusable `check-opensuse.yml`, Arch Linux checks through the reusable `check-arch.yml`, and Alpine Linux checks through the reusable `check-alpine.yml`, which mirror `check-ubuntu.yml` for shell and script tests and then call `check-source.yml`. `check-opensuse.yml` maps `tumbleweed` to `opensuse/tumbleweed:latest` and `16.1` to `opensuse/leap:16.1`, and `check-arch.yml` maps `arch` to `archlinux/archlinux:latest`, because openSUSE and Arch Linux publish no `ros-<distro>-*` repository package and their images are not named after the `data/platforms.toml` id. `check-alpine.yml` maps `3.25` to `alpine:3.25` and runs the suites through `.github/scripts/alpine-check.sh`, because the Alpine base image ships busybox ash only and the script installs bash and shellcheck with apk first. `tests/errors.sh` and `tests/run.sh` are excluded on Debian, Fedora, openSUSE, Arch Linux, and Alpine Linux: they exercise `install.sh` against the host OS, which those systems reject before any package-manager step. FreeBSD is an experimental source-only target with no published FreeBSD packages, and it is the one target with **no container-based checks at all**: GitHub hosts no FreeBSD runner and FreeBSD binaries cannot execute on the Linux kernel, so `check-freebsd.yml` runs shellcheck plus the mock `pkg` suites (`tests/source-setup.sh`, `tests/environment.sh`, `tests/regression.sh`) on ubuntu-24.04 instead. It has no `check-source.yml` call either: the rosdistro rosdep database lists FreeBSD entries for 227 keys, and the demo dependency closure needs `python3-osrf-pycommon`, `python3-types-pyyaml`, `clang`, `acl`, and `nlohmann-json-dev`, none of which has a FreeBSD entry. The manual verification path boots the official FreeBSD cloudinit qcow2 image under QEMU and runs the generated `setup-source.sh` end to end.

Dependency resolution uses the same recursive package selection as the build (`demo_nodes_cpp`, `demo_nodes_py`, and `ros2run`), rather than every package in the source manifest. This avoids requiring binary dependencies of unrelated GUI packages/examples and still fails on unresolved dependencies in the tested closure. Artifacts record the selected paths in `build-package-paths.txt`. These checks do not validate a complete workspace build; the user's printed full-workspace build commands may require additional dependencies.

Every source setup run reports the rosdep coverage of the development tools it installed, as `rosdep db --os=<os>:<version>` entries for the detected OS. The report is read-only, installs nothing, and never stops setup, so it is safe in every workflow; the setup logs of each source-build job record the counts. A target whose report names uncovered keys is a rosdistro coverage gap, not a setup defect: Alpine Linux 3.25 reports its missing keys there, which is why its CI has no compiled source build job.

## Concurrency

The per-OS repository and published-source workflows accept these **Run workflow** inputs:

| Input | Default | Meaning |
| --- | --- | --- |
| `source_profile` | `auto` | `auto`, `low-memory`, or `baseline` |
| `source_package_workers` | empty | Concurrent colcon packages; a positive integer, or automatic when empty |
| `source_compiler_jobs` | empty | Make/CMake/Cargo jobs per package; a positive integer, or automatic when empty |

The repository workflows also accept `benchmark` to run the three-profile comparison for that OS. Numeric overrides require the `auto` profile. Reusable `check-source.yml` takes the same values as `profile`, `package_workers`, and `compiler_jobs`.

- **Auto:** use the smaller of available CPUs and a memory budget. Reserve 1 GiB for tools/the OS and allow roughly 3 GiB per compiler job. Select up to two concurrent packages and divide the budget between them. Respect Linux CPU affinity and exposed cgroup v1/v2 CPU quotas and memory limits. Explicit settings must fit within this budget.
- **Low-memory:** one package and one compiler job, including Cargo. This reduces concurrency but does not guarantee a build can fit in any amount of memory.
- **Baseline:** the previous sequential colcon configuration with two Make/CMake jobs and Cargo's default concurrency, for comparison. It does not apply auto's resource budget.

For example, four CPUs with adequate memory select two packages with two compiler jobs each. An eight-CPU container limited to 4 GiB selects one package with one job. With 8 GiB it selects two packages with one job each. `source_compiler_jobs=4` on a four-CPU runner with adequate memory reduces automatic package concurrency to one. Specifying both numbers gives an explicit configuration; invalid or oversubscribed values fail before APT/source setup.

The memory budget describes the runner/container allocation and assumes a clean CI environment; it does not measure currently free RAM. Large individual compiler processes can exceed the per-job estimate. In the recorded Lyrical run, the maximum recorded per-process RSS was about 4 GiB, and reducing concurrency did not substantially lower peak total container memory. Allocate sufficient memory for individual packages even in low-memory mode.

The helper sets `MAKEFLAGS`, `CMAKE_BUILD_PARALLEL_LEVEL`, and `CARGO_BUILD_JOBS` to coordinate nested builds. Packages may have their own build-tool overrides; these settings are a concurrency budget, not a strict memory or process limit. Defaults remain conservative and must be evaluated using recorded measurements.

For a local disposable container, the corresponding environment variables are `SOURCE_BUILD_PROFILE`, `SOURCE_BUILD_WORKERS`, and `SOURCE_BUILD_JOBS`. `SOURCE_BUILD_OS` (default `ubuntu`) and `SOURCE_BUILD_OS_VERSION` select the container family and release; `SOURCE_BUILD_DISTRO` selects the source distribution.

```sh
# Ubuntu 24.04 / Jazzy
docker run --rm --init --cpus=4 --memory=16g \
  -e SOURCE_BUILD_TEST_CONTAINER=1 -e DEBIAN_FRONTEND=noninteractive \
  -e SOURCE_BUILD_PROFILE=auto -e SOURCE_BUILD_WORKERS=2 -e SOURCE_BUILD_JOBS=2 \
  -v "$PWD:/workspace:ro" -w /workspace \
  ubuntu:24.04 bash tests/source-build.sh

# Debian 13 (trixie) / Rolling
docker run --rm --init --cpus=4 --memory=16g \
  -e SOURCE_BUILD_TEST_CONTAINER=1 -e DEBIAN_FRONTEND=noninteractive \
  -e SOURCE_BUILD_OS=debian -e SOURCE_BUILD_OS_VERSION=trixie \
  -e SOURCE_BUILD_DISTRO=rolling -e SOURCE_BUILD_PROFILE=auto \
  -v "$PWD:/workspace:ro" -w /workspace \
  debian:trixie bash tests/source-build.sh

# Fedora 44 / Rolling
docker run --rm --init --cpus=4 --memory=16g \
  -e SOURCE_BUILD_TEST_CONTAINER=1 \
  -e SOURCE_BUILD_OS=fedora -e SOURCE_BUILD_OS_VERSION=44 \
  -e SOURCE_BUILD_DISTRO=rolling -e SOURCE_BUILD_PROFILE=auto \
  -v "$PWD:/workspace:ro" -w /workspace \
  fedora:44 bash tests/source-build.sh

# openSUSE Tumbleweed / Rolling
docker run --rm --init --cpus=4 --memory=16g \
  -e SOURCE_BUILD_TEST_CONTAINER=1 \
  -e SOURCE_BUILD_OS=opensuse -e SOURCE_BUILD_OS_VERSION=tumbleweed \
  -e SOURCE_BUILD_DISTRO=rolling -e SOURCE_BUILD_PROFILE=auto \
  -v "$PWD:/workspace:ro" -w /workspace \
  opensuse/tumbleweed:latest bash tests/source-build.sh

# openSUSE Leap 16.1 / Lyrical
docker run --rm --init --cpus=4 --memory=16g \
  -e SOURCE_BUILD_TEST_CONTAINER=1 \
  -e SOURCE_BUILD_OS=opensuse -e SOURCE_BUILD_OS_VERSION=16.1 \
  -e SOURCE_BUILD_DISTRO=lyrical -e SOURCE_BUILD_PROFILE=auto \
  -v "$PWD:/workspace:ro" -w /workspace \
  opensuse/leap:16.1 bash tests/source-build.sh

# Arch Linux / Rolling
docker run --rm --init --cpus=4 --memory=16g \
  -e SOURCE_BUILD_TEST_CONTAINER=1 \
  -e SOURCE_BUILD_OS=arch -e SOURCE_BUILD_OS_VERSION=arch \
  -e SOURCE_BUILD_DISTRO=rolling -e SOURCE_BUILD_PROFILE=auto \
  -v "$PWD:/workspace:ro" -w /workspace \
  archlinux/archlinux:latest bash tests/source-build.sh

# Alpine Linux 3.25 / Rolling (prepare phase only: rosdep has no Alpine entries for
# keys the demo closure needs, so the build phase stops during dependency resolution)
docker run --rm --init --cpus=4 --memory=16g \
  -e SOURCE_BUILD_TEST_CONTAINER=1 \
  -e SOURCE_BUILD_OS=alpine -e SOURCE_BUILD_OS_VERSION=3.25 \
  -e SOURCE_BUILD_DISTRO=rolling -e SOURCE_BUILD_PROFILE=auto \
  -v "$PWD:/workspace:ro" -w /workspace \
  alpine:3.25 bash tests/source-build.sh
```

## Measurements and comparison

Each build logs detected resources and effective concurrency and saves `build-metrics.txt`. It records compilation elapsed seconds, GNU time's maximum per-process RSS, and the peak sampled **total container memory usage** (including page cache) during compilation. Memory sampling occurs once per second; brief peaks can be missed. Setup/download time is outside the compilation timer. Communication with the source-built talker/listener is checked after compilation and can still fail even when the compiler exits successfully.

Run **Benchmark source-build parallelism** to compare all three profiles on every supported OS/architecture. It prepares sources/dependencies once per job, snapshots the container before compilation, then runs baseline, auto, and low-memory builds in separate containers from that snapshot. Each build starts without build/install/compiler caches and shares the same checked-out ROS revisions and installed APT packages. Logs, exact source revisions, and measurements are retained in artifacts and a workflow summary. Completed build containers are removed after collecting diagnostics to limit disk usage.

External dependencies downloaded by vendor packages during compilation may still track upstream branches. Network variability and runner variability also affect timings. Treat a single run as evidence for that run, and retain source manifests when comparing results. The benchmark does not enable compiler caching or change the normal CI triggers.

## Recorded comparison: 2026-10-06

All six native runner configurations passed all three builds and the C++ talker/Python listener communication checks (18 successful build/runtime checks). Within each job, the three exported source manifests were byte-identical. Runners reported four effective CPUs and approximately 16 GiB of memory; auto selected two concurrent packages with two Make/CMake/Cargo jobs each.

Measurements were taken from commit `0ccfe4f`. After observing Lyrical's memory use, the scheduling estimate was increased from 1.5 to 3 GiB per compiler job. The updated selector was checked against all six recorded resource allocations and still selects the benchmarked 2 × 2 configuration. Smaller memory allocations now select fewer jobs.

The following times cover compilation, including vendor dependency retrieval during compilation, and exclude setup and source checkout. Each value is one run, not a statistical guarantee for future runners or upstream revisions.

| Ubuntu / architecture | Baseline | Auto | Low-memory | Auto time reduction |
| --- | --- | --- | --- | --- |
| 22.04 / amd64 | 18m 41s | 13m 41s | 30m 17s | 26.7% |
| 22.04 / arm64 | 16m 36s | 9m 24s | 27m 19s | 43.4% |
| 24.04 / amd64 | 19m 17s | 13m 34s | 32m 19s | 29.6% |
| 24.04 / arm64 | 21m 58s | 12m 56s | 36m 38s | 41.1% |
| 26.04 / amd64 | 48m 33s | 37m 35s | 81m 26s | 22.6% |
| 26.04 / arm64 | 42m 24s | 25m 39s | 70m 36s | 39.5% |

Peak sampled total container memory, in MiB (including page cache):

| Ubuntu / architecture | Baseline | Auto | Low-memory |
| --- | --- | --- | --- |
| 22.04 / amd64 | 1876 | 1825 | 1295 |
| 22.04 / arm64 | 1955 | 1980 | 1369 |
| 24.04 / amd64 | 2016 | 1959 | 1411 |
| 24.04 / arm64 | 2166 | 2165 | 1529 |
| 26.04 / amd64 | 7902 | 8260 | 7894 |
| 26.04 / arm64 | 8368 | 8957 | 8896 |

For Lyrical, the maximum recorded per-process RSS was approximately 4 GiB, and sampled total container memory reached approximately 8–9 GiB. The low-memory profile reduced concurrency and increased runtime, but did not substantially reduce peak memory for this workload. It is not a substitute for sufficient RAM for individual compiler processes.

Evidence: [Ubuntu 22.04](https://github.com/MrBearing/get-ros2/actions/runs/37423453468), [Ubuntu 24.04](https://github.com/MrBearing/get-ros2/actions/runs/37423457184), [Ubuntu 26.04](https://github.com/MrBearing/get-ros2/actions/runs/37423461152). Artifacts include exact source revisions, build logs, communication logs, and raw measurements.

## Compiler and download caches

Normal source CI uses `source_cache=on`; select `off` in Run workflow to bypass restoration, storage, and compiler wrappers. `source_cache=benchmark` compares no-cache, cold cache, and warm cache builds from independent copies of one prepared environment, with the same ROS revisions and APT packages. This is separate from the concurrency benchmark, which always remains cache-free. The reusable workflow takes the option as `cache_mode`.

Every run still executes setup, rosdep, and a source checkout in a new Ubuntu, Debian, Fedora, openSUSE, Arch Linux, or Alpine Linux container. Compiler caches are mounted only for compilation. Build/install directories and entire installed environments are never restored. Links are executed again, and the source-built C++/Python communication check runs for every profile.

- C/C++: the distribution's ccache with compiler-content checks and no relaxed input checks; storage is limited to 512 MiB. PATH wrappers cover nested builds that use the detected compiler or search PATH. Hard-coded compiler paths can bypass caching.
- Rust: verified sccache 0.18.0 binaries from its official release, `RUSTC_WRAPPER`, and incremental compilation disabled; storage is limited to 768 MiB. Rust caches use a source-manifest namespace in addition to toolchain isolation, so changed source revisions cannot restore old Rust results. Obsolete Rust namespaces are discarded.
- Cargo downloads: compressed registry archives and Git databases are reused; each download category is pruned to 256 MiB after compilation. Cargo configuration, credentials, executable tools, extracted registry source trees, and target directories are not uploaded.
- Package downloads (APT, DNF on Fedora, Zypper on openSUSE, Pacman on Arch Linux, or apk on Alpine Linux) are not cached in this implementation. Index refresh, signed package resolution, and installation continue on every run. This avoids introducing root-owned package-cache mounts into the setup test; download caching can be revisited if measurements show it dominates remaining time.

Compiler restore prefixes separate the OS family and release (`ubuntu-24.04`, `debian-bookworm`, `fedora-44`, `opensuse-tumbleweed`, `arch`, `alpine-3.25`, …), native CPU architecture, compiler/tool binary contents, all installed APT/DNF/Zypper/Pacman/apk package versions, and the release build configuration. A source revision changes the save key while allowing compatible C++ objects to be restored and revalidated by ccache. Source/header/compiler-option changes are checked by the compiler cache, and system/toolchain package changes select a new prefix. Rust does not use the C++ cross-revision fallback. New run/attempt keys permit cache updates despite GitHub's immutable cache entries.

The prepared container writes `cache-context.txt` (toolchain namespace plus source-manifest digest) only when the prepare phase runs with caching enabled, so `cache_mode=off` runs have no context file and skip the cache-key step entirely.

PRs restore compatible caches but never upload them. Only main pushes and authorized manual workflow runs save caches, within GitHub's branch/repository cache isolation. No `pull_request_target` trigger is used. Scheduled published-source checks always use `off`, providing a regular fresh build. Restoration/storage errors are non-fatal; missing caches cause real compilation. Compiler errors still fail the check.

The workflow measures restore/save wall time separately from compilation and retains raw ccache counters and sccache JSON statistics in build artifacts. A cache benchmark can save its warmed branch cache for a subsequent normal manual run, which measures actual GitHub restoration overhead. Benchmark mode does not restore prior caches, keeping the cold measurement cold.

Not every compilation can be cached. sccache does not cache Rust crates that invoke the linker, including binaries, dynamic libraries, and procedural macro crates. Filesystem-reading procedural macros have known invalidation limitations. The fresh scheduled runs provide independent checks; cache hits do not substitute for compilation/runtime validation or guarantee identical behavior for every possible upstream build script.

References: [ccache manual](https://ccache.dev/manual/latest.html), [sccache Rust limitations](https://github.com/mozilla/sccache/blob/v0.18.0/docs/Rust.md), [GitHub cache isolation](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching).

### Recorded cache comparison: 2026-10-07

At commit `769c030`, all six OS/architecture combinations passed no-cache, cold-cache, and warm-cache builds plus talker/listener communication (18 checks). The three source manifests within each job were byte-identical. All used the auto concurrency profile. Cold-cache builds started empty; warm builds used new containers with the cache directories from the cold build, rather than reusing build outputs.

Compilation times exclude setup/checkout and transfer. Vendor downloads performed during compilation are included. Each value is one measurement; runner/network variability affects comparisons.

| Ubuntu / architecture | No cache | Cold cache | Warm cache | Warm time reduction | C/C++ hit rate | Rust hit rate |
| --- | --- | --- | --- | --- | --- | --- |
| 22.04 / amd64 | 13m 38s | 15m 10s | 4m 29s | 67.1% | 99.6% | N/A |
| 22.04 / arm64 | 9m 41s | 10m 51s | 2m 56s | 69.8% | 99.6% | N/A |
| 24.04 / amd64 | 17m 21s | 19m 12s | 5m 15s | 69.8% | 93.7% | N/A |
| 24.04 / arm64 | 13m 03s | 14m 17s | 3m 46s | 71.2% | 93.2% | N/A |
| 26.04 / amd64 | 38m 18s | 41m 23s | 14m 17s | 62.7% | 99.7% | 99.5% |
| 26.04 / arm64 | 25m 48s | 28m 13s | 10m 51s | 57.9% | 99.7% | 99.5% |

Hit rates use hits / (hits + misses) for cacheable calls. Unsupported calls, linking, and intentional CMake compiler probes are outside this denominator. Humble/Jazzy did not compile Rust in these selected dependency closures. Cold caches added approximately 8–12% compilation overhead in this measurement; warmed caches reduced compilation time by approximately 58–71%. These are not whole-workflow speedups because fresh setup remains mandatory.

A separate manual run then recreated setup and sources and restored compatible caches through GitHub. Successful final results:

| Ubuntu / architecture | Compilation after GitHub restore | Restore wall time | Save wall time | C/C++ hit rate | Rust hit rate |
| --- | --- | --- | --- | --- | --- |
| 22.04 / amd64 | 2m 54s | 2s | 9s | 99.6% | N/A |
| 22.04 / arm64 | 2m 59s | 1s | 2s | 99.6% | N/A |
| 24.04 / amd64 | 5m 22s | 1s | 2s | 93.8% | N/A |
| 24.04 / arm64 | 3m 41s | 1s | 2s | 94.2% | N/A |
| 26.04 / amd64 | 14m 03s | 12s | 9s | 99.7% | 99.5% |
| 26.04 / arm64 | 10m 16s | 7s | 8s | 99.7% | 99.5% |

The first Ubuntu 22.04 restore attempt had a changed source revision and a different resolved APT package set (presence of `libtinfo-dev`). Its compiler namespace differed, so it rebuilt instead of restoring incompatible results. A subsequent run matched a stored package/toolchain namespace and achieved the hit rates above. All package versions are intentionally included in the prefix: even benign dependency-resolution differences can cause a cold build. Compatible C++ entries still reuse across source revisions; Rust source namespaces remain separate.

The reported restore timer covers both compiler and Cargo restoration, including key lookup. The save timer covers both cache saves. Storage/retrieval failures are non-fatal and can produce a cold build. Cache limits and GitHub eviction can also lower hit rates. APT dependency resolution was not skipped in any restored run.

Evidence: comparison runs [22.04](https://github.com/MrBearing/get-ros2/actions/runs/37606934874), [24.04](https://github.com/MrBearing/get-ros2/actions/runs/37606938859), [26.04](https://github.com/MrBearing/get-ros2/actions/runs/37606943391); GitHub restore runs [22.04](https://github.com/MrBearing/get-ros2/actions/runs/37615018814), [24.04](https://github.com/MrBearing/get-ros2/actions/runs/37612646658), [26.04](https://github.com/MrBearing/get-ros2/actions/runs/37618985677). The first 22.04 invalidation run is [37612041654](https://github.com/MrBearing/get-ros2/actions/runs/37612041654). Updated compiler-content invalidation tests at `d9675d7` passed on all six native cache-tool jobs in the restore runs.

### CI container DNS

CI containers explicitly use Cloudflare (`1.1.1.1`) and Google (`8.8.8.8`) DNS.
On 2026-11-11, the hosted runner's Azure DNS (`168.63.129.16`) timed out;
queries to the public resolvers succeeded on amd64 and arm64. Both bridge and
host-network containers failed APT updates with the default DNS. Host networking
alone therefore did not fix the failure.

The override is scoped to CI containers; local source builds retain their normal
Docker DNS configuration. Ubuntu images, APT signature checks, and HTTPS certificate
verification are unchanged, and Debian, Fedora, openSUSE, Arch Linux, and Alpine Linux containers use the same
override with their package-manager checks intact. These jobs download public dependencies and
do not need Azure private DNS names.

Diagnostics (default DNS timeout): https://github.com/MrBearing/get-ros2/actions/runs/43044026474
Validation (public DNS, APT succeeds on both architectures):
https://github.com/MrBearing/get-ros2/actions/runs/43044651431
Docker DNS options: https://docs.docker.com/engine/network/#dns-services

## Upstream nightly gate

`check-source.yml` consults the official ROS 2 nightly build for each matrix
entry before spending time on the source build (issue #23). A lightweight
`upstream-gate` job runs `.github/scripts/upstream-nightly-gate.sh`, and the
expensive `build` job only starts for the architectures the gate leaves in its
matrix vectors. Installer checks and the lightweight regression suites stay
independent of the gate.

Authoritative upstream: `build.ros2.org` (Open Robotics Jenkins), job family
`<Letter>ci__nightly-release_ubuntu_<series>_amd64` (`H` humble/jammy,
`J` jazzy/noble, `L` lyrical/resolute, `R` rolling/resolute). Each job checks
out exactly `https://github.com/ros2/ros2/raw/<distro>/ros2.repos` and builds
it from source, verified through its public `repos_file_urls` build parameter,
so its scope matches the source set this repository's builds compile. The
`ci.ros2.org` devel/release jobs reject anonymous API access (403), which is
why `build.ros2.org` is the machine-readable source.

Policy (issue #23 design decisions):

- Only a confirmed recent `FAILURE` of the matching job blocks the build.
  `SUCCESS` continues; `UNSTABLE` (test flakiness after a successful compile)
  continues; `ABORTED` is not a confirmed failure and continues.
- The gate reads the latest *completed* build, never the last successful one.
  An in-progress build is not a completed result and continues.
- Freshness: a `FAILURE` older than `UPSTREAM_NIGHTLY_STALE_HOURS` (default
  336 = 14 days; the slowest official cadence is roughly one build every four
  to six days) only produces a note, because it may describe a since-fixed
  incident.
- Network errors, HTTP errors, unparseable responses, or missing tools always
  continue with a recorded reason; the gate never turns infrastructure
  problems into skips or failures.
- Mapping is per (distribution, Ubuntu version) and never borrows an
  unrelated platform: Debian, Fedora, openSUSE, Arch Linux, and Alpine have no
  official nightly job and continue with a note. Within Ubuntu both local
  architectures consult the one job for the pair: it compiles the identical
  `ros2.repos` source set, and a confirmed compile failure is
  architecture-independent for practical purposes; upstream publishes no arm64
  job of its own. Ubuntu revisions tested upstream can differ slightly from
  the sources fetched locally, which is the accepted mismatch of a best-effort
  gate.
- Skips are visible: the job writes a summary table (job, build link, result,
  completion time, decision) and a warning annotation per skipped architecture.
  When every architecture is blocked the `build` job is skipped, which the
  Actions UI shows distinctly from a pass; a blocked run never updates
  compiler caches because cache saves require `success()`.
- Manual override: set the repository Actions variable
  `SOURCE_BUILD_SKIP_UPSTREAM_GATE=1` (locally: export it) to consult nothing
  and build regardless. The override is recorded in the summary and logs.

Automated coverage: `tests/upstream-nightly-gate.sh` (52 cases, fixtures only,
never the live service) runs in the five `check-<os>.yml` shell suites next to
`tests/source-build-driver.sh`.
