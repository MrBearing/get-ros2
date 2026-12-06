#!/usr/bin/env bash
# Verify the upstream nightly gate (issue #23) against fixtures, never the live
# build.ros2.org service.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
sandbox=$(mktemp -d /tmp/get-ros2-nightly-gate.XXXXXXXX)
trap 'rm -r -- "$sandbox"' EXIT
mkdir -p "$sandbox/bin" "$sandbox/fixtures"
# Fake curl: serve one fixture per Jenkins job, exit 22 when the fixture is
# absent (like a dead host), so every branch runs offline.
cat > "$sandbox/bin/curl" <<'MOCK'
#!/usr/bin/env bash
url=${!#}
job=$(printf '%s' "$url" | sed -n 's|.*/job/\([^/]*\)/lastCompletedBuild.*|\1|p')
if [[ -f $TEST_NIGHTLY_DIR/$job.json ]]; then
    cat "$TEST_NIGHTLY_DIR/$job.json"
else
    exit 22
fi
MOCK
chmod +x "$sandbox/bin/curl"
export PATH="$sandbox/bin:$PATH"
export TEST_NIGHTLY_DIR=$sandbox/fixtures
jam=$(( $(date +%s) * 1000 ))
stale=$(( jam - 400 * 3600 * 1000 ))
job_humble=Hci__nightly-release_ubuntu_jammy_amd64
job_jazzy=Jci__nightly-release_ubuntu_noble_amd64
job_lyrical=Lci__nightly-release_ubuntu_resolute_amd64
job_rolling=Rci__nightly-release_ubuntu_resolute_amd64
fixture() {
    local job=$1 result=$2 stamp=$3 building=${4:-false}
    printf '{"building":%s,"result":%s,"number":42,"url":"https://build.ros2.org/job/%s/42/","timestamp":%s}' \
        "$building" \
        "$([[ $result == null ]] && printf 'null' || printf '"%s"' "$result")" \
        "$job" "$stamp" > "$sandbox/fixtures/$job.json"
}
out=$sandbox/output
summary=$sandbox/summary
run() {
    : > "$out"
    : > "$summary"
    (cd "$directory/.." && env "$@" GITHUB_OUTPUT="$out" GITHUB_STEP_SUMMARY="$summary" \
        bash .github/scripts/upstream-nightly-gate.sh) > "$sandbox/stdout" 2>&1
}
clear_fixtures() { rm -f "$sandbox/fixtures"/*.json; }
pass() { printf 'ok %s - %s\n' "$((++count))" "$*"; }
count=0
expect() {
    grep -Fxq "$1" "$out" || { cat "$out" >&2; exit 1; }
    pass "$2"
}
expect_reason() {
    grep -Fq "$1" "$out" || { cat "$out" >&2; exit 1; }
    pass "$2"
}
expect_summary() {
    grep -Fq "$1" "$summary" || { cat "$summary" >&2; exit 1; }
    pass "$2"
}
# A confirmed recent FAILURE of the matching job is the only blocking outcome.
fixture "$job_lyrical" FAILURE "$jam"
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04
expect 'amd64_gate=skipped' 'recent lyrical failure skips amd64'
expect 'arm64_gate=skipped' 'recent lyrical failure skips arm64'
expect 'blocked=true' 'a fully blocked matrix reports blocked'
expect 'vectors=[]' 'a blocked matrix emits no vectors'
# SUCCESS continues, and the report carries build identity and timing.
fixture "$job_lyrical" SUCCESS "$jam"
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04
expect 'amd64_gate=continue' 'lyrical success continues'
expect 'blocked=false' 'success keeps both architectures'
expect_summary 'SUCCESS' 'summary records the upstream result'
expect_summary '#42' 'summary links the upstream build number'
# UNSTABLE means the compile succeeded and only tests flaked.
fixture "$job_lyrical" UNSTABLE "$jam"
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04
expect 'amd64_gate=continue' 'unstable never gates'
# ABORTED builds are not confirmed failures.
fixture "$job_lyrical" ABORTED "$jam"
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04
expect 'amd64_gate=continue' 'aborted never gates'
# A failure older than the freshness threshold only notes, never gates.
fixture "$job_lyrical" FAILURE "$stale"
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04
expect 'amd64_gate=continue' 'stale failure continues'
expect_reason 'older than 336 hours' 'stale failure names the threshold'
# The threshold is tunable for tests and operations: the same 400-hour-old
# failure gates again once the accepted age grows past it.
fixture "$job_lyrical" FAILURE "$stale"
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04 UPSTREAM_NIGHTLY_STALE_HOURS=4000
expect 'blocked=true' 'a widened threshold gates again'
# An in-progress build is not a completed result (latest completed, not latest).
fixture "$job_lyrical" null "$jam" true
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04
expect 'amd64_gate=continue' 'in-progress continues'
expect_reason 'only an in-progress upstream build' 'in-progress reports the build URL'
# Unavailable upstream (network, HTTP, or garbage) always continues.
clear_fixtures
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04
expect 'amd64_gate=continue' 'unreachable upstream continues'
expect_reason 'upstream API unavailable' 'unreachable upstream names the job'
printf 'not json at all' > "$sandbox/fixtures/$job_lyrical.json"
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04
expect 'amd64_gate=continue' 'unparseable response continues'
# The manual override continues without consulting upstream at all.
clear_fixtures
fixture "$job_lyrical" FAILURE "$jam"
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04 SOURCE_BUILD_SKIP_UPSTREAM_GATE=1
expect 'amd64_gate=continue' 'manual override continues'
expect 'amd64_reason=manual override: SOURCE_BUILD_SKIP_UPSTREAM_GATE=1' \
    'override records its reason'
# Mapping is per (distribution, Ubuntu version), never an unrelated platform.
for selection in \
    "$job_humble|22.04|" \
    "$job_humble|22.04|humble" \
    "$job_jazzy|24.04|" \
    "$job_jazzy|24.04|jazzy" \
    "$job_lyrical|26.04|" \
    "$job_rolling|26.04|rolling" \
    "$job_lyrical|24.04|lyrical" \
    "$job_lyrical|22.04|lyrical" \
    "$job_jazzy|26.04|jazzy"; do
    IFS='|' read -r want version distro <<< "$selection"
    : > "$summary"
    clear_fixtures
    fixture "$want" FAILURE "$jam"
    run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION="$version" SOURCE_BUILD_DISTRO="$distro"
    expect 'blocked=true' "ubuntu $version ${distro:-stable} gates on $want"
    expect_summary "$want" "ubuntu $version ${distro:-stable} reports $want"
done
# No matching official job: other operating systems continue with a note.
for selection in 'debian bookworm' 'fedora 44' 'opensuse tumbleweed' 'arch arch' 'alpine 3.25'; do
    read -r os version <<< "$selection"
    clear_fixtures
    fixture "$job_rolling" FAILURE "$jam"
    run SOURCE_BUILD_OS="$os" SOURCE_BUILD_OS_VERSION="$version"
    expect 'blocked=false' "$os continues despite a failing rolling job"
    expect "amd64_reason=no official nightly job for $os $version" \
        "$os records the missing-job note"
done
# Unsupported or unknown inputs continue.
clear_fixtures
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04 SOURCE_BUILD_DISTRO=dashing
expect 'blocked=false' 'unknown distribution continues'
expect 'amd64_reason=no official nightly job for distribution dashing' \
    'unknown distribution names itself'
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=99.10
expect 'blocked=false' 'unsupported Ubuntu continues'
# The vectors JSON matches the previous static matrix when nothing is blocked.
fixture "$job_lyrical" SUCCESS "$jam"
run SOURCE_BUILD_OS=ubuntu SOURCE_BUILD_OS_VERSION=26.04
expect 'vectors=[{"arch":"amd64","runner":"ubuntu-24.04"},{"arch":"arm64","runner":"ubuntu-24.04-arm"}]' \
    'vectors reproduce the static matrix'
printf 'Passed %s upstream nightly gate cases\n' "$count"
