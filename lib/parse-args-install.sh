parse_args() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --distro|--variant)
                [ "$#" -ge 2 ] || die E_ARGUMENT "$1 requires a value. See --help." 2
                case "$1" in
                    --distro) DISTRO=$2 ;;
                    --variant) VARIANT=$2 ;;
                esac
                shift 2
                ;;
            --with-dev-tools) WITH_DEV_TOOLS=1; shift ;;
            --dry-run) DRY_RUN=1; shift ;;
            -y|--yes) ASSUME_YES=1; shift ;;
            -h|--help) usage; exit 0 ;;
            *) die E_ARGUMENT "Unknown argument: $1. See --help." 2 ;;
        esac
    done
    case "$VARIANT" in
        desktop|ros-base) ;;
        *) die E_ARGUMENT "The variant must be desktop or ros-base. Use --variant or GET_ROS2_VARIANT." 2 ;;
    esac
    case "$DISTRO" in
        ''|humble|jazzy|lyrical) ;;
        *) die E_ARGUMENT "The ROS 2 distribution must be humble, jazzy, or lyrical. Use --distro or GET_ROS2_DISTRO." 2 ;;
    esac
}

