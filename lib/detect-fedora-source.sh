# Fedora is a source-build-only target: the official ROS 2 RPM repository publishes
# development tools for Fedora releases, but no ros-<distro>-* metapackages.
# Targets follow REP-2000: Fedora 43 → Lyrical, and Rolling tracks Lyrical on Fedora 44.
# Fedora's /etc/os-release has no VERSION_CODENAME, so the release number is the target.
detect_fedora_source() {
    case "${VERSION_ID:-}" in
        43|44) EXPECTED_DISTRO=lyrical ;;
        42)
            die E_OS 'Fedora 42 has no supported ROS 2 source-build target. Use Fedora 43 for ROS 2 Lyrical, or Fedora 44 for Rolling and Lyrical. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html' 3 ;;
        *)
            die E_OS "Fedora ${VERSION_ID:-unknown} is not supported. Use Fedora 43 for ROS 2 Lyrical, or Fedora 44 for Rolling and Lyrical. Fedora releases newer than 44 have no published ROS 2 repository yet. Official instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/Ubuntu-Development-Setup.html" 3 ;;
    esac
    if [ "$DISTRO" = rolling ]; then
        [ "$VERSION_ID" = 44 ] ||
            die E_DISTRO "Rolling source setup requires Fedora 44. On Fedora $VERSION_ID, explicitly select --distro $EXPECTED_DISTRO (or GET_ROS2_DISTRO=$EXPECTED_DISTRO)." 3
    else
        [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
            die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on Fedora $VERSION_ID. Rolling is supported only on Fedora 44." 3
    fi
    BOOTSTRAP_SHA256=$BOOTSTRAP_SHA256_FEDORA
    OS_IS_FEDORA=1
    OS_LABEL="Fedora $VERSION_ID"
}
