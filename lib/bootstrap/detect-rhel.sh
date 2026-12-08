detect_rhel() {
    PKG_MGR=dnf
    case "$PLATFORM_ID" in
        platform:el8) RHEL_MAJOR=8 ;;
        platform:el9) RHEL_MAJOR=9 ;;
        platform:el10) RHEL_MAJOR=10 ;;
        *)
            case "$VERSION_ID" in
                8|8.*) RHEL_MAJOR=8 ;;
                9|9.*) RHEL_MAJOR=9 ;;
                10|10.*) RHEL_MAJOR=10 ;;
                *) die E_OS "RHEL ${VERSION_ID:-unknown} is not supported. Use RHEL, Rocky Linux, or AlmaLinux 8, 9, or 10. Official instructions: https://docs.ros.org/en/rolling/Installation/RHEL-Install-RPMs.html" 3 ;;
            esac ;;
    esac
    ROW=$(platform_row rhel "$RHEL_MAJOR")
    [ -n "$ROW" ] ||
        die E_OS "RHEL ${VERSION_ID:-unknown} is not supported. Use RHEL, Rocky Linux, or AlmaLinux 8, 9, or 10. Official instructions: https://docs.ros.org/en/rolling/Installation/RHEL-Install-RPMs.html" 3
    EXPECTED_DISTRO=$(platform_field "$ROW" 8)
    BOOTSTRAP_SHA256=$(bootstrap_sha "$(platform_field "$ROW" 10)")
    [ -z "$DISTRO" ] && DISTRO=$EXPECTED_DISTRO
    [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
        die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on RHEL $RHEL_MAJOR. The $DISTRO packages are not built for this OS release." 3
    command -v dnf >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'dnf was not found. Run this installer in a standard RHEL-family environment.' 3
    command -v rpm >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'rpm was not found. Run this installer in a standard RHEL-family environment.' 3
    ARCH=$(uname -m) || die E_DETECTION 'Unable to detect the package architecture.' 3
    case "$ARCH" in
        x86_64) ;;
        # packages.ros.org publishes the RHEL binary repositories for x86_64 only;
        # the aarch64 trees exist but carry zero packages (verified 2026-12-08 for
        # RHEL 8, 9, and 10), so an aarch64 install would fail late and confusingly.
        aarch64)
            die E_ARCH "RHEL on aarch64 is not supported: the official ROS 2 RPM repository publishes binary packages for x86_64 only. Run this installer on an x86_64 RHEL installation. Official instructions: https://docs.ros.org/en/rolling/Installation/RHEL-Install-RPMs.html" 3 ;;
        *) die E_ARCH "Unsupported CPU architecture: $ARCH. A 64-bit x86_64 RHEL installation is required." 3 ;;
    esac
    report_platform "${PRETTY_NAME:-$(platform_field "$ROW" 11)}"
}

