#!/usr/bin/env bash
# data/bootstrap.toml pins the SHA-256 of every ros2-apt-source / ros2-release
# package the installers download and verify before installing it. Those hashes
# were copied by hand, and a re-tagged upstream asset or a transcription slip
# would break every fresh install with E_SIGNATURE. GitHub publishes a sha256
# digest for each release asset, so this suite compares data/bootstrap.toml
# against the upstream digests for the pinned BOOTSTRAP_VERSION and names the
# key that drifted.
#
# One unauthenticated API call per run (60/hour allowed), so a weekly schedule
# is comfortable. Needs curl and python3 3.11+ (tomllib) and network access,
# so CI runs it on the runner host like tests/rosdistro-targets.sh.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$directory/.." && pwd)
work=$(mktemp -d /tmp/get-ros2-bootstrap.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
count=0
pass() { count=$((count + 1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { printf 'not ok - %s\n' "$*" >&2; exit 1; }

if ! command -v curl >/dev/null 2>&1; then
    printf 'ok %s - bootstrap checksums (skipped: needs curl)\n' "$((count + 1))"
    exit 0
fi
if ! command -v python3 >/dev/null 2>&1 ||
    ! python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
    printf 'ok %s - bootstrap checksums (skipped: needs python3 3.11+)\n' "$((count + 1))"
    exit 0
fi

# The pinned version is the one baked into both published scripts; the release
# tags carry no v prefix, matching the download URLs in lib/pkgmgr.
version=$(sed -n 's/^BOOTSTRAP_VERSION=\([0-9][0-9.]*\)$/\1/p' \
    "$root/lib/features/globals-install.sh" "$root/lib/features/globals-source.sh" |
    sort -u)
[ "$(printf '%s\n' "$version" | grep -c .)" -eq 1 ] ||
    fail 'install.sh and setup-source.sh must pin exactly one BOOTSTRAP_VERSION'

curl --fail --silent --show-error --location --retry 3 --retry-all-errors \
    --proto '=https' --tlsv1.2 --connect-timeout 15 --max-time 120 \
    -H 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/ros-infrastructure/ros-apt-source/releases/tags/$version" \
    > "$work/release.json" || fail "unable to fetch the ros-apt-source release $version"

# A newer upstream release usually means new distribution codenames became
# available, which is a precondition for supporting a rotated target. Report it
# as a note (not a failure): the pinned version still verifies, so nothing is
# broken, but the maintainers should consider bumping BOOTSTRAP_VERSION.
curl --fail --silent --show-error --location --retry 3 --retry-all-errors \
    --proto '=https' --tlsv1.2 --connect-timeout 15 --max-time 120 \
    -H 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/ros-infrastructure/ros-apt-source/releases/latest" \
    > "$work/latest.json" || fail 'unable to fetch the latest ros-apt-source release'

# Each bootstrap key maps to the asset its download URL selects (the URL is
# assembled from the codename in lib/pkgmgr/{apt,dnf}/repository-*.sh, and the
# dnf install path uses the .el package while the Fedora source path uses .fc).
# A new bootstrap_key in data/ without a row here fails loudly below.
python3 - "$root" "$work" "$version" > "$work/report.txt" <<'PY'
import json, sys, tomllib
from pathlib import Path

root, work, version = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
with (root / "data" / "bootstrap.toml").open("rb") as handle:
    packages = {row["key"]: row["sha256"] for row in tomllib.load(handle)["package"]}

assets = {
    "ubuntu-jammy": f"ros2-apt-source_{version}.jammy_all.deb",
    "ubuntu-noble": f"ros2-apt-source_{version}.noble_all.deb",
    "ubuntu-resolute": f"ros2-apt-source_{version}.resolute_all.deb",
    "debian-bookworm": f"ros2-apt-source_{version}.bookworm_all.deb",
    "debian-trixie": f"ros2-apt-source_{version}.trixie_all.deb",
    "rhel": f"ros2-release-{version}-1.el.noarch.rpm",
    "fedora": f"ros2-release-{version}-1.fc.noarch.rpm",
}

for key in sorted(set(packages) - set(assets)):
    print(f"UNMAPPED {key}")
for key in sorted(set(assets) - set(packages)):
    print(f"MISSING {key}")

release = json.loads((work / "release.json").read_text())
digests = {a["name"]: a.get("digest") for a in release["assets"]}
for key in sorted(assets.keys() & packages.keys()):
    name = assets[key]
    digest = digests.get(name)
    if digest is None:
        print(f"ABSENT {key} {name}")
    elif digest != f"sha256:{packages[key]}":
        print(f"DRIFT {key} {name} pinned={packages[key]} upstream={digest}")
    else:
        print(f"OK {key}")

# A newer upstream release is worth a note, not a failure: the pinned version
# still verifies, but new codename assets there are a precondition for the next
# target rotation, and bumping BOOTSTRAP_VERSION is a data/bootstrap.toml edit.
latest = json.loads((work / "latest.json").read_text())["tag_name"]


def semver(text):
    return tuple(int(part) for part in text.split("."))


if semver(latest) > semver(version):
    print(f"NOTE upstream released {latest} while this repository pins {version}")
else:
    print(f"CURRENT {version}")
PY

while read -r status rest; do
    case "$status" in
        OK) pass "bootstrap checksum for $rest matches the upstream release digest" ;;
        CURRENT) pass "pinned BOOTSTRAP_VERSION $rest is the upstream latest" ;;
        NOTE) printf '# note: ros-apt-source %s\n' "$rest" ;;
        UNMAPPED) fail "data/bootstrap.toml defines $rest with no asset mapping in this suite" ;;
        MISSING) fail "data/bootstrap.toml lacks the expected bootstrap key $rest" ;;
        ABSENT) fail "upstream release $version has no asset for $rest" ;;
        DRIFT) fail "bootstrap checksum drifted from upstream: $rest" ;;
        *) fail "unexpected report line: $status $rest" ;;
    esac
done < "$work/report.txt"

printf '# ok - %s checks\n' "$count"
