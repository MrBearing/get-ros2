#!/usr/bin/env bash
# Contract tests for build.sh and the scripts/ fragment layout.
# Hermetic: never writes into the repository; works on read-only checkouts.
# Single-quoted "$1" patterns and sed "$a" scripts below are intentional.
# shellcheck disable=SC2016
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$directory/.." && pwd)
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
count=0
ok() {
    count=$((count + 1))
    printf 'ok %s - %s\n' "$count" "$1"
}
fail() {
    printf 'FAIL %s\n' "$1" >&2
    exit 1
}

copy_repo() {
    local target=$1
    mkdir -p "$target"
    cp -R "$root/build.sh" "$root/scripts" "$target/"
    cp "$root/install.sh" "$root/setup-source.sh" "$target/"
    [ ! -d "$root/config" ] || cp -R "$root/config" "$target/"
}

# 1. The committed scripts match the fragments.
sh "$root/build.sh" --check || fail 'build.sh --check reports drift; run: sh build.sh'
ok 'generated output matches the committed scripts'

# 2. --check never writes into the repository.
before=$(find "$root" -path "$root/.git" -prune -o -type f -print | sort |
    xargs cksum 2>/dev/null | cksum)
sh "$root/build.sh" --check >/dev/null
after=$(find "$root" -path "$root/.git" -prune -o -type f -print | sort |
    xargs cksum 2>/dev/null | cksum)
[ "$before" = "$after" ] || fail '--check modified files inside the repository'
ok '--check leaves the repository untouched'

# 3. Generation is deterministic and independent of the current directory.
copy_repo "$sandbox/run1"
copy_repo "$sandbox/run2"
(cd / && sh "$sandbox/run1/build.sh" > /dev/null)
(cd "$sandbox/run2" && sh ./build.sh > /dev/null)
cmp -s "$sandbox/run1/install.sh" "$root/install.sh" ||
    fail 'generated install.sh differs from the committed file'
cmp -s "$sandbox/run1/setup-source.sh" "$root/setup-source.sh" ||
    fail 'generated setup-source.sh differs from the committed file'
cmp -s "$sandbox/run1/install.sh" "$sandbox/run2/install.sh" ||
    fail 'two runs produced different install.sh'
cmp -s "$sandbox/run1/setup-source.sh" "$sandbox/run2/setup-source.sh" ||
    fail 'two runs produced different setup-source.sh'
ok 'generation is deterministic and location-independent'

# 4. Generated permissions are 755 (deterministic, not umask-dependent).
perms="$(stat -c %a "$sandbox/run1/install.sh") $(stat -c %a "$sandbox/run1/setup-source.sh")"
[ "$perms" = "755 755" ] || fail "generated permissions are $perms, expected 755 755"
ok 'generated scripts are mode 755'

# 5. Drift detection fires when a fragment changes.
printf '\n# drift\n' >> "$sandbox/run1/scripts/core/matches.sh"
sh "$sandbox/run1/build.sh" --check >/dev/null 2>&1 &&
    fail '--check accepted a drifted fragment'
ok '--check fails when a fragment drifts from the committed scripts'

# 6. A missing listed fragment is reported.
copy_repo "$sandbox/run3"
rm "$sandbox/run3/scripts/core/run.sh"
sh "$sandbox/run3/build.sh" --check 2>"$sandbox/run3.err" &&
    fail '--check accepted a missing fragment'
grep -q 'fragment listed but missing' "$sandbox/run3.err" ||
    fail '--check did not name the missing fragment'
ok 'missing fragments are reported by name'

# 7. An unlisted fragment file is reported (orphan check).
copy_repo "$sandbox/run4"
printf '\n# orphan\n' > "$sandbox/run4/scripts/core/orphan.sh"
sh "$sandbox/run4/build.sh" --check 2>"$sandbox/run4.err" &&
    fail '--check accepted an orphan fragment'
grep -q 'not listed in any manifest' "$sandbox/run4.err" ||
    fail '--check did not name the orphan fragment'
ok 'orphan fragment files are reported'

# 8. Fragment hygiene: only the header of each entry point may carry a
# shebang (it becomes line 1 of the published script); no fragment may be
# bounded by blank lines; every fragment ends with a newline.
first_fragments=$(sh "$root/build.sh" --print-manifest |
    awk -F '\t' '!seen[$1]++ { print $2 }')
for fragment in $(cd "$root/scripts" && find . -type f -name '*.sh' | sed 's|^\./||' | sort); do
    case $'\n'"$first_fragments"$'\n' in
        *$'\n'"$fragment"$'\n'*)
            [ "$(head -n 1 "$root/scripts/$fragment")" = '#!/bin/sh' ] ||
                fail "header fragment lacks the shebang on line 1: $fragment"
            grep -q '^#!' < <(tail -n +2 "$root/scripts/$fragment") &&
                fail "header fragment repeats a shebang: $fragment"
            ;;
        *)
            grep -q '^#!' < <(head -n 1 "$root/scripts/$fragment") &&
                fail "fragment starts with a shebang: $fragment"
            ;;
    esac
    [ -n "$(head -n 1 "$root/scripts/$fragment")" ] ||
        fail "fragment starts with a blank line: $fragment"
    [ -n "$(tail -n 1 "$root/scripts/$fragment")" ] ||
        fail "fragment ends with a blank line: $fragment"
    [ -z "$(tail -c 1 "$root/scripts/$fragment")" ] ||
        fail "fragment has no trailing newline: $fragment"
done
ok 'fragments carry no shebangs and no surrounding blank lines'

# 9. Both entry points parse and expose --help without touching the system.
sh -n "$root/install.sh" || fail 'install.sh does not parse'
sh -n "$root/setup-source.sh" || fail 'setup-source.sh does not parse'
ok 'generated scripts parse as POSIX sh'

for script in install.sh setup-source.sh; do
    "$root/$script" --help > "$sandbox/help.out" 2> "$sandbox/help.err" ||
        fail "$script --help exited non-zero"
    grep -q 'UNOFFICIAL' "$sandbox/help.out" ||
        fail "$script --help lost the UNOFFICIAL notice"
    "$root/$script" --bogus >/dev/null 2>&1 &&
        fail "$script accepted an unknown argument"
done
ok '--help and unknown-argument handling work on both entry points'

# 10. Self-containment: the published scripts must not reference the
# repository at runtime (curl | sh contract). Strip comments first so the
# generation banner cannot satisfy the greps.
for script in install.sh setup-source.sh; do
    sed '/^[[:space:]]*#/d' "$root/$script" > "$sandbox/stripped"
    grep -Eq 'scripts/|config/|build\.sh' "$sandbox/stripped" &&
        fail "$script references the repository at runtime"
    # Allowed dot-sources: the system os-release, the installed ROS setup file
    # ($1 = /opt/ros/<distro>/setup.sh), and guidance text printed for users.
    while IFS= read -r line; do
        case "$line" in
            *'. /etc/os-release'* | *'. "$1"'* | *'. /opt/ros/'* | *'. "\$HOME/ros2_'*) ;;
            *) fail "$script dot-sources an unexpected target: $line" ;;
        esac
    done < <(grep -E '(^|[;&|(]|[[:space:]])\.[[:space:]]+"?\$?[^=)]' "$sandbox/stripped" || true)
    grep -Eq 'eval[[:space:]]+"\$\(' "$sandbox/stripped" &&
        fail "$script contains eval \"\$(...)\""
done
ok 'published scripts are self-contained (no repo paths, no eval substitution)'

# 12. Config table guards: malformed rows must abort the build by name.
copy_repo "$sandbox/config"
config_probe() {
    local label=$1 file=$2 expression=$3 expected=$4
    sed -i "$expression" "$sandbox/config/config/$file"
    if sh "$sandbox/config/build.sh" --check >/dev/null 2>"$sandbox/config.err"; then
        fail "config guard missed: $label"
    fi
    grep -q -- "$expected" "$sandbox/config.err" || {
        cat "$sandbox/config.err" >&2
        fail "config guard for $label named the wrong problem"
    }
    cp "$root/config/$file" "$sandbox/config/config/$file"
}
config_probe "single quote in a value" platforms.yaml \
    's/codename: resolute/codename: res'"'"'olite/' 'forbidden quote character'
config_probe 'duplicate release' platforms.yaml \
    '$a\      - version: "22.04"\n        distro: humble\n        codename: jammy\n        repository_config_sha256: 110b9a462d55252decb8b7c816f61c2ba0d9890ce5fb93ac504e97cae5860d76\n        status: supported' \
    'duplicate platform row: ubuntu 22.04'
config_probe 'non-hex repository configuration checksum' platforms.yaml \
    's/f31d84adf5054c7d60ded0e82c0f776a77ea33af53d08f40b9ad7c94cca55296/x31d84adf5054c7d60ded0e82c0f776a77ea33af53d08f40b9ad7c94cca55296/' \
    'repository configuration sha256 is not lowercase hex'
config_probe 'short repository configuration checksum' platforms.yaml \
    's/e70bc980395f4a3b366b9c5e7f8f9b4d63a4064fb115f6ff3bc52f7faa02ef69/e70bc98/' \
    'repository configuration sha256 is not 64 characters'
config_probe 'os entry without a releases list' platforms.yaml \
    '/^platforms:/a\  - id: notanos\n    display: NotAnOS\n    pkg_mgr: apt\n    architectures: [amd64]' \
    'every os needs a releases list'
config_probe 'unknown release status' platforms.yaml \
    's/status: supported$/status: beta/' 'status must be supported or eol'
config_probe 'unquoted release version' platforms.yaml \
    's/version: "22.04"/version: 22.04/' 'release version must be quoted'
config_probe 'shell substitution in codename' platforms.yaml \
    's/codename: resolute/codename: resolute$(id)/' \
    'platform codename has forbidden characters'
config_probe 'unquoted repository package version' repository.yaml \
    's/version: "1.3.0"/version: 1.30/' 'version must be a quoted string'
# Rename a source_tools key (the block-form "humble:" line) so a source
# distro matches zero tool entries, leaving the YAML otherwise valid.
config_probe 'distro without a tools entry' distros.yaml \
    's/^  humble:$/  humboldt:/' 'humble must match exactly one distro_tools row (found 0)'
config_probe 'distro without a skip_keys entry' distros.yaml \
    's/^  jazzy: \[/  jazzyx: [/' 'jazzy must match exactly one skip_keys row (found 0)'
# A distro matching two tool entries (an extra lyrical key next to the
# lyrical|rolling alternation) must also abort the build.
config_probe 'distro with two tool entries' distros.yaml \
    '/^  lyrical|rolling:$/i\  lyrical:\n    - python3-mypy' \
    'lyrical must match exactly one distro_tools row (found 2)'
config_probe 'duplicate os id' platforms.yaml \
    '$a\  - id: ubuntu\n    display: Ubuntu\n    pkg_mgr: apt\n    architectures: [amd64]\n    releases:\n      - version: "28.04"\n        status: eol\n        message: gone' \
    'duplicate os_row id: ubuntu'
config_probe 'supported release for a source-only distro' platforms.yaml \
    '$a\      - version: "28.04"\n        distro: rolling\n        codename: future\n        repository_config_sha256: e70bc980395f4a3b366b9c5e7f8f9b4d63a4064fb115f6ff3bc52f7faa02ef69\n        status: supported' \
    'which is not an install distro'
# A structural rename (dropping the distributions key) is caught by the
# empty-row guard.
config_probe 'missing distributions key' distros.yaml \
    's/^distributions:/distro:/' 'missing or empty distributions'
ok 'malformed YAML config aborts the build with a named reason'

copy_repo "$sandbox/architecture"
sed -i '/^      - arm64$/d' "$sandbox/architecture/config/platforms.yaml"
sh "$sandbox/architecture/build.sh" >/dev/null ||
    fail 'a single architecture was rejected'
grep -Fq 'amd64)' "$sandbox/architecture/install.sh" ||
    fail 'generated installer does not include the single architecture'
sed -i -e 's/^    architectures:$/    architectures: []/' \
    -e '/^      - amd64$/d' "$sandbox/architecture/config/platforms.yaml"
sh "$sandbox/architecture/build.sh" >/dev/null 2>"$sandbox/architecture.err" &&
    fail 'an empty architecture list was accepted'
grep -q 'arch_row needs <id> <arch>' "$sandbox/architecture.err" ||
    fail 'the empty architecture list was not identified'
ok 'single architecture is accepted and an empty list is rejected'

mkdir -p "$sandbox/old-yq"
cat > "$sandbox/old-yq/yq" <<'EOF'
#!/bin/sh
if [ "$1" = --version ]; then
    echo 'yq (https://github.com/mikefarah/yq/) version v4.53.3'
    exit 0
fi
exit 1
EOF
chmod +x "$sandbox/old-yq/yq"
PATH="$sandbox/old-yq:$PATH" sh "$root/build.sh" --check >/dev/null 2>"$sandbox/old-yq.err" &&
    fail 'yq without conditional syntax was accepted'
grep -q 'yq must support if/then/elif/else/end' "$sandbox/old-yq.err" ||
    fail 'unsupported yq syntax was not identified'
ok 'yq without required conditional syntax fails before reading config'

mkdir -p "$sandbox/failing-yq"
real_yq=$(command -v yq)
cat > "$sandbox/failing-yq/yq" <<'EOF'
#!/bin/sh
case "${2-}" in
    *'.platforms[] as $os'*)
        echo 'partial result'
        exit 1 ;;
esac
exec "$REAL_YQ" "$@"
EOF
chmod +x "$sandbox/failing-yq/yq"
PATH="$sandbox/failing-yq:$PATH" REAL_YQ="$real_yq" \
    sh "$root/build.sh" --check >/dev/null 2>"$sandbox/failing-yq.err" &&
    fail 'partial platform data from a failed yq was accepted'
grep -q 'config/platforms.yaml: cannot read platforms' "$sandbox/failing-yq.err" ||
    fail 'platform extraction failure was not identified'
ok 'failed platform extraction is rejected even with partial output'

# 12b. Package-manager seam guards: the dispatcher must stay wired.
copy_repo "$sandbox/pkgmgr"
sed -i 's/pkg_mgr: apt/pkg_mgr: dnf/' "$sandbox/pkgmgr/config/platforms.yaml"
sh "$sandbox/pkgmgr/build.sh" --check >/dev/null 2>"$sandbox/pkgmgr.err" &&
    fail 'an unknown pkg mgr in an os entry was accepted'
grep -q 'unknown pkg mgr: dnf' "$sandbox/pkgmgr.err" ||
    fail 'the pkg mgr guard named the wrong problem'
copy_repo "$sandbox/pkgmgr2"
sed -i '/^apt_enable_repository()/,/^}/d' "$sandbox/pkgmgr2/scripts/pkgmgr/apt/apt.sh"
sh "$sandbox/pkgmgr2/build.sh" --check >/dev/null 2>"$sandbox/pkgmgr2.err" &&
    fail 'an adapter missing apt_enable_repository() was accepted'
grep -q 'missing apt_enable_repository()' "$sandbox/pkgmgr2.err" ||
    fail 'the adapter completeness guard named the wrong problem'
copy_repo "$sandbox/pkgmgr3"
sed -i '/^apt_setup_repository()/,/^}/d' \
    "$sandbox/pkgmgr3/scripts/pkgmgr/apt/repository-install.sh" \
    "$sandbox/pkgmgr3/scripts/pkgmgr/apt/repository-source.sh"
sh "$sandbox/pkgmgr3/build.sh" --check >/dev/null 2>"$sandbox/pkgmgr3.err" &&
    fail 'a pkg mgr without apt_setup_repository() was accepted'
grep -q 'never defines apt_setup_repository' "$sandbox/pkgmgr3.err" ||
    fail 'the repository configuration guard named the wrong problem'
copy_repo "$sandbox/pkgmgr4"
sed -i '/#@pkg_mgr_case@/d' "$sandbox/pkgmgr4/scripts/bootstrap/detect-platform-install.sh"
sh "$sandbox/pkgmgr4/build.sh" --check >/dev/null 2>"$sandbox/pkgmgr4.err" &&
    fail 'a detect fragment without the pkg_mgr_case marker was accepted'
grep -q 'missing the #@pkg_mgr_case@ marker' "$sandbox/pkgmgr4.err" ||
    fail 'the detection wiring guard named the wrong problem'
copy_repo "$sandbox/pkgmgr5"
sed -i '/^apt_setup_repository()/,/^}/d' \
    "$sandbox/pkgmgr5/scripts/pkgmgr/apt/repository-source.sh"
sh "$sandbox/pkgmgr5/build.sh" --check >/dev/null 2>"$sandbox/pkgmgr5.err" &&
    fail 'a target without its own apt_setup_repository() was accepted'
grep -q 'in a source fragment' "$sandbox/pkgmgr5.err" ||
    fail 'the per-target repository guard named the wrong problem'
for target in install source; do
    copy_repo "$sandbox/missing-adapter-$target"
    if [ "$target" = install ]; then other=source; else other=install; fi
    sed -i "/path: pkgmgr\/apt\/apt.sh/{n;s/\[install, source\]/[$other]/;}" \
        "$sandbox/missing-adapter-$target/config/manifest.yaml"
    sh "$sandbox/missing-adapter-$target/build.sh" --check >/dev/null 2>"$sandbox/missing-adapter.err" &&
        fail "a missing $target adapter was accepted"
    grep -q "missing from $target fragments" "$sandbox/missing-adapter.err" ||
        fail "the missing $target adapter was not identified"
done
ok 'the pkg_* dispatch seam refuses unknown managers and missing adapters'

# 13. A fragment may not be listed more than once.
copy_repo "$sandbox/duplicate"
printf '  - path: core/output.sh\n    targets: [install]\n' \
    >> "$sandbox/duplicate/config/manifest.yaml"
sh "$sandbox/duplicate/build.sh" --check 2>"$sandbox/duplicate.err" &&
    fail '--check accepted a duplicate fragment component'
grep -q 'fragment listed more than once: scripts/core/output.sh' "$sandbox/duplicate.err" ||
    fail '--check did not identify the duplicate fragment component'
ok 'duplicate fragment components are rejected'

# 13b. Each entry point must start with its own header.
copy_repo "$sandbox/header"
sed -i '/path: core\/header-install.sh/,+1d' "$sandbox/header/config/manifest.yaml"
sed -i '/path: core\/output.sh/{n;s|$|\n  - path: core/header-install.sh\n    targets: [install]|}' \
    "$sandbox/header/config/manifest.yaml"
sh "$sandbox/header/build.sh" --check 2>"$sandbox/header.err" &&
    fail '--check accepted a manifest whose first fragment is not the header'
grep -q 'first install fragment must be core/header-install.sh' "$sandbox/header.err" ||
    fail '--check did not report the misplaced header'
ok 'the entry-point header must be the first fragment'

# 14. Rolling source setup remains pinned to Ubuntu 26.04.
copy_repo "$sandbox/rolling"
sh "$sandbox/rolling/build.sh" > /dev/null
grep -Fq '[ "$VERSION_ID" = 26.04 ]' "$sandbox/rolling/setup-source.sh" ||
    fail 'the Rolling runtime check did not use Ubuntu 26.04'
grep -Fq 'Ubuntu 26.04 → Rolling (default) or Lyrical' "$sandbox/rolling/setup-source.sh" ||
    fail 'the Rolling help did not list the supported 26.04 distributions'
ok 'Rolling source setup stays pinned to Ubuntu 26.04'

printf 'Passed %s build script checks\n' "$count"
