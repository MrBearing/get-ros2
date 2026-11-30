#!/usr/bin/env bash
# Emits the RHEL-family CI matrix as a single-line JSON array, derived from
# data/platforms.toml, so the supported releases live in one place.
#
#   bash .github/scripts/rhel-matrix.sh <repository|published>
#
# Rocky Linux covers every supported RHEL major version; CentOS Stream follows
# RHEL 9 and newer through the same repositories. The workflow consumes the
# output as a matrix 'include' list:
#
#   matrix:
#     include: ${{ fromJSON(needs.matrix.outputs.matrix) }}
#
# Reading data/*.toml needs tomllib, so this script runs on the runner host.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$directory/../.." && pwd)
mode=${1:-}

case "$mode" in repository | published) ;; *)
    printf 'usage: rhel-matrix.sh <repository|published>\n' >&2
    exit 2
esac
if ! command -v python3 >/dev/null 2>&1 ||
    ! python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
    printf 'rhel-matrix.sh needs python3 3.11+ (tomllib)\n' >&2
    exit 1
fi

python3 - "$root" "$mode" <<'PY'
import json, sys, tomllib
from pathlib import Path

root, mode = Path(sys.argv[1]), sys.argv[2]
with (root / "data" / "platforms.toml").open("rb") as handle:
    platforms = tomllib.load(handle)["platform"]

entries = []
for row in platforms:
    if row["id"] != "rhel" or row["status"] != "supported":
        continue
    if row["mode"] not in ("install", "both"):
        continue
    n = row["release"]
    entries.append({
        "rhel": n,
        "image": "rockylinux",
        "tag_prefix": "",
        "label": f"RHEL {n}",
    })
    if int(n) >= 9:
        entries.append({
            "rhel": n,
            "image": "quay.io/centos/centos",
            "tag_prefix": "stream",
            "label": f"CentOS Stream {n}",
        })

if not entries:
    print("data/platforms.toml lists no supported RHEL release", file=sys.stderr)
    sys.exit(1)

print(json.dumps(entries, separators=(",", ":")))
PY
