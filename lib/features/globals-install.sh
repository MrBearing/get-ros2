
PROGRAM=get-ros2
DRY_RUN=0
ASSUME_YES=0
WITH_DEV_TOOLS=0
VARIANT=${GET_ROS2_VARIANT:-desktop}
DISTRO=${GET_ROS2_DISTRO:-}
USE_SUDO=0
WORK_DIR=
LOG_FILE=
BOOTSTRAP_VERSION=1.3.0
# The BOOTSTRAP_SHA256_* pins live in lib/generated/bootstrap-table.sh, which
# build.sh generates from data/bootstrap.toml.

