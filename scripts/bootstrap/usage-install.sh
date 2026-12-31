usage() {
    cat <<'USAGE'
ROS 2 installer — Ubuntu LTS (amd64 / arm64)
This is an UNOFFICIAL installer, not an official ROS 2 installer.
Provided AS IS, WITHOUT WARRANTY OF ANY KIND.

Usage:
  curl -fsSL https://get-ros2.com/install.sh | sh
  curl -fsSL https://get-ros2.com/install.sh | sh -s -- [options]

Options:
  --distro NAME       humble / jazzy / lyrical (default: the LTS matching your OS)
  --variant NAME      desktop / ros-base (default: desktop)
  --with-dev-tools    Also install ros-dev-tools
  --dry-run           Show planned commands without sudo, network access, or file changes
  -y, --yes           Accept the UNOFFICIAL / WITHOUT WARRANTY notice and skip confirmation
  -h, --help          Show this help

Environment variables:
  GET_ROS2_DISTRO     Alternative to --distro
  GET_ROS2_VARIANT    Alternative to --variant (install.sh only)
  CLI options override environment variables; unset or empty variables use defaults.
  ROS_DISTRO does not select the installation distribution. Use --yes for consent.

Example on Ubuntu 24.04:
  curl -fsSL https://get-ros2.com/install.sh | GET_ROS2_DISTRO=jazzy GET_ROS2_VARIANT=ros-base sh

Supported: Ubuntu 22.04 → Humble / 24.04 → Jazzy / 26.04 → Lyrical
USAGE
}
