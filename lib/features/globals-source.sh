
PROGRAM=get-ros2-source
DRY_RUN=0
ASSUME_YES=0
TARGET_USER=
TARGET_HOME=
SWITCH_USER=0
DISTRO=${GET_ROS2_DISTRO:-rolling}
USE_SUDO=0
WORK_DIR=
LOG_FILE=
BOOTSTRAP_VERSION=1.3.0
OS_IS_UBUNTU=0
OS_IS_DEBIAN=0
OS_IS_FEDORA=0
OS_IS_OPENSUSE=0
OS_IS_ARCH=0
OS_IS_ALPINE=0
OS_IS_FREEBSD=0
# The rosdep key of the detected OS (<os name>:<os version>, as rosdep's --os
# override accepts) and the development tool keys setup installs, in their rosdep
# key form. Both feed the rosdep coverage report only.
ROSDEP_OS_KEY=
DEV_TOOL_KEYS=
# The BOOTSTRAP_SHA256_* pins live in lib/generated/bootstrap-table.sh, which
# build.sh generates from data/bootstrap.toml.

