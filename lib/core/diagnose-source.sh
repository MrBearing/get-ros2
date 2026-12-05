diagnose_failure() {
    FAILURE_CODE=E_COMMAND
    FAILURE_HINT='Review the original error at the end of the log. Packages installed so far remain installed.'
    if matches 'No space left on device|not enough free space|write error.*(space|disk)'; then
        FAILURE_CODE=E_DISK
        FAILURE_HINT='There is insufficient disk space or too few free inodes. Check df -h and df -i, free up space, and try again.'
    elif matches 'Read-only file system'; then
        FAILURE_CODE=E_READ_ONLY
        FAILURE_HINT='The filesystem is read-only. Check its mount state and investigate possible disk errors.'
    elif matches 'Could not resolve|Temporary failure resolving|Name or service not known|Could not resolve proxy|DNS: name does not exist'; then
        FAILURE_CODE=E_DNS
        FAILURE_HINT='Unable to resolve a hostname. Check DNS, network connectivity, and proxy settings.'
    elif matches 'certificate verification failed|certificate verify failed|certificate[[:space:]:].*(not trusted|issuer|expired|not yet valid|problem)|SSL (certificate|peer)|(^|[[:space:]:])TLS([[:space:]:]|v[0-9]).*(error|failed|handshake)|Could not handshake|curl: \((35|60|77)\)'; then
        FAILURE_CODE=E_TLS
        FAILURE_HINT='Unable to verify a TLS certificate. Check the system clock, ca-certificates, and any corporate proxy CA configuration. Do not disable certificate verification.'
    elif matches 'NO_PUBKEY|EXPKEYSIG|BADSIG|signatures couldn.t be verified|not signed|OpenPGP signature verification failed|GPG check FAILED|not signed by a trusted key|Signature verification failed|Signature signature is invalid|not signable|Public key .* is not installed'; then
        FAILURE_CODE=E_SIGNATURE
        FAILURE_HINT='Unable to verify a package repository signature. Check the repository named in the error and the signing key expiration date. For legacy ROS configuration, see the official migration instructions: https://github.com/ros-infrastructure/ros-apt-source'
    elif matches 'Conflicting values set for option Signed-By'; then
        FAILURE_CODE=E_REPOSITORY_CONFLICT
        FAILURE_HINT='The same APT repository has conflicting signing key settings. Check /etc/apt/sources.list and /etc/apt/sources.list.d/ for legacy or duplicate ROS entries. This installer does not automatically delete existing configuration.'
    elif matches 'Could not get lock|Unable to acquire.*lock|is another process using it|Waiting for cache lock|Waiting for process with PID|Waiting for .*lock|Dnf is exiting|System management is locked by the application|unable to lock database|failed to open apk database'; then
        FAILURE_CODE=E_APT_LOCK
        FAILURE_HINT='Another APT, dpkg, dnf, zypper, pacman, apk, or automatic update process is running. Wait for it to finish and try again. Do not delete lock files.'
    elif matches 'dpkg was interrupted'; then
        FAILURE_CODE=E_DPKG_INTERRUPTED
        FAILURE_HINT='A previous package operation was interrupted. Run sudo dpkg --configure -a and retry after it completes.'
    elif matches 'unmet dependencies|held broken packages|pkgProblemResolver|Unable to correct problems|Broken packages|Failed to resolve the transaction|nothing provides|conflicting requests|Problem: the requested .* conflicts|failed to prepare transaction|breaks: world'; then
        FAILURE_CODE=E_DEPENDENCY
        FAILURE_HINT='Unable to resolve package dependencies. Check apt-mark showhold and the OS updates/security suites. On Ubuntu 24.04, also check noble-updates and noble-backports. On Fedora, refresh the indexes with sudo dnf -y makecache. On openSUSE, refresh them with sudo zypper --non-interactive refresh. On Arch Linux, refresh them with sudo pacman -Sy. On Alpine Linux, refresh them with sudo apk update --no-cache. Preview a repair with sudo apt-get -s --fix-broken install, sudo dnf -y distro-sync, sudo zypper --non-interactive distro-sync, or sudo apk fix.'
    elif matches 'Packages need to be removed but remove is disabled'; then
        FAILURE_CODE=E_REMOVAL_REQUIRED
        FAILURE_HINT='Setup stopped because it would remove existing packages. Review the APT output, held packages, and OS updates before retrying.'
    elif matches 'Unable to locate package|has no installation candidate|does not have a Release file|no longer has a Release file|Unable to find a match|No match for argument|No provider of .* found|target not found|no such package|No packages available to install matching|[0-9]+ unavailable|(^|[[:space:]])404([[:space:]]|$)|curl: \(22\)'; then
        FAILURE_CODE=E_REPOSITORY
        FAILURE_HINT='A package or repository is unavailable. Check the OS/ROS combination, APT sources, DNF repositories, Zypper repositories, pacman sync databases, /etc/apk/repositories, FreeBSD pkg repositories, and HTTP status. For HTTP 403 or 429, also check proxy or server access limits.'
    elif matches 'Connection failed|Failed to fetch|Failed to connect|Could not connect|Connection timed out|Connection refused|Network is unreachable|failed to synchronize all databases|curl: \((5|7|18|28|52|55|56)\)'; then
        FAILURE_CODE=E_NETWORK
        FAILURE_HINT='The download failed. Check your internet connection, firewall, and proxy settings, then try again.'
    elif matches 'Permission denied|are you root|a password is required|not in the sudoers|not allowed to execute|no tty present'; then
        FAILURE_CODE=E_PRIVILEGE
        FAILURE_HINT='Administrator privileges are missing or sudo authentication has expired. Run sudo -v, check your sudo permissions, and try again.'
    elif matches 'ros2-apt-source[.]deb: FAILED|ros2-release[.]rpm: FAILED|checksum.*(mismatch|did NOT match)|no properly formatted checksum'; then
        FAILURE_CODE=E_CHECKSUM
        FAILURE_HINT='The downloaded file does not match the expected SHA-256 checksum. It may be corrupted or changed upstream. Installation has stopped. Check the official release and installer updates.'
    elif [ "$STEP_NAME" = 'Initialize rosdep system sources' ] || [ "$STEP_NAME" = 'Update the developer rosdep cache' ]; then
        FAILURE_CODE=E_ROSDEP
        FAILURE_HINT='Unable to prepare rosdep. Check the source URL and original error in the log, /etc/ros/rosdep/sources.list.d/, and permissions on your ~/.ros/rosdep cache. Rerun setup after correcting the problem.'
    elif [ "$STEP_NAME" = 'Verify the source-build tools' ]; then
        FAILURE_CODE=E_TOOLS
        FAILURE_HINT='A required development tool is missing or failed to start. Check the preceding package installation, PATH, and any custom Python environment, then rerun setup.'
    fi
    die "$FAILURE_CODE" "$STEP_NAME failed (exit code: $STEP_STATUS). $FAILURE_HINT"
}

