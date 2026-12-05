usage() {
    cat <<'USAGE'
ROS 2 source-build environment setup — Ubuntu LTS, Debian, Fedora, openSUSE, Arch Linux, Alpine Linux, and FreeBSD (amd64 / arm64)
This is an UNOFFICIAL installer, not an official ROS 2 installer.
Provided AS IS, WITHOUT WARRANTY OF ANY KIND.

Usage:
  curl -fsSL https://get-ros2.com/setup-source.sh | sh
  curl -fsSL https://get-ros2.com/setup-source.sh | sh -s -- [options]

Options:
  --distro NAME       rolling / humble / jazzy / lyrical (default: rolling)
  --dry-run           Show planned commands without sudo, network access, or file changes
  -y, --yes           Accept the UNOFFICIAL / WITHOUT WARRANTY notice and skip confirmation
  -h, --help          Show this help

Environment variables:
  GET_ROS2_DISTRO     Alternative to --distro (default: rolling)
  CLI options override environment variables; unset or empty variables use defaults.
  ROS_DISTRO does not select the source distribution. Use --yes for consent.

Example on Ubuntu 24.04:
  curl -fsSL https://get-ros2.com/setup-source.sh | GET_ROS2_DISTRO=jazzy sh

Supported: Ubuntu 26.04 → Rolling (default) or Lyrical
           Ubuntu 22.04 → Humble / 24.04 → Jazzy (explicit --distro or GET_ROS2_DISTRO required)
           Debian 13 (trixie) → Rolling (default) or Lyrical
           Debian 12 (bookworm) → Jazzy (explicit --distro or GET_ROS2_DISTRO required)
           Fedora 44 → Rolling (default) or Lyrical
           Fedora 43 → Lyrical (explicit --distro or GET_ROS2_DISTRO required)
           openSUSE Tumbleweed (experimental) → Rolling (default) or Lyrical
           openSUSE Leap 16.1 (experimental) → Lyrical (explicit --distro or GET_ROS2_DISTRO required)
           Arch Linux (experimental) → Rolling (default) or Lyrical
           Alpine Linux 3.25 (experimental) → Rolling (default) or Lyrical
           FreeBSD 15.1 (experimental) → Rolling (default) or Lyrical
Debian, Fedora, openSUSE, Arch Linux, Alpine Linux, and FreeBSD targets are source-only: the
official ROS 2 repository publishes no Debian, Fedora, openSUSE, Arch Linux, Alpine Linux,
or FreeBSD binary packages.
Rolling's target platforms and dependencies may change over time.
USAGE
}

