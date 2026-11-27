#!/usr/bin/env bash
# The published scripts must be exactly reproducible from the fragments in lib/.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$directory/.." && pwd)
sandbox=$(mktemp -d /tmp/get-ros2-build.XXXXXXXX)
mkdir -p "$sandbox/tmp"
export TMPDIR="$sandbox/tmp"
trap 'rm -rf -- "$sandbox"' EXIT
count=0
pass() { count=$((count+1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { printf 'not ok - %s\n' "$*" >&2; exit 1; }
# cksum is POSIX and ships on every supported OS; cmp is a GNU extension that
# RHEL base images do not provide.
same_file() { [ "$(cksum < "$1")" = "$(cksum < "$2")" ]; }

cp -R "$root/lib" "$root/build.sh" "$sandbox/"
cp "$root/install.sh" "$root/setup-source.sh" "$sandbox/"

# 1. The committed scripts match the fragments they are generated from.
if ! output=$(sh "$sandbox/build.sh" --check 2>&1); then
    printf '%s\n' "$output" >&2
    fail 'committed scripts must match lib/'
fi
printf '%s\n' "$output" | grep -q 'install.sh matches lib/' &&
    printf '%s\n' "$output" | grep -q 'setup-source.sh matches lib/'
pass 'committed scripts match the fragments in lib/'

# 2. Regeneration is byte-for-byte reproducible.
for script in install.sh setup-source.sh; do
    sha_before=$(sha256sum < "$sandbox/$script")
    sh "$sandbox/build.sh" > /dev/null
    sha_after=$(sha256sum < "$sandbox/$script")
    [ "$sha_before" = "$sha_after" ] || fail "$script changed during regeneration"
    same_file "$sandbox/$script" "$root/$script" || fail "$script differs from the committed copy"
    sh -n "$sandbox/$script"
done
pass 'regenerated scripts are byte-identical and syntactically valid'

# 3. The generated scripts keep the executable mode users rely on for ./install.sh.
sh "$sandbox/build.sh" > /dev/null
for script in install.sh setup-source.sh; do
    [ -x "$sandbox/$script" ] || fail "$script is not executable"
done
pass 'generated scripts are executable'

# 4. A stale script is rejected by --check.
printf '\n# drift\n' >> "$sandbox/install.sh"
status=0
output=$(sh "$sandbox/build.sh" --check 2>&1) || status=$?
[ "$status" -eq 1 ] || fail "--check must fail on a stale script (got $status)"
printf '%s\n' "$output" | grep -q 'does not match the fragments'
pass '--check detects a script that drifted from lib/'
cp "$root/install.sh" "$sandbox/install.sh"

# 5. A missing fragment fails cleanly and leaves the published scripts untouched.
mv "$sandbox/lib/report-platform.sh" "$sandbox/hidden.sh"
status=0
output=$(sh "$sandbox/build.sh" 2>&1) || status=$?
[ "$status" -eq 1 ] || fail "a missing fragment must fail (got $status)"
printf '%s\n' "$output" | grep -q 'Missing fragment: lib/report-platform.sh'
same_file "$sandbox/install.sh" "$root/install.sh" && same_file "$sandbox/setup-source.sh" "$root/setup-source.sh"
for leftover in "$sandbox"/tmp/get-ros2-build.*; do
    [ -e "$leftover" ] && fail 'temporary files must be removed'
done
pass 'a missing fragment fails without mutating the published scripts'
mv "$sandbox/hidden.sh" "$sandbox/lib/report-platform.sh"

# 6. Shared behaviour is reused verbatim, not duplicated per script. Editing a
# shared fragment must change both scripts; editing a script-specific fragment
# must change only its own script.
mkdir -p "$sandbox/shared"
cp -R "$root/lib" "$root/build.sh" "$root/install.sh" "$root/setup-source.sh" "$sandbox/shared/"
printf '\nsay_shared_probe() { :; }\n' >> "$sandbox/shared/lib/say-die.sh"
sh "$sandbox/shared/build.sh" > /dev/null
same_file "$sandbox/shared/install.sh" "$root/install.sh" && fail 'a shared fragment must affect install.sh'
same_file "$sandbox/shared/setup-source.sh" "$root/setup-source.sh" && fail 'a shared fragment must affect setup-source.sh'
pass 'shared fragments are reused by both scripts'

mkdir -p "$sandbox/only"
cp -R "$root/lib" "$root/build.sh" "$root/install.sh" "$root/setup-source.sh" "$sandbox/only/"
printf '\ninstall_only_probe() { :; }\n' >> "$sandbox/only/lib/diagnose.sh"
sh "$sandbox/only/build.sh" > /dev/null
same_file "$sandbox/only/install.sh" "$root/install.sh" && fail 'lib/diagnose.sh must affect install.sh'
same_file "$sandbox/only/setup-source.sh" "$root/setup-source.sh" ||
    fail 'lib/diagnose.sh must not affect setup-source.sh'
pass 'diagnostics stay scoped to the script that owns them'

# 7. Every fragment is referenced by at least one script.
for fragment in "$sandbox"/lib/*.sh; do
    name=$(basename "$fragment")
    grep -q "$name" "$sandbox/build.sh" || fail "lib/$name is not part of any generated script"
done
pass 'every fragment in lib/ is used by a generated script'

printf 'Passed %s build cases\n' "$count"
