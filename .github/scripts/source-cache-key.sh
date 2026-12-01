#!/usr/bin/env bash
# Generate compatible restore prefixes from the prepared container's toolchain.
set -euo pipefail
os=${SOURCE_BUILD_OS:-ubuntu}
os_version=${SOURCE_BUILD_OS_VERSION:-${UBUNTU_VERSION:-}}
case "$os" in ubuntu|debian|fedora|opensuse|arch|alpine) ;; *) exit 2 ;; esac
if [[ $os == ubuntu ]]; then
    case ${os_version:-} in 22.04|24.04|26.04) ;; *) exit 2 ;; esac
elif [[ $os == debian ]]; then
    case ${os_version:-} in bookworm|trixie) ;; *) exit 2 ;; esac
elif [[ $os == fedora ]]; then
    case ${os_version:-} in 43|44) ;; *) exit 2 ;; esac
elif [[ $os == opensuse ]]; then
    case ${os_version:-} in tumbleweed|16.1) ;; *) exit 2 ;; esac
elif [[ $os == arch ]]; then
    case ${os_version:-} in arch) ;; *) exit 2 ;; esac
else
    case ${os_version:-} in 3.24) ;; *) exit 2 ;; esac
fi
case ${BUILD_ARCH:-} in amd64|arm64) ;; *) exit 2 ;; esac
context=${1:?Usage: source-cache-key.sh CACHE_CONTEXT}
namespace=$(sed -n 's/^namespace=//p' "$context")
source_digest=$(sed -n 's/^source=//p' "$context")
[[ $namespace =~ ^[a-f0-9]{64}$ && $source_digest =~ ^[a-f0-9]{64}$ ]] || { echo 'Invalid compiler cache context.' >&2; exit 2; }
[[ ${GITHUB_RUN_ID:-} =~ ^[0-9]+$ && ${GITHUB_RUN_ATTEMPT:-} =~ ^[0-9]+$ ]] || exit 2
prefix="compiler-v1-$os-$os_version-$BUILD_ARCH-$namespace-"
download_prefix="cargo-downloads-v1-$os-$os_version-$BUILD_ARCH-"
{
    printf 'prefix=%s\nkey=%s%s-%s-%s\n' "$prefix" "$prefix" "$source_digest" "$GITHUB_RUN_ID" "$GITHUB_RUN_ATTEMPT"
    printf 'download_prefix=%s\ndownload_key=%s%s-%s-%s\n' "$download_prefix" "$download_prefix" "$source_digest" "$GITHUB_RUN_ID" "$GITHUB_RUN_ATTEMPT"
} >> "${GITHUB_OUTPUT:?}"
