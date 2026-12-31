#!/bin/sh
# MIT License
#
# Copyright (c) 2026 MrBearing
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.
#
# This is an unofficial installer, not an official ROS 2 installer.
# POSIX sh; keep execution inside this block so an incomplete download cannot
# start installing packages. Official procedure: https://docs.ros.org/
{
set -u

PROGRAM=get-ros2
DRY_RUN=0
ASSUME_YES=0
WITH_DEV_TOOLS=0
VARIANT=${GET_ROS2_VARIANT:-desktop}
DISTRO=${GET_ROS2_DISTRO:-}
USE_SUDO=0
WORK_DIR=
LOG_FILE=
REPO_CONFIG_VERSION=#@repository_version@
