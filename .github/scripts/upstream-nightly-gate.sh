#!/usr/bin/env bash
# Consult the official ROS 2 nightly builds matching a check-source matrix
# (issue #23) and emit the surviving architecture vectors for the source-build
# job.  Only a confirmed, recent FAILURE of the matching upstream job blocks
# the local build; every other outcome, including network or API errors,
# continues with a recorded reason.
#
# Authoritative upstream: build.ros2.org (Open Robotics Jenkins), family
# <Letter>ci__nightly-release_ubuntu_<series>_amd64.  Each job builds exactly
# https://github.com/ros2/ros2/raw/<distro>/ros2.repos from source (verified
# through its public repos_file_urls build parameter), the same source set the
# source builds here check out.  The ci.ros2.org devel/release jobs reject
# anonymous API access (403), so build.ros2.org is the machine-readable source.
#
# Inputs (all optional): SOURCE_BUILD_OS (default ubuntu),
# SOURCE_BUILD_OS_VERSION or UBUNTU_VERSION, SOURCE_BUILD_DISTRO (empty
# derives the stable default like run-source-build.sh),
# SOURCE_BUILD_SKIP_UPSTREAM_GATE=1 manual override (documented in
# .github/SOURCE_BUILD_CI.md), UPSTREAM_NIGHTLY_BASE Jenkins origin for tests,
# UPSTREAM_NIGHTLY_STALE_HOURS freshness threshold for a gating failure
# (default 336 = 14 days, longer than the slowest official cadence of roughly
# one build every four to six days, with margin).
#
# Gating is limited to exact matches (issue #23: never gate on an unrelated
# platform).  Official nightly jobs exist only for Ubuntu, one per
# (distribution, Ubuntu version) on amd64.  Both local architectures of an
# Ubuntu entry share that job deliberately: it compiles the identical
# ros2.repos source set, a confirmed FAILURE is architecture-independent for
# practical purposes, test-only problems surface as UNSTABLE (which never
# gates), and upstream publishes no arm64 job of its own.  Debian, Fedora,
# openSUSE, Arch Linux, and Alpine have no matching job and continue with a
# recorded note; .github/SOURCE_BUILD_CI.md documents the full policy.
#
# Outputs on GITHUB_OUTPUT: vectors (JSON matrix include entries for the
# architectures to build) and blocked (true only when none survive, letting the
# caller skip the job explicitly instead of relying on empty-matrix semantics),
# plus <arch>_gate (continue|skipped) and <arch>_reason per architecture.
# A summary section and a warning annotation per skipped architecture make each
# decision visible.  Exit status is always 0: skipping is reported through the
# outputs, never through a failure.
set -euo pipefail
out=${GITHUB_OUTPUT:-/dev/null}
summary=${GITHUB_STEP_SUMMARY:-}
os=${SOURCE_BUILD_OS:-ubuntu}
os_version=${SOURCE_BUILD_OS_VERSION:-${UBUNTU_VERSION:-}}
distro=${SOURCE_BUILD_DISTRO:-}
stale_hours=${UPSTREAM_NIGHTLY_STALE_HOURS:-336}
base=${UPSTREAM_NIGHTLY_BASE:-https://build.ros2.org}
[[ $stale_hours =~ ^[0-9]+$ ]] || stale_hours=336
override=''
[[ ${SOURCE_BUILD_SKIP_UPSTREAM_GATE:-} == 1 ]] && override='manual override: SOURCE_BUILD_SKIP_UPSTREAM_GATE=1'
# Derive the distribution the same way run-source-build.sh does when unset.
if [[ -z $distro ]]; then
    case "$os:$os_version" in
        ubuntu:22.04) distro=humble ;;
        ubuntu:24.04|debian:bookworm) distro=jazzy ;;
        ubuntu:26.04) distro=lyrical ;;
        debian:trixie|fedora:44|opensuse:tumbleweed|arch:arch|alpine:3.25) distro=rolling ;;
        fedora:43|opensuse:16.1) distro=lyrical ;;
        *) distro='' ;;
    esac
fi
# Decision state, filled by decide(), which never fails.  Both architectures
# of an Ubuntu entry consult the same official job, so the decision itself is
# architecture-independent; the loop keeps the per-architecture outputs.
gate=''
reason=''
job=''
build_url=''
result=''
number=''
completed=''
age=''
cached_job=''
cached_response=''
decide() {
    local response
    gate='continue'
    job=''
    build_url=''
    result=''
    number=''
    completed=''
    age=''
    if [[ -n $override ]]; then
        reason='manual override: SOURCE_BUILD_SKIP_UPSTREAM_GATE=1'
        return 0
    fi
    # Only Ubuntu has official nightly jobs; gating another OS on an Ubuntu
    # result would be exactly the unrelated-platform gate issue #23 forbids.
    if [[ $os != ubuntu ]]; then
        reason="no official nightly job for $os $os_version"
        return 0
    fi
    case "$distro" in
        humble) job=Hci__nightly-release_ubuntu_jammy_amd64 ;;
        jazzy) job=Jci__nightly-release_ubuntu_noble_amd64 ;;
        lyrical) job=Lci__nightly-release_ubuntu_resolute_amd64 ;;
        rolling) job=Rci__nightly-release_ubuntu_resolute_amd64 ;;
        # Kilted is not a supported target of this repository yet; a request
        # for it still maps correctly instead of falling through to another.
        kilted) job=Kci__nightly-release_ubuntu_noble_amd64 ;;
        '') reason="no official nightly job for $os $os_version"; return 0 ;;
        *) reason="no official nightly job for distribution $distro"; return 0 ;;
    esac
    if ! command -v curl >/dev/null || ! command -v jq >/dev/null; then
        reason='upstream API unavailable (curl or jq missing)'
        return 0
    fi
    # The latest completed build, never the last successful one.  Both local
    # architectures consult the same job, so one query serves the run.
    if [[ $cached_job == "$job" ]]; then
        response=$cached_response
    elif response=$(curl -gfsS --proto '=https' --connect-timeout 10 --max-time 30 \
        "$base/job/$job/lastCompletedBuild/api/json?tree=building,result,number,url,timestamp" 2>/dev/null); then
        cached_job=$job
        cached_response=$response
    else
        reason="upstream API unavailable: $job (network or HTTP error)"
        return 0
    fi
    if ! jq -e '(.building | type == "boolean") and (.number | type == "number")
        and (.url | type == "string") and (.timestamp | type == "number")' >/dev/null <<< "$response"; then
        reason="upstream API unavailable: $job (unparseable response)"
        return 0
    fi
    if [[ $(jq -r '.building' <<< "$response") == true ]]; then
        reason="only an in-progress upstream build: $(jq -r '.url' <<< "$response")"
        return 0
    fi
    # A completed build always carries a result string.
    if ! jq -e '(.result | type == "string")' >/dev/null <<< "$response"; then
        reason="upstream API unavailable: $job (unparseable response)"
        return 0
    fi
    result=$(jq -r '.result' <<< "$response")
    build_url=$(jq -r '.url' <<< "$response")
    number=$(jq -r '.number' <<< "$response")
    completed=$(date -u -d "@$(( $(jq -r '.timestamp' <<< "$response") / 1000 ))" '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || printf 'unknown')
    age=$(( ( $(date +%s) - $(jq -r '.timestamp' <<< "$response") / 1000 ) / 3600 ))
    case "$result" in
        FAILURE)
            if (( age > stale_hours )); then
                reason="build #$number failed at $completed but is older than $stale_hours hours; continuing"
            else
                gate='skipped'
                reason="build #$number failed at $completed"
            fi ;;
        SUCCESS) reason="build #$number succeeded at $completed" ;;
        UNSTABLE) reason="build #$number is unstable at $completed (test failures after a successful compile); continuing" ;;
        ABORTED|CANCELLED) reason="build #$number was aborted at $completed; not a confirmed failure; continuing" ;;
        *) reason="build #$number has unrecognised result $result; continuing" ;;
    esac
}
if [[ -n $summary ]]; then
    {
        printf '### Upstream ROS 2 nightly gate (%s %s, %s)\n\n' "$os" "$os_version" "${distro:-unknown}"
        printf '| Arch | Decision | Upstream job | Latest completed build | Reason |\n'
        printf '| --- | --- | --- | --- | --- |\n'
    } >> "$summary"
fi
entries=()
for arch in amd64 arm64; do
    decide
    if [[ $gate != skipped ]]; then
        case $arch in
            amd64) entries+=("{\"arch\":\"amd64\",\"runner\":\"ubuntu-24.04\"}") ;;
            arm64) entries+=("{\"arch\":\"arm64\",\"runner\":\"ubuntu-24.04-arm\"}") ;;
        esac
    else
        echo "::warning title=Upstream nightly gate::Skipping the $arch source build for $distro: $reason ($build_url)"
    fi
    printf '%s_gate=%s\n%s_reason=%s\n' "$arch" "$gate" "$arch" "$reason" >> "$out"
    if [[ -n $summary ]]; then
        if [[ -n $job && -n $number ]]; then
            # shellcheck disable=SC2016  # the format string is Markdown, not a shell expression.
            printf '| %s | `%s` | [%s](%s) | [#%s](%s) %s, %s (%s h ago) | %s |\n' \
                "$arch" "$gate" "$job" "$base/job/$job/" "$number" "$build_url" "$result" "$completed" "$age" "$reason" >> "$summary"
        elif [[ -n $job ]]; then
            # shellcheck disable=SC2016
            printf '| %s | `%s` | [%s](%s) | - | %s |\n' \
                "$arch" "$gate" "$job" "$base/job/$job/" "$reason" >> "$summary"
        else
            # shellcheck disable=SC2016
            printf '| %s | `%s` | - | - | %s |\n' "$arch" "$gate" "$reason" >> "$summary"
        fi
    fi
    printf 'Upstream nightly gate (%s %s, %s, %s): %s - %s\n' "$os" "$os_version" "${distro:-unknown}" "$arch" "$gate" "$reason"
done
{
    printf 'vectors=[%s]\n' "$(IFS=,; printf '%s' "${entries[*]:-}")"
    if [[ ${#entries[@]} == 0 ]]; then printf 'blocked=true\n'; else printf 'blocked=false\n'; fi
} >> "$out"
if [[ ${#entries[@]} == 0 && -n $summary ]]; then
    printf '\nAll source-build architectures are blocked by the upstream nightly gate above.\n' >> "$summary"
fi
exit 0
