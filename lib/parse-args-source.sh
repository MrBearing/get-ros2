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
    case "$DISTRO" in
        rolling|humble|jazzy|lyrical) ;;
        *) die E_ARGUMENT "The ROS 2 distribution must be rolling, humble, jazzy, or lyrical. Use --distro or GET_ROS2_DISTRO." 2 ;;
    esac
}

