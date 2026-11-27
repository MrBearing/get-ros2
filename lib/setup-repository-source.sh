setup_repository() {
    if [ "$DRY_RUN" -eq 0 ] &&
        [ "$(dpkg-query -W -f='${db:Status-Status}' ros2-apt-source 2>/dev/null)" = installed ]; then
        REPOSITORY_VERSION=$(dpkg-query -W -f='${Version}' ros2-apt-source 2>/dev/null)
        case "$REPOSITORY_VERSION" in
            *"~$CODENAME")
                if [ -r /etc/apt/sources.list.d/ros2.sources ] &&
                    grep -Eq "^Suites:[[:space:]]+${CODENAME}[[:space:]]*$" /etc/apt/sources.list.d/ros2.sources &&
                    ! grep -Eiq '^Enabled:[[:space:]]+no[[:space:]]*$' /etc/apt/sources.list.d/ros2.sources; then
                    say 'Using the installed ros2-apt-source package for this Ubuntu release.'
                    return 0
                fi ;;
        esac
        say 'Refreshing the ROS 2 repository configuration for this Ubuntu release.'
    fi
    BOOTSTRAP_URL=https://github.com/ros-infrastructure/ros-apt-source/releases/download/$BOOTSTRAP_VERSION/ros2-apt-source_$BOOTSTRAP_VERSION.${CODENAME}_all.deb
    BOOTSTRAP_FILE=${WORK_DIR:-/tmp/get-ros2-source.DRY-RUN}/ros2-apt-source.deb
    run 'Download the official repository configuration package' curl --fail --silent --show-error --location \
        --proto '=https' --proto-redir '=https' --tlsv1.2 --retry 3 \
        --connect-timeout 15 --max-time 180 --output "$BOOTSTRAP_FILE" "$BOOTSTRAP_URL"
    if [ "$DRY_RUN" -eq 0 ]; then
        printf '%s  %s\n' "$BOOTSTRAP_SHA256" "$BOOTSTRAP_FILE" > "$WORK_DIR/bootstrap.sha256" || die E_LOG 'Unable to create the checksum file.'
    fi
    run 'Verify the SHA-256 checksum' sha256sum --check "${WORK_DIR:-/tmp/get-ros2-source.DRY-RUN}/bootstrap.sha256"
    run_root 'Configure the ROS 2 APT repository and signing keys' dpkg --install "$BOOTSTRAP_FILE"
}

# A standalone download must include these helpers; no remote shell library is sourced.
