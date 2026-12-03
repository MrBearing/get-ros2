#!/usr/bin/env bash
# The single source of truth for which OS releases a ROS 2 distribution targets
# is rosdistro's <distro>/distribution.yaml release_platforms block. data/
# platforms.toml restates those rows for the installer, so a target rotation
# (a new Fedora, Ubuntu, Debian, or RHEL release) silently leaves this repository
# behind. This suite fetches release_platforms for every supported distribution
# and proves data/ agrees, so a rotation fails here instead of surprising users.
#
# Needs curl and python3 3.11+ (tomllib), so CI runs it on the runner host in a
# scheduled workflow; target OS containers skip it, like tests/data-consistency.sh.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$directory/.." && pwd)
work=$(mktemp -d /tmp/get-ros2-rosdistro.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
count=0
pass() { count=$((count + 1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { printf 'not ok - %s\n' "$*" >&2; exit 1; }

if ! command -v curl >/dev/null 2>&1; then
    printf 'ok %s - rosdistro release platforms (skipped: needs curl)\n' "$((count + 1))"
    exit 0
fi
if ! command -v python3 >/dev/null 2>&1 ||
    ! python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
    printf 'ok %s - rosdistro release platforms (skipped: needs python3 3.11+)\n' "$((count + 1))"
    exit 0
fi

# The distributions data/ offers, deduplicated and in file order.
distros=$(python3 - "$root" <<'PY'
import sys, tomllib
from pathlib import Path

with (Path(sys.argv[1]) / "data" / "distros.toml").open("rb") as handle:
    distros = tomllib.load(handle)["distro"]
seen = []
for row in distros:
    if row["status"] == "supported" and row["name"] not in seen:
        seen.append(row["name"])
print(" ".join(seen))
PY
)
[ -n "$distros" ] || fail 'no supported distributions found in data/distros.toml'

# Fetch each distribution once. --retry absorbs a transient GitHub failure
# without hiding a real rotation.
for distro in $distros; do
    curl --fail --silent --show-error --location --retry 3 --retry-all-errors \
        --proto '=https' --tlsv1.2 --connect-timeout 15 --max-time 120 \
        "https://raw.githubusercontent.com/ros/rosdistro/master/$distro/distribution.yaml" \
        > "$work/$distro.yaml" || fail "unable to fetch rosdistro for $distro"
done

# Compare both directions per distribution and print one result line each:
#   OK <distro>       - data/ and rosdistro agree.
#   NEW <distro> ...  - rosdistro added a release data/ lacks (a rotation to ship).
#   STALE <distro> .. - data/ defaults to a release rosdistro dropped.
#   NOTE <distro> ... - a documented exception, reported but not failed.
#
# Only rows carrying a bootstrap_key are official repository targets, which is
# the set release_platforms describes: the experimental source-only rows
# (openSUSE, Arch, Alpine) ship no ROS 2 repository and are absent upstream on
# purpose. A row's release is named by codename for Ubuntu and Debian and by
# number for Fedora and RHEL, so the row's codename wins when it has one.
python3 - "$root" "$work" > "$work/report.txt" <<'PY'
import sys, tomllib
from pathlib import Path

root, work = Path(sys.argv[1]), Path(sys.argv[2])
with (root / "data" / "platforms.toml").open("rb") as handle:
    platforms = tomllib.load(handle)["platform"]
with (root / "data" / "distros.toml").open("rb") as handle:
    distros = tomllib.load(handle)["distro"]

# Upstream targets deliberately not shipped, with the verified reason. Each
# points at packages.ros.org, so an exception cannot outlive its justification
# without a reviewer noticing.
KNOWN_EXCEPTIONS = {
    # rosdistro lists RHEL 10 as a rolling target, but packages.ros.org publishes
    # only ros-lyrical-* under ros2/rhel/10 (verified 2026-12-03: the repository
    # index has no ros-rolling-* entries), so there is nothing to install.
    ("rolling", "rhel", "10"): "packages.ros.org publishes no ros-rolling-* for rhel/10",
}

# Releases this installer supports beyond the official target of a distribution.
# The installer may offer more than REP-2000 targets, but every extension needs
# a reason and must appear in usage() and the tests, like Fedora 44 offering
# Lyrical although rosdistro targets only 43 (verified 2026-12-03).
INTENTIONAL_EXTENSIONS = {
    ("lyrical", "fedora", "44"): "usage and tests/source-setup.sh offer Lyrical on 44",
}


def release_platforms(path):
    """Return the (os, release) pairs of a distribution's release_platforms block."""
    inside = False
    current = None
    found = set()
    for line in path.read_text().splitlines():
        if line == "release_platforms:":
            inside = True
            continue
        if not inside:
            continue
        if line and not line.startswith(" "):
            break
        stripped = line.strip()
        if not stripped:
            continue
        if stripped.endswith(":") and not stripped.startswith("- "):
            current = stripped[:-1]
        elif stripped.startswith("- ") and current:
            found.add((current, stripped[2:].strip().strip("'\"")))
    return found


names = []
for row in distros:
    if row["status"] == "supported" and row["name"] not in names:
        names.append(row["name"])

for name in names:
    ours = set()
    for row in platforms:
        if row["status"] != "supported" or "bootstrap_key" not in row:
            continue
        if row["distro"] == name or (name == "rolling" and row.get("rolling")):
            ours.add((row["id"], row.get("codename", row["release"])))
    upstream = release_platforms(work / f"{name}.yaml")
    drifted = False
    for os_name, release in sorted(ours - upstream):
        key = (name, os_name, release)
        if key in INTENTIONAL_EXTENSIONS:
            print(f"NOTE {name} {os_name} {release} beyond official target: {INTENTIONAL_EXTENSIONS[key]}")
            continue
        print(f"STALE {name} {os_name} {release}")
        drifted = True
    for os_name, release in sorted(upstream - ours):
        key = (name, os_name, release)
        if key in KNOWN_EXCEPTIONS:
            print(f"NOTE {name} {os_name} {release} official but not shipped: {KNOWN_EXCEPTIONS[key]}")
            continue
        print(f"NEW {name} {os_name} {release}")
        drifted = True
    if not drifted:
        print(f"OK {name}")
PY

while read -r status rest; do
    case "$status" in
        OK) pass "rosdistro release_platforms for $rest match data/" ;;
        NOTE) printf '# note: rosdistro %s\n' "$rest" ;;
        STALE) fail "data/ targets a release rosdistro dropped: $rest" ;;
        NEW) fail "rosdistro added a release data/ does not target: $rest" ;;
        *) fail "unexpected report line: $status $rest" ;;
    esac
done < "$work/report.txt"

printf '# ok - %s checks\n' "$count"
