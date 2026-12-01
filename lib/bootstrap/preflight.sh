# Read-only checks that run after platform detection and before the
# confirmation prompt, so a full disk, a busy package manager, or an
# interrupted dpkg state stops the installer before it asks for consent.
# Only tools every supported base image ships are used: df, awk, sed,
# flock, and shell globs. RHEL-family images ship no ps, so locks are probed
# through their files. flock -n never blocks: 0 means the lock is free, 1 means
# another process holds it, and 66 means the file cannot be opened
# (missing file or insufficient privileges), which is not a held lock.
# dnf 4 locks rpm through fcntl, which flock cannot observe; those locks
# keep being reported by the mid-installation diagnosis (E_APT_LOCK).
PREFLIGHT_MIN_FREE_KB=1048576
PREFLIGHT_MIN_FREE_INODES=100000

preflight() {
    preflight_disk
    preflight_locks
    preflight_dpkg_state
    if [ -d "/opt/ros/$DISTRO" ]; then
        say "Note: ROS 2 $DISTRO is already present at /opt/ros/$DISTRO. Installation reuses and updates these packages."
    fi
}

preflight_disk() {
    for TARGET in /var /opt; do
        [ -e "$TARGET" ] || TARGET=/
        AVAIL_KB=$(df -k -P "$TARGET" </dev/null 2>/dev/null | sed -n 2p | awk '{print $4}')
        case "$AVAIL_KB" in
            ''|*[!0-9]*) ;;
            *)
                [ "$AVAIL_KB" -ge "$PREFLIGHT_MIN_FREE_KB" ] ||
                    die E_DISK "The filesystem holding $TARGET has $AVAIL_KB KB free. Installing ROS 2 $DISTRO needs at least $PREFLIGHT_MIN_FREE_KB KB. Check df -h and df -i, free up space, and try again." 1
                ;;
        esac
        AVAIL_INODES=$(df -i -P "$TARGET" </dev/null 2>/dev/null | sed -n 2p | awk '{print $4}')
        case "$AVAIL_INODES" in
            ''|*[!0-9]*) ;;
            *)
                [ "$AVAIL_INODES" -ge "$PREFLIGHT_MIN_FREE_INODES" ] ||
                    die E_DISK "The filesystem holding $TARGET has $AVAIL_INODES free inodes. Installing ROS 2 $DISTRO needs at least $PREFLIGHT_MIN_FREE_INODES. Check df -h and df -i, free up space, and try again." 1
                ;;
        esac
    done
}

preflight_locks() {
    for LOCK_FILE in /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock /var/lib/dnf/system-repo.lock /lib/apk/db/lock; do
        [ -e "$LOCK_FILE" ] || continue
        flock -n -x "$LOCK_FILE" true </dev/null
        LOCK_STATUS=$?
        [ "$LOCK_STATUS" -eq 1 ] || continue
        die E_APT_LOCK 'A package manager currently holds a package lock. Wait for it to finish and try again. Do not delete lock files.' 1
    done
}

preflight_dpkg_state() {
    [ "$PKG_MGR" = apt ] || return 0
    # dpkg reports 'dpkg was interrupted' when update files from an aborted
    # operation are still pending. This glob reads the same directory dpkg
    # checks, needs no external tool (find is absent from RHEL 8 images), and
    # has no false positives: a half-configured package state is normal in
    # minimal images and does not block apt.
    [ -d /var/lib/dpkg/updates ] || return 0
    for PENDING in /var/lib/dpkg/updates/*; do
        [ -e "$PENDING" ] || continue
        die E_DPKG_INTERRUPTED 'A previous package operation was interrupted. Run sudo dpkg --configure -a and retry after it completes.' 1
    done
}
