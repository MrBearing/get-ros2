# The rosdep coverage report. rosdep resolves a rosdep key to a package of the
# target OS, and rosdistro publishes those entries per OS. Coverage is uneven:
# rosdistro lists only a few hundred keys for Alpine against roughly two thousand
# for Ubuntu, so a key setup installs by name can be one rosdep has no entry for.
# That is invisible until a workspace's "rosdep install" stops on it, which is
# exactly how the Alpine source build ends today.
#
# This is a report, not a step of the installation: it reads the cache
# "rosdep update" just wrote, and it never installs, removes, or selects a
# package. A rosdep failure here must not stop setup, so the caller tolerates the
# command status and reports it instead of diagnosing it.

# collect_dev_tool_keys records the development tool keys setup is about to
# install in their rosdep key form, which is the form the package lists use.
collect_dev_tool_keys() {
    DEV_TOOL_KEYS=''
    for DEV_TOOL_KEY in "$@"; do
        DEV_TOOL_KEYS="$DEV_TOOL_KEYS${DEV_TOOL_KEYS:+ }$DEV_TOOL_KEY"
    done
}

# rosdistro publishes no entry for these names on any operating system: they are
# pip package names and OS metapackages, not OS packages rosdep resolves. The
# report skips them so it names only the keys whose coverage depends on the OS.
rosdep_universal_gaps() {
    printf '%s\n' 'build-essential' 'ros-dev-tools' 'python3-pytest-repeat' \
        'python3-pytest-rerunfailures' 'python3-pytest-runner' 'rosdep' 'vcstool' \
        'colcon-core' 'colcon-common-extensions' 'colcon-ros'
}

report_rosdep_coverage() {
    # Dry run executes nothing, so there is no cache to read and no report to give.
    [ "$DRY_RUN" -eq 0 ] || return 0
    [ -n "$ROSDEP_OS_KEY" ] || return 0
    [ -n "$DEV_TOOL_KEYS" ] || return 0
    COVERAGE_FILE=$WORK_DIR/rosdep-coverage.txt
    COVERAGE_ERROR=$WORK_DIR/rosdep-coverage.err
    rm -f "$COVERAGE_FILE" "$COVERAGE_ERROR"
    # rosdep db prints "<key> -> <packages>" for every key with an entry for the OS.
    # The cache belongs to the developer, so read it as that user.
    TOLERATE_FAILURE=1
    # shellcheck disable=SC2016  # The child shell expands the paths this script passes.
    run_user 'Report the rosdep coverage for this OS' sh -c \
        'rosdep db --os="$1" >"$2" 2>"$3"' sh "$ROSDEP_OS_KEY" "$COVERAGE_FILE" "$COVERAGE_ERROR"
    COVERAGE_STATUS=$?
    TOLERATE_FAILURE=0
    if [ "$COVERAGE_STATUS" -ne 0 ]; then
        say "The rosdep coverage report for $ROSDEP_OS_KEY was unavailable (exit $COVERAGE_STATUS). Setup is unaffected."
        return 0
    fi
    TOTAL=0
    COVERED=0
    MISSING=''
    # Tool names contain no spaces or glob characters, so the split is safe.
    # shellcheck disable=SC2086
    for COVERAGE_KEY in $DEV_TOOL_KEYS; do
        if rosdep_universal_gaps | grep -qx "$COVERAGE_KEY"; then
            continue
        fi
        TOTAL=$((TOTAL + 1))
        if grep -q "^$COVERAGE_KEY -> " "$COVERAGE_FILE"; then
            COVERED=$((COVERED + 1))
        else
            MISSING="$MISSING${MISSING:+ }$COVERAGE_KEY"
        fi
    done
    [ "$TOTAL" -gt 0 ] || return 0
    say "rosdep coverage for $ROSDEP_OS_KEY: $COVERED of $TOTAL development tool keys resolve."
    [ -n "$MISSING" ] || return 0
    say "rosdep has no entry for these setup tool keys on $ROSDEP_OS_KEY: $MISSING."
    say "Setup installs them with the OS package manager or pip, so setup is unaffected. A workspace 'rosdep install' stops on any key rosdep cannot resolve for this OS."
}
