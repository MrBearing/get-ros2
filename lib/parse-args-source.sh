parse_args() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --distro)
                [ "$#" -ge 2 ] || die E_ARGUMENT "$1 requires a value. See --help." 2
                DISTRO=$2
                shift 2
                ;;
            --dry-run) DRY_RUN=1; shift ;;
            -y|--yes) ASSUME_YES=1; shift ;;
            -h|--help) usage; exit 0 ;;
            *) die E_ARGUMENT "Unknown argument: $1. See --help." 2 ;;
        esac
    done
    distro_allowed source "$DISTRO" ||
        die E_ARGUMENT "The ROS 2 distribution must be $(distro_list source). Use --distro or GET_ROS2_DISTRO." 2
}

