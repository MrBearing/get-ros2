#!/usr/bin/env bash
# Download, verify, and install the actionlint binary, pinned to one release
# and its published SHA-256 digest, the same trust model as the ROS 2
# repository bootstrap packages and tests/build-cache.sh's sccache install.
# GitHub publishes a 'sha256:...' digest for every release asset; the
# expected values below were read from that API for v1.7.12 and are compared
# with sha256sum --check --strict before anything is executed.
#
# Usage: .github/scripts/install-actionlint.sh [destination-directory]
# The destination defaults to /usr/local/bin (CI runners, where the script
# runs as the user with write access). Exits 2 on an unsupported arch.
set -euo pipefail

version=1.7.12
case $(uname -m) in
    x86_64)
        target=amd64
        checksum=8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8
        ;;
    aarch64)
        target=arm64
        checksum=325e971b6ba9bfa504672e29be93c24981eeb1c07576d730e9f7c8805afff0c6
        ;;
    *)
        printf 'actionlint supports only x86_64 and aarch64, not %s.\n' "$(uname -m)" >&2
        exit 2
        ;;
esac
destination=${1:-/usr/local/bin}
asset=actionlint_${version}_linux_${target}.tar.gz
temporary=$(mktemp -d)
trap 'rm -rf -- "$temporary"' EXIT
curl -fLsS --proto '=https' --proto-redir '=https' --retry 3 \
    "https://github.com/rhysd/actionlint/releases/download/v${version}/${asset}" \
    -o "$temporary/$asset"
printf '%s  %s\n' "$checksum" "$temporary/$asset" | sha256sum --check --strict >/dev/null
tar -xzf "$temporary/$asset" -C "$temporary"
install -m 755 "$temporary/actionlint" "$destination/actionlint"
"$destination/actionlint" --version
