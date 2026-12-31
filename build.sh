#!/bin/sh
# Build the published POSIX sh installers from fragments under scripts/ and
# YAML tables under config/ (read with mikefarah yq v4).
#
# Usage:
#   sh build.sh                     regenerate install.sh and setup-source.sh
#   sh build.sh --check             fail if the committed scripts differ from
#                                   the generated output (writes nothing into
#                                   the repo; safe on read-only CI mounts)
#   sh build.sh --print-manifest    list "<target>\t<fragment>" in order
#
# Determinism: running this twice produces byte-identical output. Fragments
# carry no shebang (except the per-entry-point header) and no surrounding
# blank lines; exactly one blank line is inserted between fragments. A
# fragment line that is only "#@directive [args]@" is replaced by generated
# shell; "#@token@" inside a line is replaced inline. config/ is read here
# only: the published scripts stay self-contained.
# $row / $*_fragments splitting is the parser here (set -f below), and the
# printf templates intentionally quote the generated $VERSION_ID.
# shellcheck disable=SC2016,SC2086,SC1003
set -u
# Word splitting over config rows must never glob.
set -f

# shellcheck disable=SC1007
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SCRIPTS=$ROOT/scripts
CONFIG=$ROOT/config

fail() {
    printf 'build.sh: %s\n' "$1" >&2
    exit 1
}

# The config tables are YAML; yq is the only build dependency (GitHub's
# hosted Ubuntu runners ship mikefarah yq pre-installed; locally see
# scripts/README.md). Check both the flavour and the required query syntax.
command -v yq >/dev/null 2>&1 ||
    fail 'yq (https://github.com/mikefarah/yq) is required to build; see scripts/README.md'
yq_version=$(yq --version 2>/dev/null) ||
    fail 'yq is not runnable; install mikefarah/yq v4'
case $yq_version in
    *'mikefarah/yq'*' v4.'*) ;;
    *) fail "yq v4 (mikefarah) is required, found: $yq_version" ;;
esac
yq_probe=$(yq -n -r 'if true then "ok" elif false then "bad" else "bad" end' 2>/dev/null) ||
    fail 'yq must support if/then/elif/else/end (mikefarah yq v4.54.1 or later)'
[ "$yq_probe" = ok ] ||
    fail 'yq must support if/then/elif/else/end (mikefarah yq v4.54.1 or later)'

# Fragment order for each entry point lives in config/manifest.yaml (one
# component per fragment, tagged install and/or source). Filtering that list
# by target is the only definition of concatenation order; a component
# tagged for both is byte-identical shared code.
[ -f "$CONFIG/manifest.yaml" ] || fail 'missing config file: config/manifest.yaml'
manifest_rows=$(yq -r '.components[] | "component " + .path + " " + (.targets | join(" "))' \
    "$CONFIG/manifest.yaml" 2>/dev/null) ||
    fail 'config/manifest.yaml: expected components[] with path and targets'
[ -n "$manifest_rows" ] || fail 'config/manifest.yaml lists no components'
fragments_for() {
    printf '%s\n' "$manifest_rows" |
        awk -v want="$1" '{
            for (i = 3; i <= NF; i++) if ($i == want) { print $2; next }
        }'
}
install_fragments=$(fragments_for install)
source_fragments=$(fragments_for source)
[ -n "$install_fragments" ] || fail 'config/manifest.yaml lists no install components'
[ -n "$source_fragments" ] || fail 'config/manifest.yaml lists no source components'

# Package managers the generated pkg_* dispatch may route to. An adapter
# lives in scripts/pkgmgr/<mgr>/<mgr>.sh, implements every operation in
# PKG_OPS plus <mgr>_setup_repository, and is listed in both manifests;
# the feature layer only ever calls pkg_* functions and setup_repository.
PLATFORM_PKG_MGRS='apt'
PKG_OPS='update install upgrade enable_repository'

# ---------------------------------------------------------------- config ---

# Every YAML table is projected into the row strings the renderers consume.
# Quoting problems surface here as yq errors on a missing/!str field; the
# strict helpers below turn those into named build failures.

platform_data=$(yq -r '
    (.platforms[] as $os |
        if ($os.releases | type) != "!!seq" then
            "NO_RELEASES " + $os.id
        else
            ($os.releases[] |
                if .status == "supported" then
                    "platform_row " + $os.id + " " + .version + " " + .distro + " " +
                    .codename + " " + .repository_config_sha256 + " supported"
                elif .status == "eol" then
                    "platform_row " + $os.id + " " + .version + " - - - eol " + .message
                else "BAD_STATUS " + $os.id + " " + .version + " " + (.status | tostring)
                end)
        end),
    (.platforms[] | "os_row " + .id + " " + .display + " " + .pkg_mgr),
    (.platforms[] | "arch_row " + .id + " " + (.architectures | join(" ")))
' "$CONFIG/platforms.yaml" 2>/dev/null) ||
    fail 'config/platforms.yaml: cannot read platforms[]'
[ -n "$platform_data" ] ||
    fail 'config/platforms.yaml: missing or empty platforms[] list'
distro_rows=$(yq -r '.distributions[] | "distro_row " + .name + " " + (.targets | join(" "))' \
    "$CONFIG/distros.yaml" 2>/dev/null) || distro_rows=''
tools_rows=$(yq -r '.source_tools | to_entries[] | "distro_tools " + .key + " " + (.value | join(" "))' \
    "$CONFIG/distros.yaml" 2>/dev/null) || tools_rows=''
skip_rows=$(yq -r '.rosdep_skip_keys | to_entries[] | "skip_keys " + .key + " " + (.value | join(" "))' \
    "$CONFIG/distros.yaml" 2>/dev/null) || skip_rows=''
[ -n "$distro_rows" ] || fail 'config/distros.yaml: missing or empty distributions[] list'
[ -n "$tools_rows" ] || fail 'config/distros.yaml: missing or empty source_tools map'
[ -n "$skip_rows" ] || fail 'config/distros.yaml: missing or empty rosdep_skip_keys map'
distro_data="$distro_rows
$tools_rows
$skip_rows"
repo_config_version=$(yq -r '.version' "$CONFIG/repository.yaml" 2>/dev/null) ||
    fail 'config/repository.yaml: cannot read version'

# YAML type discipline: a release version or the repository configuration package version
# written without quotes is parsed as a number (22.04 -> 22.04, 1.30 -> 1.3),
# which would silently corrupt the detection table. yq reports the node kind,
# so reject anything that is not a string.
bad_type=$(yq -r '[.platforms[] | select(.releases) | .releases[] |
    select((.version | tag) != "!!str") | .version | tostring] | join(",")' \
    "$CONFIG/platforms.yaml" 2>/dev/null)
case $bad_type in
    *[0-9]*)
        fail "config/platforms.yaml: release version must be quoted (a number loses digits): $bad_type" ;;
esac
if [ "$(yq -r '.version | tag' "$CONFIG/repository.yaml" 2>/dev/null)" != '!!str' ]; then
    fail 'config/repository.yaml: version must be a quoted string'
fi
[ -n "$repo_config_version" ] || fail 'config/repository.yaml: version missing'
printf '%s\n' "$platform_data" | grep -q '^BAD_STATUS ' &&
    fail "config/platforms.yaml: release status must be supported or eol"
printf '%s\n' "$platform_data" | grep -q '^NO_RELEASES ' &&
    fail "config/platforms.yaml: every os needs a releases list"

# Quoting or backslashes in table values would break the generated case
# statements; refuse them instead of escaping.
while IFS= read -r row; do
    case $row in
        *"'"* | *'"'* | *'\'*)
            fail "forbidden quote character in config row: $row" ;;
    esac
done <<CONFIGROWS
$platform_data
$distro_data
CONFIGROWS

case $repo_config_version in
    *"'"* | *'"'* | *'\'*)
        fail "forbidden quote character in repository configuration package version: $repo_config_version" ;;
    *[!A-Za-z0-9._+-]*)
        fail "repository configuration package version has forbidden characters: $repo_config_version" ;;
esac

os_exists() {
    printf '%s\n' "$platform_data" |
        grep -Eq "^os_row $1( |$)"
}

# Package managers actually used by the os_row table, in first-seen order.
unique_pkg_mgrs() {
    printf '%s\n' "$platform_data" |
        awk '$1 == "os_row" { print $4 }' | awk '!seen[$0]++'
}

os_display_name() {
    printf '%s\n' "$platform_data" |
        awk -v id="$1" '$1 == "os_row" && $2 == id { printf "%s", $3 }'
}

# Join lines as: a / a or b / a, b, or c.
join_comma_or() {
    all=$(cat)
    [ -n "$all" ] || return 0
    total=$(printf '%s\n' "$all" | grep -c .)
    i=0
    printf '%s\n' "$all" | while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        i=$((i + 1))
        if [ "$i" -eq 1 ]; then printf '%s' "$entry"
        elif [ "$i" -eq "$total" ]; then
            if [ "$total" -eq 2 ]; then printf ' or %s' "$entry"
            else printf ', or %s' "$entry"
            fi
        else printf ', %s' "$entry"
        fi
    done
}

# Join lines as: a / a or b / a, b or c (architecture lists).
join_or() {
    all=$(cat)
    [ -n "$all" ] || return 0
    total=$(printf '%s\n' "$all" | grep -c .)
    i=0
    printf '%s\n' "$all" | while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        i=$((i + 1))
        if [ "$i" -eq 1 ]; then printf '%s' "$entry"
        elif [ "$i" -eq "$total" ]; then
            if [ "$total" -eq 2 ]; then printf ' or %s' "$entry"
            else printf ', %s' "$entry"
            fi
        else printf ', %s' "$entry"
        fi
    done
}

# "Ubuntu 22.04, 24.04, or 26.04": display name once, then versions.
supported_version_list() {
    list_id=$1
    display=$(os_display_name "$list_id")
    printf '%s\n' "$platform_data" |
        awk -v id="$list_id" -v display="$display" '
            { kind = $1 }
            kind != "platform_row" || $2 != id { next }
            {
                # status is the 7th field of a platform_row
                status = $7
                if (status != "supported") next
                if (!shown++) printf "%s %s\n", display, $3
                else printf "%s\n", $3
            }
        ' | join_comma_or
}

distro_names() {
    # Names (config order) carrying the given flag: install | source.
    printf '%s\n' "$distro_data" |
        awk -v want="$1" '
            $1 != "distro_row" { next }
            {
                flags = $0
                sub(/^distro_row [^ ]+ */, "", flags)
                if (flags ~ ("(^| )" want "($| )")) print $2
            }
        '
}

validate_config() {
    seen_versions=$(mktemp) || fail 'unable to create a temporary file'
    # shellcheck disable=SC2064
    trap "rm -f '$seen_versions'" 0 INT TERM
    while read -r row; do
        [ -n "$row" ] || continue
        set -- $row
        kind=$1; shift
        case "$kind" in
            os_row)
                [ "$#" -eq 3 ] ||
                    fail "os_row takes exactly <id> <display name> <pkg mgr>: $row"
                case $1 in
                    *[!A-Za-z0-9._-]*)
                        fail "os id has forbidden characters: $1" ;;
                esac
                [ "$(printf '%s\n' "$platform_data" | grep -Ec "^os_row $1( |\$)")" -eq 1 ] ||
                    fail "duplicate os_row id: $1"
                case $2 in
                    *[!A-Za-z0-9._-]*)
                        fail "os display name has forbidden characters: $2" ;;
                esac
                case $3 in
                    *[!A-Za-z0-9._-]*)
                        fail "package manager has forbidden characters: $3" ;;
                esac
                case " $PLATFORM_PKG_MGRS " in
                    *" $3 "*) ;;
                    *) fail "os_row $1 uses unknown pkg mgr: $3" ;;
                esac
                ;;
            platform_row)
                [ "$#" -ge 6 ] || fail "platform_row needs at least 6 fields: $row"
                p_id=$1; p_version=$2; p_distro=$3; p_codename=$4; p_sha=$5; p_status=$6
                shift 6
                case $p_version in
                    *[!0-9.]* | .* | *.)
                        fail "platform version has forbidden characters: $p_id $p_version" ;;
                esac
                case $p_distro in
                    *[!A-Za-z0-9._-]*)
                        fail "platform distro has forbidden characters: $p_id $p_version" ;;
                esac
                case $p_codename in
                    *[!A-Za-z0-9._-]*)
                        fail "platform codename has forbidden characters: $p_id $p_version" ;;
                esac
                os_exists "$p_id" || fail "platform_row for unknown os id: $p_id"
                if grep -Fxq "$p_id $p_version" "$seen_versions"; then
                    fail "duplicate platform row: $p_id $p_version"
                fi
                printf '%s %s\n' "$p_id" "$p_version" >> "$seen_versions"
                case "$p_status" in
                    supported)
                        case $p_sha in
                            '' | *[!0-9a-f]*)
                                fail "repository configuration sha256 is not lowercase hex: $p_id $p_version" ;;
                        esac
                        [ "${#p_sha}" -eq 64 ] ||
                            fail "repository configuration sha256 is not 64 characters: $p_id $p_version"
                        [ -n "$p_distro" ] && [ -n "$p_codename" ] ||
                            fail "supported row needs distro and codename: $p_id $p_version"
                        case "$#" in
                            0) ;;
                            *) fail "platform_row has unexpected flags: $p_id $p_version" ;;
                        esac
                        ;;
                    eol)
                        [ "$#" -ge 1 ] ||
                            fail "eol row needs an end-of-life message: $p_id $p_version"
                        ;;
                    *) fail "unknown platform_row status: $p_status ($p_id $p_version)" ;;
                esac
                ;;
            arch_row)
                [ "$#" -ge 2 ] || fail "arch_row needs <id> <arch>...: $row"
                os_exists "$1" || fail "arch_row for unknown os id: $1"
                shift
                for arch in "$@"; do
                    case $arch in
                        *[!A-Za-z0-9._-]*)
                            fail "architecture has forbidden characters: $arch" ;;
                    esac
                done
                ;;
            *) fail "unknown row kind in platforms table: $kind" ;;
        esac
    done <<PLATFORMROWS
$platform_data
PLATFORMROWS
    distro_seen=$(mktemp)
    while read -r row; do
        [ -n "$row" ] || continue
        set -- $row
        kind=$1; shift
        case "$kind" in
            distro_row)
                [ "$#" -ge 2 ] || fail "distro_row needs <name> [install] [source]: $row"
                name=$1; shift
                case $name in
                    *[!A-Za-z0-9._-]*)
                        fail "distro name has forbidden characters: $name" ;;
                esac
                case " $* " in
                    *' install '* | *' source '*) ;;
                    *) fail "distro_row needs install and/or source: $row" ;;
                esac
                for flag in "$@"; do
                    case "$flag" in
                        install | source) ;;
                        *) fail "unknown distro_row flag: $flag ($row)" ;;
                    esac
                done
                if grep -Fxq "$name" "$distro_seen"; then
                    fail "duplicate distro_row: $name"
                fi
                printf '%s\n' "$name" >> "$distro_seen"
                ;;
            distro_tools)
                [ "$#" -ge 2 ] || fail "distro_tools needs <pattern> <package>...: $row"
                case $1 in
                    *[!A-Za-z0-9._\|-]*)
                        fail "distro_tools pattern has forbidden characters: $1" ;;
                esac
                shift
                for package in "$@"; do
                    case $package in
                        *[!A-Za-z0-9._+-]*)
                            fail "package name has forbidden characters: $package" ;;
                    esac
                done
                ;;
            skip_keys)
                [ "$#" -ge 2 ] || fail "skip_keys needs <pattern> <key>...: $row"
                case $1 in
                    *[!A-Za-z0-9._\|-]*)
                        fail "skip_keys pattern has forbidden characters: $1" ;;
                esac
                shift
                for key in "$@"; do
                    case $key in
                        *[!A-Za-z0-9._+-]*)
                            fail "rosdep key has forbidden characters: $key" ;;
                    esac
                done
                ;;
            *) fail "unknown row kind in distros table: $kind" ;;
        esac
    done <<DISTROROWS
$distro_data
DISTROROWS
    rm -f "$seen_versions" "$distro_seen"
}

validate_cross_references() {
    tmpdist=$(mktemp) || fail 'unable to create a temporary file'
    # Install distros need a supported platform row.
    distro_names install > "$tmpdist"
    while read -r distro; do
        [ -n "$distro" ] || continue
        printf '%s\n' "$platform_data" |
            awk -v d="$distro" '
                $1 == "platform_row" && $7 == "supported" && $4 == d { found = 1 }
                END { exit found ? 0 : 1 }
            ' ||
            fail "install distro $distro has no supported platform row"
    done < "$tmpdist"
    # Supported platform rows may only name distros the installer promises.
    while read -r distro; do
        [ -n "$distro" ] || continue
        grep -Fxq "$distro" "$tmpdist" ||
            fail "supported platform row names distro $distro, which is not an install distro"
    done <<PLATFORMDISTROS
$(printf '%s\n' "$platform_data" | awk '$1 == "platform_row" && $7 == "supported" { print $4 }' | sort -u)
PLATFORMDISTROS
    # Source distros need exactly one distro_tools row and one skip_keys row
    # (case-pattern alternation: lyrical|rolling).
    distro_names source > "$tmpdist"
    while read -r distro; do
        [ -n "$distro" ] || continue
        tools=$(printf '%s\n' "$distro_data" |
            awk -v d="$distro" '
                $1 == "distro_tools" {
                    n = split($2, parts, "|")
                    for (i = 1; i <= n; i++) if (parts[i] == d) count++
                }
                END { print count + 0 }
            ')
        [ "$tools" -eq 1 ] ||
            fail "source distro $distro must match exactly one distro_tools row (found $tools)"
        skip=$(printf '%s\n' "$distro_data" |
            awk -v d="$distro" '
                $1 == "skip_keys" {
                    n = split($2, parts, "|")
                    for (i = 1; i <= n; i++) if (parts[i] == d) count++
                }
                END { print count + 0 }
            ')
        [ "$skip" -eq 1 ] ||
            fail "source distro $distro must match exactly one skip_keys row (found $skip)"
    done < "$tmpdist"
    rm -f "$tmpdist"
}

validate_pkg_adapters() {
    # Every package manager used by an os_row must ship an adapter that
    # implements every pkg_* operation, plus the ROS 2 repository configuration
    # somewhere under its directory (apt keeps setup_repository in the
    # per-entry-point repository-{install,source}.sh fragments).
    for mgr in $(unique_pkg_mgrs); do
        adapter=$SCRIPTS/pkgmgr/$mgr/$mgr.sh
        [ -f "$adapter" ] || fail "pkg mgr $mgr has no adapter: scripts/pkgmgr/$mgr/$mgr.sh"
        for op in $PKG_OPS; do
            grep -q "^${mgr}_${op}()" "$adapter" ||
                fail "adapter scripts/pkgmgr/$mgr/$mgr.sh is missing ${mgr}_${op}()"
        done
        # The generated scripts only contain their own target's fragments,
        # so each target must define the function in one of those.
        for target in install source; do
            target_fragments=$(fragments_for "$target")
            printf '%s\n' "$target_fragments" | grep -Fxq "pkgmgr/$mgr/$mgr.sh" ||
                fail "adapter scripts/pkgmgr/$mgr/$mgr.sh is missing from $target fragments"
            defined=
            for fragment in $target_fragments; do
                case $fragment in
                    "pkgmgr/$mgr/"*)
                        if grep -q "^${mgr}_setup_repository()" "$SCRIPTS/$fragment" 2>/dev/null; then
                            defined=1
                        fi ;;
                esac
            done
            [ -n "$defined" ] ||
                fail "pkg mgr $mgr never defines ${mgr}_setup_repository() in a $target fragment under scripts/pkgmgr/$mgr/"
        done
    done
    # Each entry point must derive PKG_MGR from the os_row table so the
    # dispatcher is always configured before any pkg_* call runs.
    for target in install source; do
        grep -q '^ *#@pkg_mgr_case@$' \
            "$SCRIPTS/bootstrap/detect-platform-$target.sh" ||
            fail "scripts/bootstrap/detect-platform-$target.sh is missing the #@pkg_mgr_case@ marker"
    done
}

validate_config
validate_cross_references
validate_pkg_adapters

# ------------------------------------------------------------ rendering ---

check_manifests() {
    manifest_error=$(printf '%s\n' "$manifest_rows" |
        awk '
            {
                path = $2
                path_count[path]++
                if (path_count[path] == 2)
                    printf "fragment listed more than once: scripts/%s\n", path
                for (i = 3; i <= NF; i++) {
                    key = path SUBSEP $i
                    target_count[key]++
                    if (target_count[key] == 2)
                        printf "fragment target listed more than once: scripts/%s (%s)\n", path, $i
                }
            }
        ')
    [ -z "$manifest_error" ] || fail "$manifest_error"
    for target in install source; do
        first=$(fragments_for "$target" | head -n 1)
        [ "$first" = "core/header-$target.sh" ] ||
            fail "first $target fragment must be core/header-$target.sh, found: $first"
    done
    ALL_FRAGMENTS=$(printf '%s\n' $install_fragments $source_fragments | tr '\n' ' ')
    for fragment in $ALL_FRAGMENTS; do
        [ -f "$SCRIPTS/$fragment" ] ||
            fail "fragment listed but missing: scripts/$fragment"
    done
    for fragment in $(cd "$SCRIPTS" && find . -type f -name '*.sh' | sed 's|^\./||' | sort); do
        case " $ALL_FRAGMENTS " in
            *" $fragment "*) ;;
            *) fail "fragment file not listed in any manifest: scripts/$fragment" ;;
        esac
    done
}

render_platform_case() {
    case_id=$1
    version_list=$(supported_version_list "$case_id")
    display=$(os_display_name "$case_id")
    printf '    case "$VERSION_ID" in\n'
    printf '%s\n' "$platform_data" |
        awk -v id="$case_id" '
            $1 == "platform_row" && $2 == id {
                if ($7 == "supported") {
                    printf "        %s)\n", $3
                    printf "            EXPECTED_DISTRO=%s; CODENAME=%s\n", $4, $5
                    printf "            REPO_CONFIG_SHA256=%s ;;\n", $6
                } else if ($7 == "eol") {
                    msg = $0
                    sub(/^platform_row [^ ]+ [^ ]+ [^ ]+ [^ ]+ [^ ]+ eol /, "", msg)
                    printf "        %s) die E_OS '"'"'%s'"'"' 3 ;;\n", $3, msg
                }
            }
        '
    printf '        *) die E_OS "%s $VERSION_ID is not supported. Use %s." 3 ;;\n' \
        "$display" "$version_list"
    printf '    esac\n'
}

arch_entries() {
    printf '%s\n' "$platform_data" |
        awk -v id="$1" '
            $1 == "arch_row" && $2 == id {
                for (i = 3; i <= NF; i++) print $i
            }
        '
}

render_arch_case() {
    arch_id=$1
    display=$(os_display_name "$arch_id")
    pattern=$(arch_entries "$arch_id" | paste -sd '|' -)
    readable=$(arch_entries "$arch_id" | join_or)
    printf '    case "$ARCH" in\n        %s) ;;\n' "$pattern"
    printf '        *) die E_ARCH "Unsupported CPU architecture: $ARCH. A 64-bit %s installation (%s) is required." 3 ;;\n' \
        "$display" "$readable"
    printf '    esac\n'
}

render_os_dispatch() {
    printf '%s\n' "$platform_data" |
        awk '$1 == "os_row" { printf "        %s) detect_%s ;;\n", $2, $2 }'
}

# The package manager for the detected distribution, derived from os_row so a
# new OS selects its adapter without editing the detection fragment.
render_pkg_mgr_case() {
    printf '    case "$ID" in\n'
    printf '%s\n' "$platform_data" |
        awk '$1 == "os_row" { printf "        %s) PKG_MGR=%s ;;\n", $2, $4 }'
    printf '    esac\n'
}

# One pkg_<op> dispatcher per package-manager operation. The feature layer
# calls only these; each arm forwards to the <mgr>_<op> adapter function.
render_pkg_dispatch() {
    mgrs=$(unique_pkg_mgrs)
    for op in $PKG_OPS; do
        printf 'pkg_%s() {\n    case "$PKG_MGR" in\n' "$op"
        printf '%s\n' "$mgrs" |
            awk -v op="$op" '{ printf "        %s) %s_%s \"$@\" ;;\n", $1, $1, op }'
        printf '    esac\n}\n'
    done
}

# setup_repository installs the per-OS ROS 2 package repository configuration
# package; it dispatches to <mgr>_setup_repository like the other operations.
render_pkg_repository_dispatch() {
    printf 'setup_repository() {\n    case "$PKG_MGR" in\n'
    unique_pkg_mgrs | awk '{ printf "        %s) %s_setup_repository ;;\n", $1, $1 }'
    printf '    esac\n}\n'
}

render_distro_whitelist() {
    mode=$1
    names=$(distro_names "$mode")
    pattern=$(printf '%s\n' "$names" | paste -sd '|' -)
    message=$(printf '%s\n' "$names" | join_comma_or)
    [ "$mode" != install ] || pattern="''|$pattern"
    printf '    case "$DISTRO" in\n        %s) ;;\n' "$pattern"
    printf '        *) die E_ARGUMENT "The ROS 2 distribution must be %s. Use --distro or GET_ROS2_DISTRO." 2 ;;\n' "$message"
    printf '    esac\n'
}

render_distro_tools() {
    printf '    case "$DISTRO" in\n'
    printf '%s\n' "$distro_data" |
        awk '$1 == "distro_tools" {
            line = "        " $2 ") set -- \"$@\" "
            for (i = 3; i <= NF; i++) {
                if (length(line) + length($i) + 1 > 96) {
                    printf "%s\\\n", line
                    line = "            " $i " "
                } else {
                    line = line $i " "
                }
            }
            sub(/ $/, "", line)
            printf "%s ;;\n", line
        }'
    printf '    esac\n'
}

render_skip_keys() {
    printf '    case "$DISTRO" in\n'
    printf '%s\n' "$distro_data" |
        awk '$1 == "skip_keys" {
            keys = ""
            for (i = 3; i <= NF; i++) keys = keys (i > 3 ? " " : "") $i
            printf "        %s) SKIP_KEYS='"'"'%s'"'"' ;;\n", $2, keys
        }'
    printf '    esac\n'
}

inline_replace() {
    prefix=${1%%"$2"*}
    suffix=${1#*"$2"}
    printf '%s' "$prefix$3$suffix"
}

render_line() {
    line=$1
    trimmed=${line#"${line%%[![:space:]]*}"}
    case $trimmed in
        '#@'*'@')
            body=${trimmed#'#@'}
            body=${body%'@'}
            directive=${body%% *}
            argument=''
            case $body in
                *' '*) argument=${body#* } ;;
            esac
            case "$directive" in
                platform_case) render_platform_case "$argument" ;;
                arch_case) render_arch_case "$argument" ;;
                os_dispatch) render_os_dispatch ;;
                pkg_mgr_case) render_pkg_mgr_case ;;
                pkg_dispatch) render_pkg_dispatch ;;
                pkg_repository_dispatch) render_pkg_repository_dispatch ;;
                distro_whitelist) render_distro_whitelist "$argument" ;;
                distro_tools) render_distro_tools ;;
                skip_keys) render_skip_keys ;;
                *) fail "unknown directive in $2: $trimmed" ;;
            esac
            return 0
            ;;
    esac
    while :; do
        case $line in
            *'#@wsl_versions@'*)
                line=$(inline_replace "$line" '#@wsl_versions@' \
                    "$(supported_version_list ubuntu)")
                continue ;;
            *'#@repository_version@'*)
                line=$(inline_replace "$line" '#@repository_version@' "$repo_config_version")
                continue ;;
            *'#@'*)
                fail "unknown inline token in $2: $line" ;;
        esac
        printf '%s\n' "$line"
        return 0
    done
}

render_fragment() {
    [ -f "$SCRIPTS/$1" ] || fail "fragment missing: scripts/$1"
    while IFS= read -r line || [ -n "$line" ]; do
        case $line in
            *'#@'*) render_line "$line" "$1" ;;
            *) printf '%s\n' "$line" ;;
        esac
    done < "$SCRIPTS/$1"
}

render() {
    RENDER_LIST=$1
    RENDER_FIRST=1
    for fragment in $RENDER_LIST; do
        [ -f "$SCRIPTS/$fragment" ] ||
            fail "fragment listed but missing: scripts/$fragment"
        if [ "$RENDER_FIRST" -eq 1 ]; then
            RENDER_FIRST=0
        else
            printf '\n'
        fi
        render_fragment "$fragment"
    done
}

generate_to() {
    (
        TARGET_DIR=$1
        check_manifests
        STAGING_DIR=$(mktemp -d) || fail 'unable to create a temporary directory'
        trap 'rm -rf "$STAGING_DIR"' 0
        trap 'exit 1' INT TERM
        render "$install_fragments" > "$STAGING_DIR/install.sh" ||
            fail 'unable to render install.sh'
        render "$source_fragments" > "$STAGING_DIR/setup-source.sh" ||
            fail 'unable to render setup-source.sh'
        if grep -q '#@' "$STAGING_DIR/install.sh" "$STAGING_DIR/setup-source.sh"; then
            fail 'unexpanded marker left in the generated output'
        fi
        chmod 755 "$STAGING_DIR/install.sh" "$STAGING_DIR/setup-source.sh" ||
            fail 'unable to set generated script permissions'
        # Validate both outputs before replacing either published script.
        sh -n "$STAGING_DIR/install.sh" || fail 'generated install.sh does not parse'
        sh -n "$STAGING_DIR/setup-source.sh" || fail 'generated setup-source.sh does not parse'
        mv "$STAGING_DIR/install.sh" "$STAGING_DIR/setup-source.sh" "$TARGET_DIR/" ||
            fail 'unable to publish generated scripts'
    ) || fail 'unable to generate published scripts'
}

usage() {
    printf 'usage: sh build.sh [--check | --print-manifest]\n'
}

case "${1:-}" in
    '')
        generate_to "$ROOT"
        printf 'build.sh: generated install.sh and setup-source.sh\n'
        ;;
    --print-manifest)
        for fragment in $install_fragments; do
            printf 'install.sh\t%s\n' "$fragment"
        done
        for fragment in $source_fragments; do
            printf 'setup-source.sh\t%s\n' "$fragment"
        done
        ;;
    --check)
        [ "$#" -eq 1 ] || { usage; exit 2; }
        # Never write into the repository: CI mounts it read-only.
        CHECK_DIR=$(mktemp -d) || fail 'unable to create a temporary directory'
        # shellcheck disable=SC2064
        trap "rm -rf '$CHECK_DIR'" 0 INT TERM
        generate_to "$CHECK_DIR"
        CHECK_STATUS=0
        for script in install.sh setup-source.sh; do
            if [ ! -f "$ROOT/$script" ]; then
                printf 'build.sh: %s is missing from the repository\n' "$script" >&2
                CHECK_STATUS=1
                continue
            fi
            # cksum is POSIX; cmp is absent from RHEL base images.
            if [ "$(cksum < "$CHECK_DIR/$script")" != "$(cksum < "$ROOT/$script")" ]; then
                printf 'build.sh: %s is out of date; run: sh build.sh\n' "$script" >&2
                CHECK_STATUS=1
            fi
        done
        exit "$CHECK_STATUS"
        ;;
    -h|--help)
        usage
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac
