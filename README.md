# get-ros2.com

A POSIX `sh` script that detects the operating system, version, and CPU architecture, then installs the corresponding ROS 2 LTS distribution from official APT or DNF packages.

Visit [get-ros2.com](https://get-ros2.com/) for installation commands, supported environments, and checksum verification instructions.

**This is an UNOFFICIAL installer, not an official ROS 2 installer.**

**Provided AS IS, WITHOUT WARRANTY OF ANY KIND.**

- [Usage](#usage)
- [Verify the download](#verify-the-download)
- [Supported environments](#supported-environments)
- [Options](#options)
- [After installation](#after-installation)
- [Build ROS 2 from source](#build-ros-2-from-source)
- [Errors and logs](#errors-and-logs)
- [Repository layout](#repository-layout)
- [License](#license)

| OS | Repository CI | Published installer |
| --- | --- | --- |
| 22.04 | [![CI Ubuntu 22.04](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-22-04.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-22-04.yml) | [![Published Ubuntu 22.04](https://github.com/MrBearing/get-ros2/actions/workflows/published-ubuntu-22-04.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-ubuntu-22-04.yml) |
| 24.04 | [![CI Ubuntu 24.04](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-24-04.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-24-04.yml) | [![Published Ubuntu 24.04](https://github.com/MrBearing/get-ros2/actions/workflows/published-ubuntu-24-04.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-ubuntu-24-04.yml) |
| 26.04 | [![CI Ubuntu 26.04](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-26-04.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-26-04.yml) | [![Published Ubuntu 26.04](https://github.com/MrBearing/get-ros2/actions/workflows/published-ubuntu-26-04.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-ubuntu-26-04.yml) |
| RHEL 8 | [![CI RHEL 8](https://github.com/MrBearing/get-ros2/actions/workflows/ci-rhel.yml/badge.svg?branch=main&event=push&job=RHEL%208)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-rhel.yml) | [![Published RHEL 8](https://github.com/MrBearing/get-ros2/actions/workflows/published-rhel.yml/badge.svg?branch=main&job=RHEL%208)](https://github.com/MrBearing/get-ros2/actions/workflows/published-rhel.yml) |
| RHEL 9 | [![CI RHEL 9](https://github.com/MrBearing/get-ros2/actions/workflows/ci-rhel.yml/badge.svg?branch=main&event=push&job=RHEL%209)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-rhel.yml) | [![Published RHEL 9](https://github.com/MrBearing/get-ros2/actions/workflows/published-rhel.yml/badge.svg?branch=main&job=RHEL%209)](https://github.com/MrBearing/get-ros2/actions/workflows/published-rhel.yml) |
| RHEL 10 | [![CI RHEL 10](https://github.com/MrBearing/get-ros2/actions/workflows/ci-rhel.yml/badge.svg?branch=main&event=push&job=RHEL%2010)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-rhel.yml) | [![Published RHEL 10](https://github.com/MrBearing/get-ros2/actions/workflows/published-rhel.yml/badge.svg?branch=main&job=RHEL%2010)](https://github.com/MrBearing/get-ros2/actions/workflows/published-rhel.yml) |
| Debian 12 (bookworm) | [![CI Debian 12](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-bookworm.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-bookworm.yml) | Source build only: see [source-build badges](#build-ros-2-from-source) |
| Debian 13 (trixie) | [![CI Debian 13](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-trixie.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-trixie.yml) | Source build only: see [source-build badges](#build-ros-2-from-source) |
| Fedora 43 | [![CI Fedora 43](https://github.com/MrBearing/get-ros2/actions/workflows/ci-fedora-43.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-fedora-43.yml) | Source build only: see [source-build badges](#build-ros-2-from-source) |
| Fedora 44 | [![CI Fedora 44](https://github.com/MrBearing/get-ros2/actions/workflows/ci-fedora-44.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-fedora-44.yml) | Source build only: see [source-build badges](#build-ros-2-from-source) |
| openSUSE Tumbleweed (experimental) | [![CI openSUSE Tumbleweed](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-tumbleweed.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-tumbleweed.yml) | Source build only: see [source-build badges](#build-ros-2-from-source) |
| openSUSE Leap 16.1 (experimental) | [![CI openSUSE Leap 16.1](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-leap-16-1.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-leap-16-1.yml) | Source build only: see [source-build badges](#build-ros-2-from-source) |
| Arch Linux (experimental) | [![CI Arch Linux](https://github.com/MrBearing/get-ros2/actions/workflows/ci-arch.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-arch.yml) | Source build only: see [source-build badges](#build-ros-2-from-source) |
| Alpine Linux 3.25 (experimental) | [![CI Alpine Linux](https://github.com/MrBearing/get-ros2/actions/workflows/ci-alpine.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-alpine.yml) | Source build only: see [source-build badges](#build-ros-2-from-source) |
| FreeBSD 15.1 (experimental) | [![CI FreeBSD](https://github.com/MrBearing/get-ros2/actions/workflows/ci-freebsd.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-freebsd.yml) | Source build only: see [source-build badges](#build-ros-2-from-source) |

## Usage

Install ROS 2 with:

```sh
curl -fsSL https://get-ros2.com/install.sh | sh
```

To verify the downloaded file before running it, follow [Verify the download](#verify-the-download).

`curl get-ros2.com/install.sh | sh` does not follow HTTP-to-HTTPS redirects. Use `https://` and `-fsSL`. The `-f` flag prevents HTTP error responses from being passed to the shell, and `-L` follows redirects.

To check the exit status of the download as well as the installer, save the script before running it. A standard POSIX shell pipeline does not propagate a failure from curl on the left side of the pipe.

```sh
curl -fsSL https://get-ros2.com/install.sh -o install.sh && sh install.sh
```

Before making changes, the installer states that it is UNOFFICIAL and provided WITHOUT WARRANTY, then asks whether to continue. Enter `y` or `yes` to proceed. An empty answer, a negative answer, or end of input cancels installation. Confirmation is read from the controlling terminal, so it also works with `curl | sh`. If no terminal is available, installation stops unless you explicitly pass `--yes`. A dry run displays the notice without asking for confirmation.

Before the confirmation prompt, the installer runs read-only preflight checks on the detected system: free disk space and free inodes on the filesystems holding `/var` and `/opt`, package locks held by APT, dpkg, or DNF, and an interrupted dpkg state. A failure stops the installer with `E_DISK`, `E_APT_LOCK`, or `E_DPKG_INTERRUPTED` before it asks for consent, so a full disk or a busy package manager never consumes your answer. Preflight also prints a note when ROS 2 for the detected distribution is already present under `/opt/ros`. Preflight makes no changes and runs during a dry run too.

To run a local copy:

```sh
sh install.sh --dry-run
sh install.sh
```

## Verify the download

Each deployed release provides `install.sh` and `install.sh.sha256` on [get-ros2.com](https://get-ros2.com/install.sh.sha256) and in the **Assets** section of its [GitHub Release](https://github.com/MrBearing/get-ros2/releases). The checksum contains the SHA-256 hash of that release's installer.

### Verify the currently deployed installer

Run this on a supported system. It downloads both files into a new temporary directory and runs the downloaded installer only if every download and the checksum check succeed:

<!-- BEGIN verify-pages -->
```sh
(
  download_dir=$(mktemp -d) &&
  cd "$download_dir" &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    https://get-ros2.com/install.sh -o install.sh &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    https://get-ros2.com/install.sh.sha256 -o install.sh.sha256 &&
  sha256sum --check --strict install.sh.sha256 &&
  sh ./install.sh
)
```
<!-- END verify-pages -->

### Verify a specific release

Choose a published release and replace `vX.Y.Z` with its tag. Using one release tag for both downloads keeps the pair tied to that version even when the website is updated or rolled back.

<!-- BEGIN verify-release -->
```sh
(
  release_tag='vX.Y.Z'
  release_url="https://github.com/MrBearing/get-ros2/releases/download/$release_tag"
  download_dir=$(mktemp -d) &&
  cd "$download_dir" &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    "$release_url/install.sh" -o install.sh &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    "$release_url/install.sh.sha256" -o install.sh.sha256 &&
  sha256sum --check --strict install.sh.sha256 &&
  sh ./install.sh
)
```
<!-- END verify-release -->

A successful check prints `install.sh: OK`. If the check fails, installation stops. Download a matching pair from the same release and verify again; do not bypass the failed check. Append installer options to the final `sh ./install.sh` command if needed.

A checksum verifies that the downloaded file matches the published checksum. It is **not a digital signature** and does not independently authenticate the publisher: someone able to replace both files could publish a matching checksum for an altered script.

## Supported environments

| OS | Package manager | Automatically selected ROS 2 distribution | CPU |
| --- | --- | --- | --- |
| Ubuntu 22.04 LTS (jammy) | APT | Humble | amd64 / arm64 |
| Ubuntu 24.04 LTS (noble) | APT | Jazzy | amd64 / arm64 |
| Ubuntu 26.04 LTS (resolute) | APT | Lyrical | amd64 / arm64 |
| RHEL 8, Rocky Linux 8, AlmaLinux 8 | DNF | Humble | x86_64 |
| RHEL 9, Rocky Linux 9, AlmaLinux 9, CentOS Stream 9 | DNF | Jazzy | x86_64 |
| RHEL 10, Rocky Linux 10, AlmaLinux 10, CentOS Stream 10 | DNF | Lyrical | x86_64 |

These mappings follow the [official ROS installation guidance](https://www.ros.org/blog/getting-started/) and [REP-2000](https://www.ros.org/reps/rep-2000.html) (checked on 2026-11-26). The default variant is `desktop`, which includes RViz and demos. Use `ros-base` for servers or containers that do not need GUI tools.

On RHEL-family systems the installer enables EPEL and the CodeReady Builder repository, installs the official `ros2-release` repository package, and checks that every ROS 2 dependency is available before installing. CentOS Stream 9 and 10 are supported through the same RHEL repositories; CentOS 7 is not supported. Binary installation is **x86_64 only**: the official ROS 2 RPM repository publishes the RHEL aarch64 trees but they carry no packages, so `install.sh` refuses an aarch64 RHEL host before it changes anything. The official ROS 2 RPM repository publishes Fedora packages for source builds only, and no binary metapackages, so `install.sh` refuses Fedora and [setup-source.sh](https://get-ros2.com/setup-source.sh) supports it instead. Debian is not supported for binary installation for the same reason, and is supported for [source builds](#build-ros-2-from-source) instead.

openSUSE Tumbleweed and openSUSE Leap 16.1 are **experimental source-build targets**: the official ROS 2 repository publishes no openSUSE packages at all, so `install.sh` refuses openSUSE and every ROS 2 package is built from source. The setup script installs the openSUSE development tools with `zypper` and the ROS 2 developer tools with `pip`, because the distribution publishes none of them.

Arch Linux is an **experimental source-build target** for the same reason: the official ROS 2 repository publishes no Arch Linux packages, so `install.sh` refuses Arch Linux and every ROS 2 package is built from source. The setup script installs the Arch Linux development tools with `pacman` and the ROS 2 developer tools with `pip`, because the distribution publishes none of them.

Alpine Linux 3.25 is an **experimental source-build target** for the same reason: the official ROS 2 repository publishes no Alpine Linux packages, so `install.sh` refuses Alpine Linux and every ROS 2 package is built from source. The setup script installs the Alpine Linux development tools with `apk` and the ROS 2 developer tools with `pip`, because the distribution publishes none of them, and it skips locale generation, because musl treats every locale as UTF-8 and ships no locale generator. Alpine Linux ships musl instead of glibc, and the musl toolchain builds the ROS 2 C++ dependencies. `rosdep` supports Alpine, but the [rosdistro](https://github.com/ros/rosdistro) rosdep database lists no Alpine entries for keys the ROS 2 packages require, such as `python3-osrf-pycommon`, `python3-pytest-timeout`, `python3-typing-extensions`, `pybind11-dev`, `clang`, `liblttng-ust-dev`, `acl`, `benchmark`, and `nlohmann-json-dev`, so `rosdep install` stops before compilation. The rosdep coverage report setup prints names that gap for your OS release. Setup, diagnostics, and the container image are covered by CI; the compiled source build is not, until that upstream coverage lands.

FreeBSD 15.1 is an **experimental source-build target** for the same reason: the official ROS 2 repository publishes no FreeBSD packages, so `install.sh` refuses FreeBSD and every ROS 2 package is built from source. The setup script installs the FreeBSD development tools with `pkg` and the ROS 2 developer tools with `pip`, which it bootstraps from the interpreter with `python3 -m ensurepip` because FreeBSD publishes no distribution-wide pip package, and it takes the type checker `mypy` from the ports collection because its Rust-backed `ast-serialize` dependency has no FreeBSD wheel; it skips locale generation, because the base system ships every UTF-8 locale and no locale generator. `rosdep` supports FreeBSD through `pkg`, but the [rosdistro](https://github.com/ros/rosdistro) rosdep database lists no FreeBSD entries for keys the ROS 2 packages require, such as `python3-osrf-pycommon`, `python3-types-pyyaml`, `clang`, `acl`, and `nlohmann-json-dev`, so `rosdep install` stops before compilation. GitHub hosts no FreeBSD runner and FreeBSD binaries cannot execute on the Linux kernel, so CI exercises the FreeBSD code path with the mock `pkg` database on Ubuntu; end-to-end runs use the official FreeBSD cloudinit images under QEMU.

On Windows, run the script inside a supported Ubuntu installation on WSL 2. For native Windows 11, ROS 2 is published as a [pixi](https://pixi.sh)-based [binary install](https://docs.ros.org/en/rolling/Installation/Windows-Install-Binary.html) or [source build](https://docs.ros.org/en/rolling/Installation/Alternatives/Windows-Development-Setup.html) using conda-forge packages instead of the ROS 2 apt/rpm repositories. [setup-windows.ps1](https://get-ros2.com/setup-windows.ps1) automates that official binary procedure: it resolves the ros2/ros2 release archive for your distribution, verifies its SHA-256 against the digest GitHub publishes for the asset, extracts it to a short path, and runs the official `pixi install` and preinstall steps. It is the same UNOFFICIAL / WITHOUT WARRANTY project. It does not install pixi unless you pass `-InstallPixi`, and then only after the confirmation prompt and a SHA-256 check against the digest GitHub publishes for the pixi release asset; it never installs Visual Studio Build Tools. The installer detects and stops on native Windows, macOS, unsupported Linux distributions, Ubuntu derivatives, and 32-bit environments, and points to supported environments or the [official installation instructions](https://docs.ros.org/en/rolling/Installation.html). It does not reuse Ubuntu repositories on unverified operating systems.

Other distributions that `rosdep` knows about, such as Gentoo, Slackware, and NixOS, are not supported: the official ROS 2 package repository publishes no archives for them, and none of them is a ROS 2 release platform in [REP-2000](https://www.ros.org/reps/rep-2000.html). Build ROS 2 from source on those systems, and report the gaps to the [rosdistro](https://github.com/ros/rosdistro) maintainers.

Requirements: root or sudo privileges, an internet connection, and a supported environment with working APT, DNF, Zypper, Pacman, or apk configuration. For Ubuntu on Raspberry Pi or Jetson, make sure the userland is a supported Ubuntu release with the arm64 architecture. RHEL-family containers usually run as root, so `sudo` is not required there.

## Options

```sh
# Show the detected environment and planned commands without making changes
curl -fsSL https://get-ros2.com/install.sh | sh -s -- --dry-run

# Install without GUI tools, with development tools
curl -fsSL https://get-ros2.com/install.sh | sh -s -- --variant ros-base --with-dev-tools

# Explicitly select Jazzy on Ubuntu 24.04
curl -fsSL https://get-ros2.com/install.sh | sh -s -- --distro jazzy
```

| Option | Description |
| --- | --- |
| `--distro humble\|jazzy\|lyrical` | Validate the OS/distribution combination; falls back to `GET_ROS2_DISTRO`, then the OS-matching LTS |
| `--variant desktop\|ros-base` | Select the metapackage; falls back to `GET_ROS2_VARIANT`, then desktop |
| `--with-dev-tools` | Also install `ros-dev-tools` |
| `--dry-run` | Show planned commands without confirmation, sudo, network access, or file changes |
| `-y`, `--yes` | Explicitly acknowledge the UNOFFICIAL / WITHOUT WARRANTY notice and skip the confirmation prompt |
| `-h`, `--help` | Show help |

### Environment variables

Both scripts accept `GET_ROS2_DISTRO` as an alternative to `--distro`. `install.sh` also accepts `GET_ROS2_VARIANT` as an alternative to `--variant`. The priority is **CLI options > environment variables > built-in defaults**. Unset or empty environment variables use the built-in defaults: binary installation selects the OS-matching LTS distribution and `desktop`; source setup selects Rolling.

Older published releases may ignore these variables. Check the downloaded script's `--help` output and use CLI options until a release with environment-variable support is deployed.

For example, on Ubuntu 24.04:

```sh
curl -fsSL https://get-ros2.com/install.sh | GET_ROS2_DISTRO=jazzy GET_ROS2_VARIANT=ros-base sh

# A CLI option overrides the corresponding environment variable
curl -fsSL https://get-ros2.com/install.sh | GET_ROS2_VARIANT=desktop sh -s -- --variant ros-base
```

Put assignments on the `sh` side of the pipe so the script receives them. The effective values must still match the supported OS/distribution combinations; invalid values stop execution before system changes. Existing `ROS_DISTRO` values are not used as installer configuration. `GET_ROS2_VARIANT` does not affect source setup. Environment-variable equivalents of boolean flags are not supported; use the CLI options for `--yes`, `--dry-run`, and `--with-dev-tools`.

For unattended use, explicitly acknowledge the UNOFFICIAL / WITHOUT WARRANTY notice:

```sh
curl -fsSL https://get-ros2.com/install.sh | sh -s -- --yes
```

## After installation

The installer cannot change the calling shell's environment. Run the setup command printed when installation finishes:

```sh
# Example for Ubuntu 24.04 / Jazzy
. /opt/ros/jazzy/setup.sh
ros2 --help
```

For bash, use `source /opt/ros/jazzy/setup.bash`. For zsh, use `source /opt/ros/jazzy/setup.zsh`. To load ROS automatically, add the appropriate command to your shell's configuration file.

## Build ROS 2 from source

Use [setup-source.sh](https://get-ros2.com/setup-source.sh) to prepare a source-build environment instead of installing binary ROS 2 packages. It installs development tools and prepares rosdep, then prints the remaining checkout, dependency-resolution, and build commands. It does not build ROS 2 automatically.

The source setup script defaults to **Rolling on Ubuntu 26.04, Debian 13 (trixie), Fedora 44, openSUSE Tumbleweed, Arch Linux, Alpine Linux 3.25, or FreeBSD 15.1**, on amd64/arm64 and x86_64/aarch64. Run it as your normal development user with a writable home directory and sudo access:

```sh
curl -fsSL https://get-ros2.com/setup-source.sh | sh
```

**This is an UNOFFICIAL setup script, provided WITHOUT WARRANTY OF ANY KIND.** It asks for confirmation before modifying the system. The supported options are `--distro rolling|humble|jazzy|lyrical`, `--dry-run`, `--yes` / `-y`, and `--help` / `-h`. Without a controlling terminal, explicit acknowledgement with `--yes` is required. A dry run makes no changes.

Stable distributions require an explicit `--distro` or `GET_ROS2_DISTRO` selection. These source-build combinations are supported on amd64 and arm64:

| OS | Source distribution | Selection |
| --- | --- | --- |
| Ubuntu 26.04 | Rolling | Default, or `--distro rolling` |
| Ubuntu 26.04 | Lyrical | `--distro lyrical` |
| Ubuntu 24.04 | Jazzy | `--distro jazzy` |
| Ubuntu 22.04 | Humble | `--distro humble` |
| Debian 13 (trixie) | Rolling | Default, or `--distro rolling` |
| Debian 13 (trixie) | Lyrical | `--distro lyrical` |
| Debian 12 (bookworm) | Jazzy | `--distro jazzy` |
| Fedora 44 | Rolling | Default, or `--distro rolling` |
| Fedora 44 | Lyrical | `--distro lyrical` |
| Fedora 43 | Lyrical | `--distro lyrical` |
| openSUSE Tumbleweed (experimental) | Rolling | Default, or `--distro rolling` |
| openSUSE Tumbleweed (experimental) | Lyrical | `--distro lyrical` |
| openSUSE Leap 16.1 (experimental) | Lyrical | `--distro lyrical` |
| Arch Linux (experimental) | Rolling | Default, or `--distro rolling` |
| Arch Linux (experimental) | Lyrical | `--distro lyrical` |
| Alpine Linux 3.25 (experimental) | Rolling | Default, or `--distro rolling` |
| Alpine Linux 3.25 (experimental) | Lyrical | `--distro lyrical` |
| FreeBSD 15.1 (experimental) | Rolling | Default, or `--distro rolling` |
| FreeBSD 15.1 (experimental) | Lyrical | `--distro lyrical` |

For example, on Ubuntu 24.04:

```sh
curl -fsSL https://get-ros2.com/setup-source.sh | sh -s -- --distro jazzy

# Equivalent environment-variable selection
curl -fsSL https://get-ros2.com/setup-source.sh | GET_ROS2_DISTRO=jazzy sh
```

Without an explicit selection, Ubuntu 22.04, Ubuntu 24.04, Debian 12, Fedora 43, and openSUSE Leap 16.1 stop before making changes and show the required option. Rolling follows ongoing development, so its target platforms and dependencies may change. This project initially supports Rolling only on Ubuntu 26.04, Debian 13, Fedora 44, openSUSE Tumbleweed, Arch Linux, Alpine Linux 3.25, and FreeBSD 15.1. Existing `ROS_DISTRO` environment values do not select the source distribution. Binary installation through `install.sh` continues to select the matching stable LTS distribution automatically.

Setup installs development tools through APT (DNF on Fedora, Zypper plus `pip` on openSUSE, Pacman plus `pip` on Arch Linux, apk plus `pip` on Alpine Linux, pkg plus `pip` on FreeBSD), configures the ROS repository, ensures a UTF-8 locale, and initializes/updates rosdep. Alpine Linux and FreeBSD need no locale generation, because musl treats every locale as UTF-8 and neither ships a locale generator. After updating rosdep, setup prints how many of the development tool keys it installed rosdep can resolve **for your OS release**, and names the keys it cannot. rosdistro coverage is uneven, so this report shows in advance which keys a workspace `rosdep install` will stop on; it installs nothing, and setup continues unchanged when rosdep has no entry or the report fails. Source checkout, workspace dependencies, and compilation remain separate steps. Debian and Fedora are source-only targets: the official ROS 2 repository packages publish development tools for their supported releases, and no `ros-<distro>-*` binary packages, so `install.sh` refuses them. openSUSE, Arch Linux, Alpine Linux, and FreeBSD are experimental source-only targets with no packages in the official ROS 2 repository at all, so setup installs the ROS 2 developer tools from PyPI and adds no ROS repository. `install.sh --with-dev-tools` installs binary ROS 2 with development tools on Ubuntu; use `setup-source.sh` when building ROS 2 itself.

The workflows below build the C++ and Python demos and their required dependencies from source on amd64/arm64 and x86_64/aarch64, then verify talker/listener communication. Repository CI badges show the overall OS workflow result, including source builds and installer checks. Published source-build badges show results for the script downloaded from get-ros2.com. Click a badge to view runs and build logs.

See [source-build CI controls and measurements](.github/SOURCE_BUILD_CI.md) for concurrency settings, compiler caches, and benchmark results.

| OS / ROS 2 | Repository CI (includes source builds) | Published source builds |
| --- | --- | --- |
| 22.04 / Humble | [![Repository CI including source builds on Ubuntu 22.04](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-22-04.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-22-04.yml?query=branch%3Amain) | [![Published source builds on Ubuntu 22.04](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-ubuntu-22-04.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-ubuntu-22-04.yml?query=branch%3Amain) |
| 24.04 / Jazzy | [![Repository CI including source builds on Ubuntu 24.04](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-24-04.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-24-04.yml?query=branch%3Amain) | [![Published source builds on Ubuntu 24.04](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-ubuntu-24-04.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-ubuntu-24-04.yml?query=branch%3Amain) |
| 26.04 / Lyrical | [![Repository CI including source builds on Ubuntu 26.04](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-26-04.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-26-04.yml?query=branch%3Amain) | [![Published source builds on Ubuntu 26.04](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-ubuntu-26-04.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-ubuntu-26-04.yml?query=branch%3Amain) |
| 26.04 / Rolling | [![Repository CI including Rolling source builds on Ubuntu 26.04](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-26-04.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-ubuntu-26-04.yml?query=branch%3Amain) | [![Published Rolling source builds](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-rolling.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-rolling.yml?query=branch%3Amain) |
| Debian 12 / Jazzy | [![Repository CI including source builds on Debian 12](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-bookworm.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-bookworm.yml?query=branch%3Amain) | [![Published source builds on Debian 12](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-debian-bookworm.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-debian-bookworm.yml?query=branch%3Amain) |
| Debian 13 / Lyrical | [![Repository CI including source builds on Debian 13](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-trixie.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-trixie.yml?query=branch%3Amain) | [![Published source builds on Debian 13](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-debian-trixie.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-debian-trixie.yml?query=branch%3Amain) |
| Debian 13 / Rolling | [![Repository CI including Rolling source builds on Debian 13](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-trixie.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-debian-trixie.yml?query=branch%3Amain) | [![Published Rolling source builds on Debian 13](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-debian-rolling.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-debian-rolling.yml?query=branch%3Amain) |
| Fedora 44 / Rolling | [![Repository CI including Rolling source builds on Fedora 44](https://github.com/MrBearing/get-ros2/actions/workflows/ci-fedora-44.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-fedora-44.yml?query=branch%3Amain) | [![Published Rolling source builds on Fedora 44](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-fedora-44.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-fedora-44.yml?query=branch%3Amain) |
| Fedora 43 / Lyrical | [![Repository CI including source builds on Fedora 43](https://github.com/MrBearing/get-ros2/actions/workflows/ci-fedora-43.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-fedora-43.yml?query=branch%3Amain) | [![Published source builds on Fedora 43](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-fedora-43.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-fedora-43.yml?query=branch%3Amain) |
| openSUSE Tumbleweed (experimental) / Lyrical | [![Repository CI including source builds on openSUSE Tumbleweed](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-tumbleweed.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-tumbleweed.yml?query=branch%3Amain) | [![Published source builds on openSUSE Tumbleweed](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-opensuse-tumbleweed.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-opensuse-tumbleweed.yml?query=branch%3Amain) |
| openSUSE Tumbleweed (experimental) / Rolling | [![Repository CI including Rolling source builds on openSUSE Tumbleweed](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-tumbleweed.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-tumbleweed.yml?query=branch%3Amain) | [![Published Rolling source builds on openSUSE Tumbleweed](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-opensuse-rolling.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-opensuse-rolling.yml?query=branch%3Amain) |
| openSUSE Leap 16.1 (experimental) / Lyrical | [![Repository CI including source builds on openSUSE Leap 16.1](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-leap-16-1.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-opensuse-leap-16-1.yml?query=branch%3Amain) | [![Published source builds on openSUSE Leap 16.1](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-opensuse-leap-16-1.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-opensuse-leap-16-1.yml?query=branch%3Amain) |
| Arch Linux (experimental) / Lyrical | [![Repository CI including source builds on Arch Linux](https://github.com/MrBearing/get-ros2/actions/workflows/ci-arch.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-arch.yml?query=branch%3Amain) | [![Published source builds on Arch Linux](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-arch.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-arch.yml?query=branch%3Amain) |
| Arch Linux (experimental) / Rolling | [![Repository CI including Rolling source builds on Arch Linux](https://github.com/MrBearing/get-ros2/actions/workflows/ci-arch.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-arch.yml?query=branch%3Amain) | [![Published Rolling source builds on Arch Linux](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-arch-rolling.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-arch-rolling.yml?query=branch%3Amain) |
| Alpine Linux 3.25 (experimental) / Lyrical | [![Repository CI on Alpine Linux](https://github.com/MrBearing/get-ros2/actions/workflows/ci-alpine.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-alpine.yml?query=branch%3Amain) | [![Published setup checks on Alpine Linux](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-alpine.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-alpine.yml?query=branch%3Amain) |
| Alpine Linux 3.25 (experimental) / Rolling | [![Repository CI on Alpine Linux](https://github.com/MrBearing/get-ros2/actions/workflows/ci-alpine.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-alpine.yml?query=branch%3Amain) | [![Published Rolling setup checks on Alpine Linux](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-alpine-rolling.yml/badge.svg?branch=main)](https://github.com/MrBearing/get-ros2/actions/workflows/published-source-alpine-rolling.yml?query=branch%3Amain) |
| FreeBSD 15.1 (experimental) / Lyrical | [![Repository CI on FreeBSD](https://github.com/MrBearing/get-ros2/actions/workflows/ci-freebsd.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-freebsd.yml?query=branch%3Amain) | Manual QEMU verification: no FreeBSD runner exists |
| FreeBSD 15.1 (experimental) / Rolling | [![Repository CI on FreeBSD](https://github.com/MrBearing/get-ros2/actions/workflows/ci-freebsd.yml/badge.svg?branch=main&event=push)](https://github.com/MrBearing/get-ros2/actions/workflows/ci-freebsd.yml?query=branch%3Amain) | Manual QEMU verification: no FreeBSD runner exists |

### Verify the source setup script

#### Website version

Both the script and its SHA-256 checksum are published together. This command executes the setup script only when every download and the checksum verification succeed:

<!-- BEGIN verify-source-pages -->
```sh
(
  download_dir=$(mktemp -d) &&
  cd "$download_dir" &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    https://get-ros2.com/setup-source.sh -o setup-source.sh &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    https://get-ros2.com/setup-source.sh.sha256 -o setup-source.sh.sha256 &&
  sha256sum --check --strict setup-source.sh.sha256 &&
  sh ./setup-source.sh
)
```
<!-- END verify-source-pages -->

#### Specific release

Replace `vX.Y.Z` with a release tag whose Assets include the source setup script. Older releases may provide only the binary installer.

<!-- BEGIN verify-source-release -->
```sh
(
  release_tag='vX.Y.Z'
  release_url="https://github.com/MrBearing/get-ros2/releases/download/$release_tag"
  download_dir=$(mktemp -d) &&
  cd "$download_dir" &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    "$release_url/setup-source.sh" -o setup-source.sh &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    "$release_url/setup-source.sh.sha256" -o setup-source.sh.sha256 &&
  sha256sum --check --strict setup-source.sh.sha256 &&
  sh ./setup-source.sh
)
```
<!-- END verify-source-release -->

Success prints `setup-source.sh: OK`. A failed check stops setup; obtain a matching pair from the same release before retrying. The website can serve an older release than GitHub's latest release. A checksum is not a digital signature and cannot independently authenticate the publisher if both files are replaced.

The verified commands above use the script's default distribution. For stable source setup, pass the matching option when executing the verified file, for example `sh ./setup-source.sh --distro jazzy` on Ubuntu 24.04. Older published releases may still select a stable distribution automatically or reject Rolling; check the downloaded script's `--help` output.

### Verify the Windows installer

[setup-windows.ps1](https://get-ros2.com/setup-windows.ps1) automates the official pixi-based Windows binary install described in [Supported environments](#supported-environments). Run it from a shell with `curl`, `sha256sum`, and `powershell.exe` (for example, Git Bash on Windows). The command below plans the install with `-DryRun` so nothing is downloaded or written until you rerun without it.

#### Website version

<!-- BEGIN verify-windows-pages -->
```sh
(
  download_dir=$(mktemp -d) &&
  cd "$download_dir" &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    https://get-ros2.com/setup-windows.ps1 -o setup-windows.ps1 &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    https://get-ros2.com/setup-windows.ps1.sha256 -o setup-windows.ps1.sha256 &&
  sha256sum --check --strict setup-windows.ps1.sha256 &&
  powershell.exe -ExecutionPolicy Bypass -File ./setup-windows.ps1 -DryRun
)
```
<!-- END verify-windows-pages -->

#### Specific release

Replace `vX.Y.Z` with a release tag whose Assets include the Windows installer. Older releases may provide only the POSIX scripts.

<!-- BEGIN verify-windows-release -->
```sh
(
  release_tag='vX.Y.Z'
  release_url="https://github.com/MrBearing/get-ros2/releases/download/$release_tag"
  download_dir=$(mktemp -d) &&
  cd "$download_dir" &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    "$release_url/setup-windows.ps1" -o setup-windows.ps1 &&
  curl -fsSL --proto '=https' --proto-redir '=https' \
    "$release_url/setup-windows.ps1.sha256" -o setup-windows.ps1.sha256 &&
  sha256sum --check --strict setup-windows.ps1.sha256 &&
  powershell.exe -ExecutionPolicy Bypass -File ./setup-windows.ps1 -DryRun
)
```
<!-- END verify-windows-release -->

Success prints `setup-windows.ps1: OK` from the checksum check. `setup-windows.ps1` also verifies the SHA-256 of the official ROS 2 archive it downloads against the digest GitHub publishes for that release asset, so both this download check and the archive check must pass before anything is installed.

### Build after setup

Follow the distribution-specific commands printed by the script in a **fresh shell without an existing ROS installation sourced**, including automatic sourcing in `.bashrc`. Use a new workspace as your normal user. Setup does not change your login locale, so activate the generated UTF-8 locale in every build shell:

```sh
export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8
```

The printed steps obtain the official source manifest, import repositories, resolve dependencies with rosdep, and build with colcon. Keep your OS packages up to date and allow sufficient disk space and memory. For limited-memory machines, use `MAKEFLAGS=-j2 CMAKE_BUILD_PARALLEL_LEVEL=2 colcon build --symlink-install --executor sequential --cmake-args -DCMAKE_BUILD_TYPE=Release` for the build step.

See the official source-build instructions for [Rolling](https://github.com/ros2/ros2_documentation/blob/rolling/source/Get-Started/Installation/Alternatives/Ubuntu-Development-Setup.rst), [Humble](https://github.com/ros2/ros2_documentation/blob/humble/source/Installation/Alternatives/Ubuntu-Development-Setup.rst), [Jazzy](https://github.com/ros2/ros2_documentation/blob/jazzy/source/Installation/Alternatives/Ubuntu-Development-Setup.rst), and [Lyrical](https://github.com/ros2/ros2_documentation/blob/lyrical/source/Get-Started/Installation/Alternatives/Ubuntu-Development-Setup.rst). After building, source your workspace's `install/local_setup.sh` in each terminal and run the printed talker/listener commands to check communication.

Upstream manifests track changing branches. Save exact revisions with `vcs export --exact src > ros2-exact.repos`; pinning the setup script alone does not pin ROS sources or APT packages.

Rolling dependencies may be temporarily unavailable while upstream packages change. A successful environment setup does not guarantee that every package in the full workspace can currently build. Review rosdep and colcon errors before retrying; the communication CI checks cover the demos and their dependency closure.

### Repeat runs and source setup errors

Existing development packages, matching enabled ROS repository configuration, and rosdep sources are reused. Repository configuration for an older OS release, or a missing/disabled source file, is refreshed. Setup does not edit shell startup files or workspace contents. It does not repair a failed checkout or build.

The rosdep cache is updated as the development user, including when setup is invoked through sudo. Direct root execution prepares root's cache; other developers must run `rosdep update --rosdistro DISTRO` themselves. For cache permission errors, check ownership of `~/.ros/rosdep` and run rosdep as your normal user.

The [error categories and exit codes](#errors-and-logs) also apply to source setup. Additional errors are `E_USER` (exit 4) for invalid user/home configuration, `E_ROSDEP` (exit 1) for rosdep failures, and `E_TOOLS` (exit 1) for tool verification failures. Known network, APT, permissions, and disk errors take precedence. Setup retains a private log at `/tmp/get-ros2-source.XXXXXXXX/install.log`; already installed files remain installed after failure. Subsequent build failures have their own colcon logs in the workspace.


## Errors and logs

External commands run with `LC_ALL=C`. The installer examines the failed step's exit status and output, then displays guidance in English. Original command output is streamed to the terminal and saved in `/tmp/get-ros2.XXXXXXXX/install.log`. The log is readable and writable only by the invoking user and is retained after failures. Classification uses known output patterns; unrecognized failures are reported as `E_COMMAND` with a pointer to the original log.

| Error | Common cause or suggested action |
| --- | --- |
| `E_ARGUMENT` | Unknown arguments or missing values |
| `E_CONFIRMATION` / `E_CANCELLED` | No interactive terminal, failed confirmation prompt, or declined confirmation; no changes are made |
| `E_OS` / `E_ARCH` / `E_DISTRO` | Unsupported environment or incompatible OS/ROS combination |
| `E_PACKAGE_MANAGER` / `E_DETECTION` | Missing APT/dpkg or DNF/rpm, or failed environment detection |
| `E_PRIVILEGE` | Missing sudo, authentication failure, or insufficient privileges |
| `E_DNS` / `E_NETWORK` | DNS failure, interrupted connection, or timeout |
| `E_TLS` | Certificate, system clock, or proxy CA issue |
| `E_SIGNATURE` | Missing or expired repository signing keys |
| `E_REPOSITORY_CONFLICT` | Duplicate legacy ROS repositories or conflicting Signed-By settings |
| `E_APT_LOCK` | Another APT, dpkg, or DNF process is running; wait for it to finish. Preflight detects a held lock before confirmation |
| `E_DPKG_INTERRUPTED` | Resolve an interrupted operation with `sudo dpkg --configure -a`. Preflight detects it before confirmation |
| `E_DEPENDENCY` / `E_REMOVAL_REQUIRED` | Dependency conflicts, held packages, missing updates, or required removals |
| `E_REPOSITORY` | Missing packages, HTTP errors, missing Release files, or no DNF match |
| `E_DISK` / `E_READ_ONLY` | Insufficient disk space or inodes, or a read-only filesystem. Preflight checks space and inodes before confirmation |
| `E_CHECKSUM` | SHA-256 mismatch for the repository configuration package |
| `E_LOG` / `E_COMMAND` / `E_INTERRUPTED` | Log failure, unclassified command failure, or interruption |

Exit codes: `0` for success, `1` for an operation failure, `2` for invalid arguments, `3` for an unsupported environment, `4` for a failed privilege precheck, `5` for missing or declined confirmation, and `129/130/143` for HUP/INT/TERM interruptions. APT updates stop even if only some repositories fail. A command failure is preserved even when `tee` succeeds in the output pipeline.

On RHEL-family systems, `E_DEPENDENCY` also reports the exact packages that no enabled repository provides, so a missing EPEL or CodeReady Builder repository is visible before any ROS 2 package is installed.

## Repository layout

`install.sh` and `setup-source.sh` are generated artifacts, so the published scripts stay
self-contained and no remote shell library is sourced at runtime; `tests/build-scripts.sh`
enforces this by rejecting any runtime read of `lib/`, `data/`, `tools/`, or a foreign
downloaded script. They are **not committed**:
`sh build.sh` regenerates them, and CI generates them on the runner host before the target OS
containers verify them. Their sources live in `lib/`,
grouped by role: `core/` holds the shared shell toolkit (`header.sh`, `say-die.sh`,
`privileges.sh`, `run.sh`, …) that both scripts reuse verbatim, `bootstrap/` holds
everything needed to reach a working ROS 2 repository (`detect-rhel.sh`, `usage-install.sh`,
`prepare-source-environment.sh`, …), `features/` holds what installs and verifies ROS 2
(`install-ros.sh`, `verify-ros.sh`, `next-steps.sh`, …), and `pkgmgr/` holds the
package-manager-specific fragments in one directory per manager — `pkgmgr/apt/`,
`pkgmgr/dnf/`, `pkgmgr/zypper/`, `pkgmgr/pacman/`, `pkgmgr/apk/` — each with the install
wrapper (`apt.sh`, `dnf.sh`, …) and the repository bootstrap that manager needs
(`repository-install.sh`, `repository-source.sh`, plus the RHEL `enable-repositories.sh` and
`refresh-indexes.sh`). Adding an OS means adding a `pkgmgr/` directory and a detect fragment
instead of editing the shared toolkit. `build.sh` lists the fragments in the order each script
runs them, so the grouping documents the code without changing behaviour.

The OS support tables are data, not code. Humans edit them in `data/*.toml`
(`platforms.toml`, `distros.toml`, `bootstrap.toml`, `profiles.toml`), and
`tools/generate_tables.py` turns them into the shell tables under `lib/generated/` that the
detect and parse-args fragments read. `lib/generated/` is generated output too, so it stays
out of the repository. Generation is offline work: the published scripts already
contain the result, so the target OS containers never need a TOML parser. Regenerating needs
python3 3.11+ (`tomllib`), which is a development and CI dependency only.

```sh
sh build.sh                              # regenerate the tables from data/, then install.sh and setup-source.sh
sh build.sh --check                      # fail if a generated script drifted from its fragments (generate first)
python3 tools/generate_tables.py --check # fail if a generated table is stale for data/
bash tests/build-scripts.sh
bash tests/data-consistency.sh           # needs python3 3.11+ (skips without it)
bash tests/workflows.sh                  # needs python3 + PyYAML (skips without them)
bash tests/rosdistro-targets.sh          # needs curl + network (skips without them)
bash tests/bootstrap-checksums.sh        # needs curl + network (skips without them)
bash tests/repo-liveness.sh              # needs curl + network (skips without them)
bash tests/alpine-rosdep-keys.sh         # needs curl + network (skips without them)
```

Edit fragments under `lib/` or tables under `data/`, then run `sh build.sh`; the generated
files are outputs and are never committed. CI runs `sh build.sh` on the runner host, then
`sh build.sh --check` on every supported OS, so a script that no longer matches `lib/`
or a table that no longer matches `data/` fails the checks. `tests/data-consistency.sh`
runs on the runner host too, and compares `data/` against the support tables in `README.md`
and `index.html`, the `usage()` text of both scripts, and the inputs the CI workflows accept,
so a new release cannot leave a document or a workflow behind. It skips itself where python3
3.11+ is unavailable, which is every target OS container.

The workflow definitions themselves are checked by `tests/workflows.sh`: every file under
`.github/workflows/` must parse, pin `permissions` to `contents: read`, cap every concrete
job with `timeout-minutes`, resolve its
`needs:` and reusable `uses: ./` targets, be reachable (a workflow callable only through
`uses: ./` must actually be called), reference only scripts that exist, never leave
a checkout token behind, pin actions to major tags, and keep scheduled triggers both
valid and manually dispatchable without sharing a cron. It skips itself where PyYAML is
unavailable. `actionlint`, installed by `.github/scripts/install-actionlint.sh` with the
SHA-256 digest GitHub publishes for the pinned release, then lints the workflows' GitHub
semantics: expressions, contexts, and the script syntax inside `run:` blocks.

Which OS releases each ROS 2 distribution targets is decided upstream, in rosdistro's
`release_platforms`. `tests/rosdistro-targets.sh` fetches that block and fails when
`data/platforms.toml` no longer agrees, so a target rotation surfaces as a red check naming
the release instead of a silent gap. It runs weekly on the runner host.
`tests/bootstrap-checksums.sh` similarly compares the SHA-256 hashes pinned in
`data/bootstrap.toml` against the digests GitHub publishes for the upstream
`ros-apt-source` release assets, so a re-tagged package or a transcription slip fails a
weekly check instead of breaking installs with a signature error.
`tests/repo-liveness.sh` reads the packages.ros.org indexes behind every shipped row: each
`bootstrap_key` repository must answer, every binary row must still carry its advertised
`ros-<distro>-*` packages, and the `rolling = false` exception for RHEL 10 is re-verified
against reality, failing with the exact flip instruction once upstream seeds
`ros-rolling-*` there.
`tests/alpine-rosdep-keys.sh` tracks why the Alpine source-build job is parked: it reads the
rosdep databases and reports which demo dependency closure keys still lack an `alpine:`
entry, failing with the instruction to restore the job once the last entry lands upstream.

`setup-windows.ps1` is different from the generated POSIX scripts: it is committed source,
published unchanged, and it automates the official pixi-based Windows binary install rather
than replacing it. It resolves the ros2/ros2 release archive through the GitHub API and
verifies the archive against the digest GitHub publishes for that asset. It runs on
Windows PowerShell 5.1 (the `powershell.exe` above) and PowerShell 7 alike, and
`tests/windows-pixi.sh` pins that: it parses the script with pwsh, exercises asset resolution
and the download/verify/extract pipeline against fabricated archives (mock mode), and greps
for constructs newer than 5.1; it skips without pwsh or api.github.com. A second layer,
`tests/windows-native.ps1`, runs on real Windows runners: `windows-2025` (build 26100, the
Windows 11 codebase) must pass the real OS gate and resolve the real release asset, while
`windows-2022` (build 20348) must be refused by name — the host-gate cases mock mode cannot
cover. A weekly manual-dispatchable workflow (`check-windows-e2e.yml`) then runs the whole
official procedure for real on `windows-2025`, down to `pixi install` and
`ros2 pkg list`.

The RHEL family checks are matrix-driven: `.github/scripts/rhel-matrix.sh` reads
`data/platforms.toml` and prints the JSON matrix that `ci-rhel.yml` and `published-rhel.yml`
consume, so a new RHEL release needs no new workflow file. Every other OS keeps one workflow
per release.

## License

This project is licensed under the [MIT License](LICENSE).
Copyright (c) 2026 MrBearing.

ROS 2 and the third-party packages installed by this script retain their respective licenses.
