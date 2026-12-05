#!/usr/bin/env bash
# Compatible restores cannot cross OS, architecture, or prepared toolchain namespaces.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
sandbox=$(mktemp -d /tmp/get-ros2-cache-keys.XXXXXXXX)
trap 'rm -r -- "$sandbox"' EXIT
export UBUNTU_VERSION=24.04 BUILD_ARCH=amd64 GITHUB_RUN_ID=123 GITHUB_RUN_ATTEMPT=1 GITHUB_OUTPUT=$sandbox/output
namespace=$(printf toolchain | sha256sum); namespace=${namespace%% *}
source_digest=$(printf source | sha256sum); source_digest=${source_digest%% *}
printf 'namespace=%s\nsource=%s\n' "$namespace" "$source_digest" > "$sandbox/context"
run() { : > "$GITHUB_OUTPUT"; bash "$directory/../.github/scripts/source-cache-key.sh" "$sandbox/context"; }
run
prefix=$(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT")
key=$(sed -n 's/^key=//p' "$GITHUB_OUTPUT")
count=0
pass() { count=$((count+1)); printf 'ok %s - %s\n' "$count" "$*"; }
[[ $prefix == "compiler-v1-ubuntu-24.04-amd64-$namespace-" && $key == "$prefix$source_digest-123-1" ]]
pass 'key includes prepared toolchain and source identities'
BUILD_ARCH=arm64; run; [[ $(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT") != "$prefix" ]]; pass 'architecture isolation'
BUILD_ARCH=amd64 UBUNTU_VERSION=26.04; run; [[ $(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT") != "$prefix" ]]; pass 'OS isolation'
UBUNTU_VERSION=24.04 GITHUB_RUN_ATTEMPT=2; run; [[ $(sed -n 's/^key=//p' "$GITHUB_OUTPUT") != "$key" ]]; pass 'retries can save refreshed compatible results'
SOURCE_BUILD_OS=debian SOURCE_BUILD_OS_VERSION=bookworm run
debian_prefix=$(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT")
[[ $debian_prefix == "compiler-v1-debian-bookworm-amd64-$namespace-" ]]; pass 'Debian codename scopes the compiler cache'
[[ $debian_prefix != "$prefix" ]]; pass 'Debian and Ubuntu caches never share entries'
SOURCE_BUILD_OS=debian SOURCE_BUILD_OS_VERSION=trixie run
[[ $(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT") != "$debian_prefix" ]]; pass 'Debian release isolation'
status=0
SOURCE_BUILD_OS=debian SOURCE_BUILD_OS_VERSION=bullseye run || status=$?
[[ $status == 2 && ! -s $GITHUB_OUTPUT ]]; pass 'unsupported Debian codename rejected'
unset SOURCE_BUILD_OS SOURCE_BUILD_OS_VERSION
SOURCE_BUILD_OS=fedora SOURCE_BUILD_OS_VERSION=44 run
fedora_prefix=$(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT")
[[ $fedora_prefix == "compiler-v1-fedora-44-amd64-$namespace-" ]]; pass 'Fedora release scopes the compiler cache'
[[ $fedora_prefix != "$prefix" && $fedora_prefix != "$debian_prefix" ]]; pass 'Fedora, Debian, and Ubuntu caches never share entries'
SOURCE_BUILD_OS=fedora SOURCE_BUILD_OS_VERSION=43 run
[[ $(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT") != "$fedora_prefix" ]]; pass 'Fedora release isolation'
[[ $(sed -n 's/^download_prefix=//p' "$GITHUB_OUTPUT") == "cargo-downloads-v1-fedora-43-amd64-" ]]; pass 'Fedora download cache is release-scoped'
status=0
SOURCE_BUILD_OS=fedora SOURCE_BUILD_OS_VERSION=42 run || status=$?
[[ $status == 2 && ! -s $GITHUB_OUTPUT ]]; pass 'unsupported Fedora release rejected'
unset SOURCE_BUILD_OS SOURCE_BUILD_OS_VERSION
SOURCE_BUILD_OS=opensuse SOURCE_BUILD_OS_VERSION=tumbleweed run
opensuse_prefix=$(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT")
[[ $opensuse_prefix == "compiler-v1-opensuse-tumbleweed-amd64-$namespace-" ]]; pass 'openSUSE Tumbleweed scopes the compiler cache'
[[ $opensuse_prefix != "$prefix" && $opensuse_prefix != "$debian_prefix" && $opensuse_prefix != "$fedora_prefix" ]]; pass 'openSUSE caches never share entries with other families'
SOURCE_BUILD_OS=opensuse SOURCE_BUILD_OS_VERSION=16.1 run
[[ $(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT") != "$opensuse_prefix" ]]; pass 'openSUSE release isolation'
[[ $(sed -n 's/^download_prefix=//p' "$GITHUB_OUTPUT") == "cargo-downloads-v1-opensuse-16.1-amd64-" ]]; pass 'openSUSE download cache is release-scoped'
status=0
SOURCE_BUILD_OS=opensuse SOURCE_BUILD_OS_VERSION=15.6 run || status=$?
[[ $status == 2 && ! -s $GITHUB_OUTPUT ]]; pass 'unsupported openSUSE release rejected'
unset SOURCE_BUILD_OS SOURCE_BUILD_OS_VERSION
SOURCE_BUILD_OS=arch SOURCE_BUILD_OS_VERSION=arch run
arch_prefix=$(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT")
[[ $arch_prefix == "compiler-v1-arch-arch-amd64-$namespace-" ]]; pass 'Arch Linux scopes the compiler cache'
[[ $arch_prefix != "$prefix" && $arch_prefix != "$debian_prefix" && $arch_prefix != "$fedora_prefix" && $arch_prefix != "$opensuse_prefix" ]]; pass 'Arch Linux caches never share entries with other families'
[[ $(sed -n 's/^download_prefix=//p' "$GITHUB_OUTPUT") == "cargo-downloads-v1-arch-arch-amd64-" ]]; pass 'Arch Linux download cache is family-scoped'
status=0
SOURCE_BUILD_OS=arch SOURCE_BUILD_OS_VERSION=tumbleweed run || status=$?
[[ $status == 2 && ! -s $GITHUB_OUTPUT ]]; pass 'unsupported Arch Linux release rejected'
unset SOURCE_BUILD_OS SOURCE_BUILD_OS_VERSION
SOURCE_BUILD_OS=alpine SOURCE_BUILD_OS_VERSION=3.25 run
alpine_prefix=$(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT")
[[ $alpine_prefix == "compiler-v1-alpine-3.25-amd64-$namespace-" ]]; pass 'Alpine Linux release scopes the compiler cache'
[[ $alpine_prefix != "$prefix" && $alpine_prefix != "$debian_prefix" && $alpine_prefix != "$fedora_prefix" && $alpine_prefix != "$opensuse_prefix" && $alpine_prefix != "$arch_prefix" ]]; pass 'Alpine Linux caches never share entries with other families'
[[ $(sed -n 's/^download_prefix=//p' "$GITHUB_OUTPUT") == "cargo-downloads-v1-alpine-3.25-amd64-" ]]; pass 'Alpine Linux download cache is release-scoped'
status=0
SOURCE_BUILD_OS=alpine SOURCE_BUILD_OS_VERSION=3.20 run || status=$?
[[ $status == 2 && ! -s $GITHUB_OUTPUT ]]; pass 'unsupported Alpine Linux release rejected'
unset SOURCE_BUILD_OS SOURCE_BUILD_OS_VERSION
source_new=$(printf newsource | sha256sum); source_new=${source_new%% *}
printf 'namespace=%s\nsource=%s\n' "$namespace" "$source_new" > "$sandbox/context"
run; [[ $(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT") == "$prefix" && $(sed -n 's/^key=//p' "$GITHUB_OUTPUT") != "$key" ]]; pass 'new sources permit compatible C++ restores'
printf 'namespace=%s\nsource=%s\n' "$source_new" "$source_digest" > "$sandbox/context"
run; [[ $(sed -n 's/^prefix=//p' "$GITHUB_OUTPUT") != "$prefix" ]]; pass 'changed compiler/package context invalidates compatible restore prefix'
printf 'namespace=../../other\nsource=%s\n' "$source_digest" > "$sandbox/context"
status=0; run > "$sandbox/invalid.log" 2>&1 || status=$?; [[ $status == 2 && ! -s $GITHUB_OUTPUT ]]; pass 'invalid context fails before writing cache outputs'
printf 'Passed %s cache-key cases\n' "$count"
