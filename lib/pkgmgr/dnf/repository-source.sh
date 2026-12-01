# Fedora gets its repository from the ros2-release RPM published by the same
# ros-infrastructure/ros-apt-source releases as the Debian and Ubuntu packages.
# The shipped repo file uses $releasever, so one package covers every supported release.
setup_repository_fedora() {
    # The repo file must keep $releasever literal, so the pattern is quoted.
    # shellcheck disable=SC2016
    if [ "$DRY_RUN" -eq 0 ] && rpm -q ros2-release >/dev/null 2>&1 &&
        [ -r /etc/yum.repos.d/ros2.repo ] &&
        grep -q '^baseurl=http://packages.ros.org/ros2/fedora/\$releasever/\$basearch/$' /etc/yum.repos.d/ros2.repo &&
        grep -q '^enabled=1$' /etc/yum.repos.d/ros2.repo; then
        say 'Using the installed ros2-release package for this OS release.'
        return 0
    fi
    BOOTSTRAP_URL=https://github.com/ros-infrastructure/ros-apt-source/releases/download/$BOOTSTRAP_VERSION/ros2-release-$BOOTSTRAP_VERSION-1.fc.noarch.rpm
    BOOTSTRAP_FILE=${WORK_DIR:-/tmp/get-ros2-source.DRY-RUN}/ros2-release.rpm
    run 'Download the official repository configuration package' curl --fail --silent --show-error --location \
        --proto '=https' --proto-redir '=https' --tlsv1.2 --retry 3 \
        --connect-timeout 15 --max-time 180 --output "$BOOTSTRAP_FILE" "$BOOTSTRAP_URL"
    if [ "$DRY_RUN" -eq 0 ]; then
        printf '%s  %s\n' "$BOOTSTRAP_SHA256" "$BOOTSTRAP_FILE" > "$WORK_DIR/bootstrap.sha256" || die E_LOG 'Unable to create the checksum file.'
    fi
    run 'Verify the SHA-256 checksum' sha256sum --check "${WORK_DIR:-/tmp/get-ros2-source.DRY-RUN}/bootstrap.sha256"
    run_root 'Configure the ROS 2 DNF repository and signing keys' dnf -y install "$BOOTSTRAP_FILE"
}
