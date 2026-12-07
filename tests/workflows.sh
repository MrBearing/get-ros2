#!/usr/bin/env bash
# The CI workflows are the contract that runs every other test, yet nothing
# checked the workflows themselves: a typo in a trigger, a stale needs:
# target, a renamed script referenced only from YAML, or a duplicated cron
# could sit unnoticed until the next scheduled run. This suite parses
# .github/workflows/*.yml and pins the invariants the repository relies on,
# then proves each check fires by auditing deliberately broken fixtures.
#
# Needs python3 with PyYAML (present on runner hosts, absent from target OS
# containers), so the suite skips itself there like tests/data-consistency.sh.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$directory/.." && pwd)
work=$(mktemp -d /tmp/get-ros2-workflows.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
count=0
pass() { count=$((count + 1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { printf 'not ok - %s\n' "$*" >&2; exit 1; }

if ! command -v python3 >/dev/null 2>&1 ||
        ! python3 -c 'import yaml' >/dev/null 2>&1; then
    echo 'SKIP: python3 with PyYAML is not available; skipping workflow checks.'
    exit 0
fi

cat > "$work/audit.py" <<'PY'
"""Audit GitHub Actions workflow files against repository invariants.

Usage: audit.py <workflows-dir>
Prints one '<TAG> <file> <detail>' line per violation; exit 1 if any.

The YAML 1.1 parser turns the bare `on:` key into Python True, so trigger
lookups must check both spellings.
"""
import glob
import os
import re
import sys

import yaml


def audit(directory):
    problems = []
    # Workflow `uses: ./...` paths and run: script paths are repository-root
    # relative; the caller passes <root>/.github/workflows.
    root = os.path.abspath(os.path.join(directory, os.pardir, os.pardir))
    files = sorted(glob.glob(os.path.join(directory, "*.yml")))
    if not files:
        return [f"NO-FILES {directory}"]
    crons = {}
    called = set()
    reusable_only = []
    for path in files:
        name = os.path.relpath(path, directory)
        try:
            with open(path, encoding="utf-8") as handle:
                data = yaml.safe_load(handle)
        except yaml.YAMLError as exc:
            problems.append(f"PARSE {name} {exc}")
            continue
        if not isinstance(data, dict):
            problems.append(f"NOTMAPPING {name}")
            continue
        if not data.get("name"):
            problems.append(f"NONAME {name}")
        if data.get("permissions") != {"contents": "read"}:
            problems.append(f"PERMISSIONS {name} {data.get('permissions')!r}")
        triggers = data.get("on") or data.get(True)
        if not triggers:
            problems.append(f"NOTRIGGER {name}")
        elif isinstance(triggers, dict):
            if set(triggers) == {"workflow_call"}:
                reusable_only.append(name)
            if "schedule" in triggers:
                if "workflow_dispatch" not in triggers:
                    problems.append(f"SCHEDULE-NOT-DISPATCHABLE {name}")
                for entry in triggers.get("schedule") or []:
                    cron = entry.get("cron") if isinstance(entry, dict) else None
                    if not isinstance(cron, str) or len(cron.split()) != 5:
                        problems.append(f"CRON {name} {cron!r}")
                        continue
                    crons.setdefault(cron, []).append(name)
        jobs = data.get("jobs") or {}
        for job, body in jobs.items():
            if not re.fullmatch(r"[A-Za-z0-9_-]+", str(job)):
                problems.append(f"JOBID {name} {job!r}")
            if not isinstance(body, dict):
                continue
            # Every concrete job must cap its runtime. Jobs that call a
            # reusable workflow (`uses:`) delegate: the reusable file is
            # audited in its own right and caps each of its leaf jobs.
            if "runs-on" in body and "timeout-minutes" not in body:
                problems.append(f"TIMEOUT {name} {job}")
            reusable = body.get("uses")
            if isinstance(reusable, str) and reusable.startswith("./"):
                # lstrip() takes a character set and would eat the dot of
                # .github, so remove the exact prefix instead.
                target = os.path.join(root, reusable[len("./"):])
                if not os.path.isfile(target):
                    problems.append(f"MISSING-REUSABLE {name} {job} {reusable}")
                else:
                    called.add(os.path.basename(target))
            needs = body.get("needs")
            if isinstance(needs, str):
                needs = [needs]
            for needed in needs or []:
                if needed not in jobs:
                    problems.append(f"NEEDS {name} {job} -> {needed}")
            for step in body.get("steps") or []:
                if not isinstance(step, dict):
                    continue
                uses = step.get("uses", "")
                if isinstance(uses, str) and uses.startswith("actions/checkout@"):
                    if (step.get("with") or {}).get("persist-credentials") is not False:
                        problems.append(f"CHECKOUT-CREDENTIALS {name} {job}")
                if isinstance(uses, str) and uses and not uses.startswith("./"):
                    if not re.search(r"@v[0-9]+$", uses):
                        problems.append(f"REF {name} {job} {uses}")
                for script in re.findall(
                        r"(?:tests|\.github/scripts|tools)/[A-Za-z0-9_.-]+\.(?:sh|ps1|exp|py)\b",
                        str(step.get("run", ""))):
                    if not os.path.isfile(os.path.join(root, script)):
                        problems.append(f"MISSING-SCRIPT {name} {job} {script}")
    for cron, names in sorted(crons.items()):
        if len(names) > 1:
            problems.append(f"DUPLICATE-CRON {cron} {' '.join(names)}")
    # A workflow callable only through `uses: ./` still has to be called,
    # or nothing can ever run it.
    for name in sorted(reusable_only):
        if name not in called:
            problems.append(f"UNCALLED-REUSABLE {name}")
    return problems


if __name__ == "__main__":
    found = audit(sys.argv[1])
    for problem in found:
        print(problem)
    sys.exit(1 if found else 0)
PY

# --- The repository's own workflows ------------------------------------------

status=0
problems=$(python3 "$work/audit.py" "$root/.github/workflows" 2>&1) || status=$?
if [ "$status" -ne 0 ] && [ -z "$problems" ]; then
    fail 'the workflow audit crashed without reporting a violation'
fi
check() { # <tag> <what it protects>
    # Anchored: the tag must start a line, because CRON is a substring of
    # DUPLICATE-CRON and unanchored matching would cross-report them.
    if printf '%s\n' "$problems" | grep -Eq -- "^$1( |$)"; then
        printf '%s\n' "$problems" >&2
        fail "workflows violate $1"
    fi
    pass "$2"
}
check PARSE 'every workflow parses'
check NONAME 'every workflow has a name'
check PERMISSIONS 'every workflow pins permissions to contents: read'
check NOTRIGGER 'every workflow has a trigger'
check SCHEDULE-NOT-DISPATCHABLE 'scheduled workflows are also manually dispatchable'
check CRON 'every cron has five fields'
check DUPLICATE-CRON 'no two workflows share a cron'
check JOBID 'every job id is a plain identifier'
check TIMEOUT 'every concrete job declares timeout-minutes'
check UNCALLED-REUSABLE 'every workflow_call-only workflow is called by some workflow'
check NEEDS 'every needs: names a job in the same workflow'
check MISSING-REUSABLE 'every reusable workflow call points at a file that exists'
check MISSING-SCRIPT 'every tests/ or .github/scripts/ reference points at a file that exists'
check CHECKOUT-CREDENTIALS 'no checkout leaves the token behind'
check REF 'every external action is pinned to a major version tag'
[ -z "$problems" ] || { printf '%s\n' "$problems" >&2; fail 'unaccounted workflow violations'; }

# --- Fixtures: every check must fire ------------------------------------------
# Each case lives in its own .github/workflows directory so one violation
# cannot mask another, mirroring how the audit is invoked above.

# A compliant baseline carrying the shapes the checks must accept: a needs
# chain, a reusable call resolving against the fixture root, and a five-field
# cron paired with workflow_dispatch.
good_workflow() {
    cat <<'YAML'
name: Fixture
on:
  schedule:
    - cron: '5 4 * * 1'
  workflow_dispatch:
permissions:
  contents: read
jobs:
  first:
    runs-on: ubuntu-24.04
    timeout-minutes: 5
    steps:
      - uses: actions/checkout@v7
        with:
          persist-credentials: false
  reusable:
    needs: first
    uses: ./.github/workflows/good.yml
YAML
}

# broken <case> <sed-script> writes the mutated baseline fixture.
broken() {
    mkdir -p "$work/fix/$1/.github/workflows"
    good_workflow | sed "$2" > "$work/fix/$1/.github/workflows/good.yml"
}

expect_tag() { # <case> <tag> <description>
    local status=0 out
    out=$(python3 "$work/audit.py" "$work/fix/$1/.github/workflows" 2>&1) || status=$?
    if [ "$status" -eq 0 ]; then
        printf '%s\n' "$out" >&2
        fail "fixture $1 passes but must fail"
    fi
    if ! printf '%s\n' "$out" | grep -Eq -- "^$2( |$)"; then
        printf '%s\n' "$out" >&2
        fail "fixture $1 must report $2"
    fi
    pass "fixture: $3"
}

mkdir -p "$work/fix/good/.github/workflows"
good_workflow > "$work/fix/good/.github/workflows/good.yml"
status=0
python3 "$work/audit.py" "$work/fix/good/.github/workflows" >/dev/null || status=$?
[ "$status" -eq 0 ] || fail 'the good fixture reports violations'
pass 'fixture: a compliant workflow is accepted'

broken noname '/^name: Fixture$/d'
expect_tag noname NONAME 'a workflow without a name is reported'

broken perms 's/^  contents: read$/  contents: write/'
expect_tag perms PERMISSIONS 'write permissions are reported'

broken checkout '/persist-credentials: false/d'
expect_tag checkout CHECKOUT-CREDENTIALS 'a checkout keeping credentials is reported'

broken needs 's/^    needs: first$/    needs: ghost/'
expect_tag needs NEEDS 'a dangling needs: target is reported'

broken reusable 's|workflows/good.yml|workflows/ghost.yml|'
expect_tag reusable MISSING-REUSABLE 'a reusable call to a missing file is reported'

broken script 's|^  reusable:$|  scripted:\n    runs-on: ubuntu-24.04\n    steps:\n      - run: bash tests/does-not-exist.sh\n  reusable:|'
expect_tag script MISSING-SCRIPT 'a run: referencing a missing script is reported'

broken ref 's|actions/checkout@v7|actions/checkout|'
expect_tag ref REF 'an action without a version tag is reported'

broken timeout '/timeout-minutes: 5/d'
expect_tag timeout TIMEOUT 'a concrete job without timeout-minutes is reported'

mkdir -p "$work/fix/uncalled/.github/workflows"
cat > "$work/fix/uncalled/.github/workflows/orphan.yml" <<'YAML'
name: Callable but never used
on:
  workflow_call:
permissions:
  contents: read
jobs:
  first:
    runs-on: ubuntu-24.04
    timeout-minutes: 5
    steps:
      - run: echo never runs
YAML
expect_tag uncalled UNCALLED-REUSABLE 'a workflow_call-only workflow nothing calls is reported'

broken cron "s/'5 4 \\* \\* 1'/'5 4 * *'/"
expect_tag cron CRON 'a four-field cron is reported'

mkdir -p "$work/fix/trigger/.github/workflows"
cat > "$work/fix/trigger/.github/workflows/bad.yml" <<'YAML'
name: No trigger
on:
permissions:
  contents: read
jobs: {}
YAML
expect_tag trigger NOTRIGGER 'a workflow without a trigger is reported'

mkdir -p "$work/fix/dispatch/.github/workflows"
cat > "$work/fix/dispatch/.github/workflows/bad.yml" <<'YAML'
name: Schedule only
on:
  schedule:
    - cron: '5 4 * * 1'
permissions:
  contents: read
jobs: {}
YAML
expect_tag dispatch SCHEDULE-NOT-DISPATCHABLE 'a schedule without workflow_dispatch is reported'

# Two files sharing good.yml's cron; the baseline itself stays compliant so
# only the collision is reported.
mkdir -p "$work/fix/dupcron/.github/workflows"
good_workflow > "$work/fix/dupcron/.github/workflows/good.yml"
cat > "$work/fix/dupcron/.github/workflows/second.yml" <<'YAML'
name: Fixture two
on:
  schedule:
    - cron: '5 4 * * 1'
  workflow_dispatch:
permissions:
  contents: read
jobs: {}
YAML
expect_tag dupcron DUPLICATE-CRON 'two workflows sharing a cron are reported'

printf '%s passed\n' "$count"
