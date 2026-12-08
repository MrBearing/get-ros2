#!/usr/bin/env bash
# packages.ros.org serves the binary ROS 2 repositories that install.sh wires up.
# Three upstream changes are invisible to the other guards:
#
#   1. A repository retirement: a release disappears from packages.ros.org while
#      data/platforms.toml still points users at it, turning installs into
#      E_REPOSITORY surprises. Every bootstrap_key row's index must answer 200,
#      and every binary row must still carry its advertised distribution.
#   2. The rolling exception: tests/rosdistro-targets.sh documents "packages.ros.org
#      publishes no ros-rolling-* for rhel/10" as the reason rolling is false
#      there. That justification silently expires the moment upstream seeds
#      ros-rolling-* for rhel/10, and the correct response is to flip rolling
#      to true. This suite re-reads the index and fails with that instruction
#      instead of trusting the comment forever.
#   3. The aarch64 exception: lib/bootstrap/detect-rhel.sh refuses aarch64 RHEL
#      because the rhel/<major>/aarch64 binary trees exist but carry zero
#      packages (verified 2026-12-08). That justification silently expires the
#      moment upstream populates one of those trees, and the correct response is
#      to re-admit aarch64. This suite re-reads each RHEL aarch64 primary index
#      and fails with that instruction instead of trusting the comment forever.
#
# Needs curl and python3 3.11+ (tomllib), so CI runs it on the runner host like
# the other scheduled guards. Where packages.ros.org is TLS-intercepted (the dev
# container), curl fails certificate validation and the suite skips honestly.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$directory/.." && pwd)
work=$(mktemp -d /tmp/get-ros2-repo.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
count=0
pass() { count=$((count + 1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { printf 'not ok - %s\n' "$*" >&2; exit 1; }

if ! command -v curl >/dev/null 2>&1; then
    printf 'ok %s - ROS repository liveness (skipped: needs curl)\n' "$((count + 1))"
    exit 0
fi
if ! command -v python3 >/dev/null 2>&1 ||
    ! python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
    printf 'ok %s - ROS repository liveness (skipped: needs python3 3.11+)\n' "$((count + 1))"
    exit 0
fi

# Strict TLS by default (CI). Set REPO_LIVENESS_INSECURE=1 to re-read a
# TLS-intercepted packages.ros.org in a development container; never combine it
# with a decision you trust, it only validates the suite's plumbing.
insecure=()
[ "${REPO_LIVENESS_INSECURE:-0}" = 1 ] && insecure=(-k)

# One "key url kind distro binary rolling" line per shipped repository row.
# Ubuntu and Debian share ros2/ubuntu (the Debian suites live under the ubuntu
# tree), dnf repositories are ros2/<id>/<release>/x86_64.
python3 - "$root" > "$work/rows.tsv" <<'PY'
import sys, tomllib
from pathlib import Path

root = Path(sys.argv[1])
with (root / "data" / "platforms.toml").open("rb") as handle:
    platforms = tomllib.load(handle)["platform"]
for row in platforms:
    if row["status"] != "supported" or "bootstrap_key" not in row:
        continue
    key = f"{row['id']}|{row['release']}"
    distro = row["distro"]
    binary = "yes" if row["mode"] in ("install", "both") else "no"
    rolling = "yes" if row.get("rolling") else "no"
    if row["pkg_mgr"] == "apt":
        suite = row.get("codename", row["release"])
        url = f"https://packages.ros.org/ros2/ubuntu/dists/{suite}/main/binary-amd64/Packages.gz"
        print(f"{key}\t{url}\tapt\t{distro}\t{binary}\t{rolling}")
    else:
        url = (f"https://packages.ros.org/ros2/{row['id']}/{row['release']}/x86_64/"
               "repodata/repomd.xml")
        print(f"{key}\t{url}\tdnf\t{distro}\t{binary}\t{rolling}")
PY

# Count ros-<name>- packages in the downloaded index of the current row.
probe() {
    case "$1" in
        apt) zcat "$work/index" | grep -c "^Package: ros-$2-" ;;
        dnf) zcat "$work/index" | grep -c "<name>ros-$2-" ;;
    esac
}

while IFS=$'\t' read -r key url kind distro binary rolling; do
    status=$(curl --silent --show-error --location --retry 2 --retry-all-errors \
        --proto '=https' --tlsv1.2 --connect-timeout 15 --max-time 180 \
        ${insecure[@]+"${insecure[@]}"} \
        --output "$work/index" --write-out '%{http_code}' "$url") || {
        code=$?
        if [ "$code" = 60 ] || [ "$code" = 35 ]; then
            printf 'ok %s - ROS repository liveness (skipped: TLS interception, curl exit %s)\n' \
                "$((count + 1))" "$code"
            exit 0
        fi
        fail "unable to reach $key: curl exit $code"
    }
    [ "$status" = 200 ] || fail "repository index for $key answered HTTP $status: $url"
    pass "repository alive for $key"

    # Source-build rows (Debian, Fedora) publish only ros-build/ros-dev tooling,
    # so liveness is the whole claim. Binary rows must carry their distribution.
    if [ "$binary" = yes ]; then
        if [ "$kind" = dnf ]; then
            # repomd.xml lists the primary data type and its location on separate
            # lines, so pick the href inside the data type="primary" block.
            primary=$(awk '/data type="primary"/ {inside=1}
                inside && /location href=/ {gsub(/.*location href="/, ""); gsub(/".*/, ""); print; exit}' \
                "$work/index")
            [ -n "$primary" ] || fail "no primary index listed for $key"
            curl --silent --show-error --fail --location --retry 2 --retry-all-errors \
                --proto '=https' --tlsv1.2 --connect-timeout 15 --max-time 180 \
                ${insecure[@]+"${insecure[@]}"} \
                --output "$work/index" "${url%/repodata/repomd.xml}/$primary" ||
                fail "unable to fetch the primary index for $key"
        fi
        found=$(probe "$kind" "$distro" || true)
        [ "${found:-0}" -gt 0 ] ||
            fail "$key advertises $distro but the index has no ros-$distro-* packages"
        pass "ros-$distro-* packages present in $key ($found)"
    fi

    # The rolling exception for rhel|10 (tests/rosdistro-targets.sh
    # KNOWN_EXCEPTIONS): valid only while upstream publishes no ros-rolling-*.
    # rhel|10 is a binary row, so $work/index already holds its primary index.
    if [ "$key" = "rhel|10" ]; then
        found=$(probe "$kind" rolling || true)
        if [ "${found:-0}" -gt 0 ]; then
            fail "rhel|10 now publishes $found ros-rolling-* packages: set rolling = true for rhel 10 in data/platforms.toml and drop the KNOWN_EXCEPTION in tests/rosdistro-targets.sh"
        fi
        pass "rhel|10 still publishes no ros-rolling-* (exception holds)"
    fi

    # Rolling on the newest Ubuntu appears only after each rebase, so an empty
    # resolute index is a note, not a failure (rosdistro declares the platform).
    if [ "$key" = "ubuntu|26.04" ] && [ "$rolling" = yes ]; then
        found=$(probe apt rolling || true)
        if [ "${found:-0}" = 0 ]; then
            printf '# note: ros2/ubuntu resolute has no ros-rolling-* packages yet (rolling is rebased after each release)\n'
        else
            pass "ros-rolling-* packages present in ubuntu|26.04 ($found)"
        fi
    fi
done < "$work/rows.tsv"

# The RHEL aarch64 binary trees are the reason detect_rhel refuses aarch64
# (lib/bootstrap/detect-rhel.sh): the trees exist but carry zero packages. That
# justification silently expires the moment upstream seeds an aarch64 RHEL
# repository, and the correct response is to re-admit aarch64. This block
# re-reads each supported RHEL binary row's aarch64 primary index and fails with
# that instruction instead of trusting the comment forever.
python3 - "$root" > "$work/aarch64-rows.tsv" <<'PY'
import sys, tomllib
from pathlib import Path

root = Path(sys.argv[1])
with (root / "data" / "platforms.toml").open("rb") as handle:
    platforms = tomllib.load(handle)["platform"]
for row in platforms:
    if row["status"] != "supported" or "bootstrap_key" not in row:
        continue
    if row["id"] != "rhel" or row["mode"] not in ("install", "both"):
        continue
    print(f"{row['release']}\t{row['distro']}")
PY

while IFS=$'\t' read -r major distro; do
    url="https://packages.ros.org/ros2/rhel/$major/aarch64/repodata/repomd.xml"
    status=$(curl --silent --show-error --location --retry 2 --retry-all-errors \
        --proto '=https' --tlsv1.2 --connect-timeout 15 --max-time 180 \
        ${insecure[@]+"${insecure[@]}"} \
        --output "$work/index" --write-out '%{http_code}' "$url") || {
        code=$?
        if [ "$code" = 60 ] || [ "$code" = 35 ]; then
            printf 'ok %s - ROS repository liveness (skipped: TLS interception, curl exit %s)\n' \
                "$((count + 1))" "$code"
            exit 0
        fi
        fail "unable to reach the rhel/$major aarch64 index: curl exit $code"
    }
    [ "$status" = 200 ] || fail "the rhel/$major aarch64 index answered HTTP $status: $url"
    primary=$(awk '/data type="primary"/ {inside=1}
        inside && /location href=/ {gsub(/.*location href="/, ""); gsub(/".*/, ""); print; exit}' \
        "$work/index")
    [ -n "$primary" ] || fail "no primary index listed for the rhel/$major aarch64 tree"
    curl --silent --show-error --fail --location --retry 2 --retry-all-errors \
        --proto '=https' --tlsv1.2 --connect-timeout 15 --max-time 180 \
        ${insecure[@]+"${insecure[@]}"} \
        --output "$work/index" "${url%/repodata/repomd.xml}/$primary" ||
        fail "unable to fetch the rhel/$major aarch64 primary index"
    found=$(zcat "$work/index" | grep -c '<package ' || true)
    if [ "${found:-0}" -gt 0 ]; then
        fail "rhel/$major aarch64 now publishes $found packages: re-admit aarch64 in lib/bootstrap/detect-rhel.sh, the README/index.html CPU column, and tests/data-consistency.sh arch()"
    fi
    pass "rhel/$major aarch64 tree still empty (aarch64 refusal holds)"
done < "$work/aarch64-rows.tsv"

printf '# ok - %s checks\n' "$count"
