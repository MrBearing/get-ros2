#!/usr/bin/env bash
# The support table lives in data/platforms.toml, and the same facts are repeated
# in README.md, index.html, the usage() text of both scripts, and the CI workflow
# inputs. This suite proves those copies still agree with data/, so adding a
# release cannot leave a document or a workflow behind.
#
# Reading data/*.toml needs tomllib, so the suite skips itself in target OS
# containers, which ship no python3. CI runs it on the runner host.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$directory/.." && pwd)
work=$(mktemp -d /tmp/get-ros2-data-consistency.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
count=0
pass() { count=$((count + 1)); printf 'ok %s - %s\n' "$count" "$*"; }
fail() { printf 'not ok - %s\n' "$*" >&2; exit 1; }
# Compares the rows a document contains with the rows data/ describes, and
# prints the diff so the report points at the row that drifted.
same_rows() {
    local documented=$1 expected=$2 reason=$3
    if ! diff -u "$expected" "$documented" > "$work/diff" 2>&1; then
        cat "$work/diff" >&2
        fail "documented rows differ from data/: $reason"
    fi
}
if ! command -v python3 >/dev/null 2>&1 ||
    ! python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
    printf 'ok %s - data consistency (skipped: needs python3 3.11+)\n' "$((count + 1))"
    exit 0
fi
# The suite compares documents against the generated tables and scripts, so those
# must exist. Generate them first: sh build.sh
for file in install.sh setup-source.sh lib/generated/platform-table.sh lib/generated/distro-table.sh; do
    [ -f "$root/$file" ] || { printf 'not ok - %s is missing. Generate the files first: sh build.sh\n' "$file" >&2; exit 1; }
done

# Derive every expectation from data/ once, as line-oriented files under $work.
python3 - "$root" "$work" <<'PY'
import sys, tomllib
from pathlib import Path

root, work = Path(sys.argv[1]), Path(sys.argv[2])


def rows(section, path):
    with (root / "data" / path).open("rb") as handle:
        return tomllib.load(handle)[section]


platforms = rows("platform", "platforms.toml")
distros = rows("distro", "distros.toml")
profiles = rows("profile", "profiles.toml")


def write(name, lines):
    (work / name).write_text("".join(f"{line}\n" for line in lines))


def supported(row):
    return row["status"] == "supported"


def distro_cap(name):
    return name.capitalize()


def arch(pkg_mgr, row_id):
    if pkg_mgr == "apt":
        return "amd64 / arm64"
    # The RHEL binary repositories publish x86_64 only (the aarch64 trees are
    # empty upstream), so the RHEL rows name a single architecture.
    if row_id == "rhel":
        return "x86_64"
    return "x86_64 / aarch64"


def pkg_mgr_upper(pkg_mgr):
    return pkg_mgr.upper()


# CentOS Stream follows RHEL 9 and newer through the same repositories.
def centos(release):
    return int(release) >= 9


def os_label(row):
    if row["id"] == "ubuntu":
        return f"Ubuntu {row['release']} LTS ({row['codename']})"
    if row["id"] == "rhel":
        n = row["release"]
        label = f"RHEL {n}, Rocky Linux {n}, AlmaLinux {n}"
        return label + (f", CentOS Stream {n}" if centos(n) else "")
    if row["id"] == "debian":
        return f"Debian {row['major']} ({row['codename']})"
    if row["id"] == "fedora":
        return f"Fedora {row['release']}"
    # openSUSE labels carry the experimental marker, so the data row is the label.
    return row["label"]


def html_label(row):
    if row["id"] == "ubuntu":
        return f"Ubuntu {row['release']} LTS"
    if row["id"] == "rhel":
        n = row["release"]
        label = f"RHEL {n} \u00b7 Rocky Linux {n} \u00b7 AlmaLinux {n}"
        return label + (f" \u00b7 CentOS Stream {n}" if centos(n) else "")
    return os_label(row)


def source_label(row):
    if row["id"] == "ubuntu":
        return f"Ubuntu {row['release']}"
    return os_label(row)


def slug(row):
    return row["release"].replace(".", "-")


def workflow_stem(row):
    if row["id"] == "ubuntu":
        return f"ubuntu-{slug(row)}"
    if row["id"] == "debian":
        return f"debian-{row['codename']}"
    if row["id"] == "fedora":
        return f"fedora-{row['release']}"
    if row["id"] == "opensuse":
        # Tumbleweed is named after the rolling distribution; Leap releases are numbered.
        release = row["release"]
        suffix = "tumbleweed" if release == "tumbleweed" else f"leap-{slug(row)}"
        return f"opensuse-{suffix}"
    if row["id"] == "arch":
        # Arch Linux is rolling-only, so its workflows carry no release suffix.
        return "arch"
    if row["id"] == "alpine":
        # Alpine Linux carries one supported release, named after the data/ id.
        return "alpine"
    if row["id"] == "freebsd":
        # FreeBSD carries one supported release, named after the data/ id.
        return "freebsd"
    return f"rhel-{row['release']}"


def badge_key(row):
    if row["id"] == "ubuntu":
        return row["release"]
    if row["id"] == "rhel":
        return f"RHEL {row['release']}"
    return os_label(row)


binary = [row for row in platforms if supported(row) and row["mode"] in ("install", "both")]
source = [row for row in platforms if supported(row) and row["mode"] in ("source", "both")]

# README "Supported environments" table.
write("readme-binary.tsv", [
    f"| {os_label(row)} | {pkg_mgr_upper(row['pkg_mgr'])} | "
    f"{distro_cap(row['distro'])} | {arch(row['pkg_mgr'], row['id'])} |"
    for row in binary
])

# index.html supported table.
write("html-binary.tsv", [
    f'<tr><th scope="row">{html_label(row)}</th>'
    f'<td><span class="distro">{distro_cap(row["distro"])}</span></td>'
    f'<td>{pkg_mgr_upper(row["pkg_mgr"])}</td><td>{arch(row["pkg_mgr"], row["id"])}</td></tr>'
    for row in binary
])

# README source-build table: one row per (platform, distribution) pair, with the
# rolling row marked as the default.
source_rows = []
source_pairs = []
for row in source:
    names = [row["distro"]] + (["rolling"] if row.get("rolling") is True else [])
    for name in names:
        source_pairs.append((row["id"], row["release"], name))
        selection = (
            "Default, or `--distro rolling`" if name == "rolling" else f"`--distro {name}`"
        )
        source_rows.append(f"| {source_label(row)} | {distro_cap(name)} | {selection} |")
write("readme-source.tsv", source_rows)
write(
    "source-pairs.tsv",
    sorted(f"{row_id}|{release}|{name}" for row_id, release, name in source_pairs),
)
# The distribution a source workflow builds when it passes no distro input:
# rolling where the release carries it, the matching LTS elsewhere.
write("source-defaults.tsv", [
    f"{row['id']}|{row['release']}|" + ("rolling" if row.get("rolling") is True else row["distro"])
    for row in source
])

# README badge table and the workflow files it links to. RHEL is badged through
# the consolidated matrix workflows, which cover every supported release.
badges = []
for row in platforms:
    if not supported(row):
        continue
    stem = workflow_stem(row)
    binary_install = row["mode"] in ("install", "both")
    if row["id"] == "rhel":
        stem = "rhel"
    badges.append(
        "\t".join([
            badge_key(row),
            f"ci-{stem}.yml",
            f"published-{stem}.yml" if binary_install else "source-only",
        ])
    )
write("badges.tsv", badges)

# The RHEL matrix .github/scripts/rhel-matrix.sh must emit: one Rocky Linux row
# per supported release, plus a CentOS Stream row for RHEL 9 and newer.
matrix = []
for row in binary:
    if row["id"] != "rhel":
        continue
    n = row["release"]
    matrix.append(f"{n}|rockylinux||RHEL {n}")
    if centos(n):
        matrix.append(f"{n}|quay.io/centos/centos|stream|CentOS Stream {n}")
write("rhel-matrix.tsv", sorted(matrix))

# CI input validation lists in the reusable check-*.yml workflows.
def release_list(rows_, key):
    return "|".join(row[key] for row in rows_)


write("ci-lists.tsv", [
    f"ubuntu\t{release_list([r for r in binary if r['id'] == 'ubuntu'], 'release')}",
    f"debian\t{release_list([r for r in source if r['id'] == 'debian'], 'codename')}",
    f"fedora\t{release_list([r for r in source if r['id'] == 'fedora'], 'release')}",
    f"opensuse\t{release_list([r for r in source if r['id'] == 'opensuse'], 'release')}",
    f"arch\t{release_list([r for r in source if r['id'] == 'arch'], 'release')}",
    f"alpine\t{release_list([r for r in source if r['id'] == 'alpine'], 'release')}",
    f"freebsd\t{release_list([r for r in source if r['id'] == 'freebsd'], 'release')}",
    f"rhel\t{release_list([r for r in binary if r['id'] == 'rhel'], 'release')}",
])

# Wrapper workflow inputs: one expected line per (file, input, value). RHEL is
# covered by the matrix workflows instead of a wrapper per release.
wrappers = []
for row in platforms:
    if not supported(row) or row["id"] == "rhel":
        continue
    stem = workflow_stem(row)
    key = {"ubuntu": "ubuntu", "debian": "debian", "fedora": "fedora", "opensuse": "opensuse", "arch": "arch", "alpine": "alpine", "freebsd": "freebsd"}[row["id"]]
    value = row["codename"] if row["id"] == "debian" else row["release"]
    wrappers.append(f"ci-{stem}.yml\t{key}\t{value}")
    if row["mode"] in ("install", "both"):
        wrappers.append(f"published-{stem}.yml\t{key}\t{value}")
write("wrappers.tsv", wrappers)

# deploy.yml starts the per-release published workflows after a release is
# deployed. Its two dispatch lists must name exactly the supported Ubuntu
# releases from data/, or a new LTS ships without post-release validation.
write("deploy-dispatch.tsv", sorted([
    f"{prefix}-{workflow_stem(row)}.yml"
    for prefix in ("published", "published-source")
    for row in platforms
    if row["id"] == "ubuntu" and supported(row)
]))

# usage() and README option text.
def distro_names(mode):
    return [row["name"] for row in distros if row["mode"] == mode and row["status"] == "supported"]


def join(names, sep):
    return sep.join(names)


def oxford(names):
    if len(names) == 1:
        return names[0]
    if len(names) == 2:
        return f"{names[0]} or {names[1]}"
    return ", ".join(names[:-1]) + f", or {names[-1]}"


install_names = distro_names("install")
source_names = distro_names("source")
# setup-windows.ps1 offers every supported distribution, install or source,
# because the pixi binary procedure covers all of them. Keep first-seen order.
windows_names = []
for row in distros:
    if row["status"] == "supported" and row["name"] not in windows_names:
        windows_names.append(row["name"])
variants = [row["variant"] for row in profiles]
write("usage-lists.tsv", [
    f"install-distro-slash\t{join(install_names, ' / ')}",
    f"source-distro-slash\t{join(source_names, ' / ')}",
    f"install-distro-oxford\t{oxford(install_names)}",
    f"source-distro-oxford\t{oxford(source_names)}",
    f"install-distro-pipe\t{join(install_names, '|')}",
    f"source-distro-pipe\t{join(source_names, '|')}",
    f"variant-slash\t{join(variants, ' / ')}",
    f"variant-pipe\t{join(variants, '|')}",
    f"windows-union\t{join(windows_names, ' ')}",
    f"windows-slash\t{join(windows_names, ' / ')}",
])

# usage() "Supported:" lines: the substrings those lines must contain.
def usage_label(row):
    if row["id"] == "ubuntu":
        return f"Ubuntu {row['release']}"
    if row["id"] == "rhel":
        n = row["release"]
        return f"RHEL {n} / Rocky Linux {n} / AlmaLinux {n}"
    return os_label(row)


def usage_rows(row, source):
    rolling = row.get("rolling") is True
    cap = distro_cap(row["distro"])
    head = row["release"] if row["id"] == "ubuntu" else usage_label(row)
    if source and rolling:
        # "Ubuntu 26.04 → Rolling (default) or Lyrical"
        return [f"{head} → Rolling\tdefault", f"or {cap}\t"]
    marker = "explicit" if source else ""
    return [f"{head} → {cap}\t{marker}"]


write("usage-install.tsv", [r for row in binary for r in usage_rows(row, False)])
write("usage-source.tsv", [r for row in source for r in usage_rows(row, True)])
write("rolling-targets.tsv", sorted(
    f"{row['id']}|{row['release']}" for row in platforms if row.get("rolling") is True
))
PY
pass "data/*.toml parses into the expected facts"

readme="$root/README.md"
html="$root/index.html"

# 1. README "Supported environments" table.
sed -n '/^| OS | Package manager | Automatically selected ROS 2 distribution | CPU |/,/^$/p' \
    "$readme" | grep '^|' | grep -v '^| --- |' | grep -v '^| OS |' > "$work/readme-binary.txt"
same_rows "$work/readme-binary.txt" "$work/readme-binary.tsv" "README supported environments"
pass "README supported environments table matches data/platforms.toml"

# 2. index.html supported table.
sed -n '/<caption>Supported environments/,/<\/tbody>/p' "$html" |
    grep '<tr><th scope="row">' | sed 's/^[[:space:]]*//' > "$work/html-binary.txt"
same_rows "$work/html-binary.txt" "$work/html-binary.tsv" "index.html supported environments"
pass "index.html supported environments table matches data/platforms.toml"

# 3. README source-build table.
sed -n '/^| OS | Source distribution | Selection |/,/^$/p' "$readme" |
    grep '^|' | grep -v '^| --- |' | grep -v '^| OS |' | sort > "$work/readme-source.txt"
sort "$work/readme-source.tsv" > "$work/readme-source.expected"
same_rows "$work/readme-source.txt" "$work/readme-source.expected" "README source-build table"
pass "README source-build table matches the derived (OS, distribution) pairs"

# 4. Every supported platform has the CI and published workflows it links to.
while IFS=$'\t' read -r key ci published; do
    [ -f "$root/.github/workflows/$ci" ] || fail "Missing workflow: $ci (badge row: $key)"
    if [ "$published" != "source-only" ]; then
        [ -f "$root/.github/workflows/$published" ] ||
            fail "Missing workflow: $published (badge row: $key)"
    fi
done < "$work/badges.tsv"
pass "every supported platform has the CI workflow it is badged with"

# 5. README badge table rows match the supported platforms.
sed -n '/^| OS | Repository CI | Published installer |/,/^$/p' "$readme" |
    grep '^|' | grep -v '^| --- |' | grep -v '^| OS |' > "$work/readme-badges.txt"
badge_count=$(wc -l < "$work/badges.tsv")
row_count=$(wc -l < "$work/readme-badges.txt")
[ "$badge_count" -eq "$row_count" ] ||
    fail "README badge table has $row_count rows, data/ has $badge_count supported platforms"
while IFS=$'\t' read -r key ci published; do
    row=$(grep "^| $key |" "$work/readme-badges.txt" || true)
    [ -n "$row" ] || fail "README badge table has no row for: $key"
    printf '%s\n' "$row" | grep -q "workflows/$ci/badge.svg" ||
        fail "README badge row '$key' does not link to $ci"
    if [ "$published" = "source-only" ]; then
        printf '%s\n' "$row" | grep -q 'Source build only' ||
            fail "README badge row '$key' must say 'Source build only'"
    else
        printf '%s\n' "$row" | grep -q "workflows/$published/badge.svg" ||
            fail "README badge row '$key' does not link to $published"
    fi
done < "$work/badges.tsv"
pass "README badge table matches the supported platforms and their workflows"

# 6. The reusable check workflows accept exactly the supported releases.
while IFS=$'\t' read -r id expected; do
    case "$id" in
        ubuntu) var=UBUNTU_VERSION ;;
        debian) var=DEBIAN_CODENAME ;;
        fedora) var=FEDORA_VERSION ;;
        opensuse) var=OPENSUSE_RELEASE ;;
        arch) var=ARCH_RELEASE ;;
        alpine) var=ALPINE_RELEASE ;;
        freebsd) var=FREEBSD_RELEASE ;;
        rhel) var=RHEL_VERSION ;;
    esac
    actual=$(grep -o "case \"\$$var\" in [^)]*)" "$root/.github/workflows/check-$id.yml" |
        sed "s/case \"\$$var\" in //; s/)//")
    [ "$actual" = "$expected" ] ||
        fail "check-$id.yml accepts '$actual', data/ says '$expected'"
done < "$work/ci-lists.tsv"
pass "check-*.yml input validation matches data/platforms.toml"

# 7. Wrapper workflows pass the inputs data/ describes.
while IFS=$'\t' read -r file key value; do
    [ -f "$root/.github/workflows/$file" ] || fail "Missing workflow: $file"
    grep -q "^\s*$key: '$value'$" "$root/.github/workflows/$file" ||
        fail "$file must pass $key: '$value'"
done < "$work/wrappers.tsv"
for file in "$root"/.github/workflows/ci-*.yml; do
    grep -q 'source: repository' "$file" ||
        fail "$(basename "$file") must check the repository installer"
done
for file in "$root"/.github/workflows/published-ubuntu-*.yml "$root"/.github/workflows/published-rhel.yml; do
    grep -q 'source: published' "$file" ||
        fail "$(basename "$file") must check the published installer"
done
# The RHEL matrix workflows drive check-rhel.yml from the generated matrix.
for file in ci-rhel.yml published-rhel.yml; do
    grep -q 'fromJSON(needs.matrix.outputs.matrix)' "$root/.github/workflows/$file" ||
        fail "$file must build its matrix from the generated output"
    grep -q 'uses: ./.github/workflows/check-rhel.yml' "$root/.github/workflows/$file" ||
        fail "$file must reuse check-rhel.yml"
done
pass "wrapper workflows pass the inputs data/platforms.toml describes"

# 7c. deploy.yml dispatches exactly the supported Ubuntu published workflows.
sed -n 's/.*for workflow in \(.*\); do$/\1/p' "$root/.github/workflows/deploy.yml" |
    tr ' ' '\n' | grep -v '^$' | sort > "$work/deploy-dispatch.txt"
same_rows "$work/deploy-dispatch.txt" "$work/deploy-dispatch.tsv" "deploy.yml dispatch lists"
pass "deploy.yml dispatches the published workflows data/platforms.toml supports"

# 7b. rhel-matrix.sh emits exactly the RHEL-family releases data/ supports.
if command -v python3 >/dev/null 2>&1 &&
    python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' >/dev/null 2>&1; then
    for mode in repository published; do
        bash "$root/.github/scripts/rhel-matrix.sh" "$mode" |
            python3 -c '
import json, sys
for entry in json.load(sys.stdin):
    print("|".join([
        entry["rhel"], entry["image"], entry["tag_prefix"], entry["label"],
    ]))
' | sort > "$work/rhel-matrix-$mode.txt"
        same_rows "$work/rhel-matrix-$mode.txt" "$work/rhel-matrix.tsv" \
            "rhel-matrix.sh $mode"
    done
    pass "rhel-matrix.sh emits the RHEL-family releases data/platforms.toml supports"
fi

# 8. Published source-build workflows target supported pairs.
pair_count=0
for file in "$root"/.github/workflows/published-source-*.yml; do
    name=$(basename "$file")
    os_id=""
    os_value=""
    for candidate in ubuntu debian fedora opensuse arch alpine; do
        line=$(grep -E "^[[:space:]]+$candidate:" "$file" | head -1 || true)
        [ -n "$line" ] || continue
        os_id=$candidate
        os_value=$(printf '%s\n' "$line" | sed "s/^[[:space:]]*$candidate: '\([^']*\)'.*/\1/")
        break
    done
    [ -n "$os_value" ] || fail "$name names no supported OS"
    distro=$(awk '/^[[:space:]]+distro:/ { print $2; exit }' "$file" | tr -d "'")
    if [ -z "$distro" ]; then
        distro=$(grep "^$os_id|$os_value|" "$work/source-defaults.tsv" | cut -d'|' -f3)
        [ -n "$distro" ] || fail "$name has no default distribution for $os_id $os_value"
    fi
    grep -qx "$os_id|$os_value|$distro" "$work/source-pairs.tsv" ||
        fail "$name targets $os_id $os_value with $distro, which data/ does not support"
    pair_count=$((pair_count + 1))
done
[ "$pair_count" -gt 0 ] || fail 'no published source-build workflows found'
while IFS='|' read -r id release distro; do
    [ "$distro" = "rolling" ] && continue
    # FreeBSD has no GitHub-hosted runner or usable container, so it ships no
    # published-source workflow at all: check-freebsd.yml runs the mock FreeBSD
    # path on an Ubuntu runner instead. Skip it in this reverse coverage check.
    [ "$id" = "freebsd" ] && continue
    matches=$(grep -lE "^[[:space:]]+(ubuntu|debian|fedora|opensuse|arch|alpine): '$release'$" \
        "$root"/.github/workflows/published-source-*.yml 2>/dev/null || true)
    [ -n "$matches" ] || fail "no published source-build workflow covers $id $release ($distro)"
done < "$work/source-pairs.tsv"
pass "published source-build workflows target supported (OS, distribution) pairs"

# 9. usage() lists the supported distributions and variants from data/.
for script in install.sh setup-source.sh; do
    [ -f "$root/$script" ] || fail "$script is missing. Generate the scripts first: sh build.sh"
done
install_list=$(sed -n 's/^  --distro NAME  *\(.*\) (default:.*/\1/p' "$root/install.sh" | head -1)
source_list=$(sed -n 's/^  --distro NAME  *\(.*\) (default:.*/\1/p' "$root/setup-source.sh" | head -1)
variant_list=$(sed -n 's/^  --variant NAME  *\(.*\) (default:.*/\1/p' "$root/install.sh" | head -1)
expected=$(sed -n 's/^install-distro-slash\t//p' "$work/usage-lists.tsv")
[ "$install_list" = "$expected" ] ||
    fail "install.sh --distro lists '$install_list', data/distros.toml says '$expected'"
expected=$(sed -n 's/^source-distro-slash\t//p' "$work/usage-lists.tsv")
[ "$source_list" = "$expected" ] ||
    fail "setup-source.sh --distro lists '$source_list', data/distros.toml says '$expected'"
expected=$(sed -n 's/^variant-slash\t//p' "$work/usage-lists.tsv")
[ "$variant_list" = "$expected" ] ||
    fail "install.sh --variant lists '$variant_list', data/profiles.toml says '$expected'"
pass "usage() option lists match data/distros.toml and data/profiles.toml"

# 10. The generated tables agree with the same source.
generated_list=$(sed -n "s/^        'install') printf '%s\\\\n' '\\(.*\\)' ;;\$/\1/p" \
    "$root/lib/generated/distro-table.sh")
expected=$(sed -n 's/^install-distro-oxford\t//p' "$work/usage-lists.tsv")
[ "$generated_list" = "$expected" ] ||
    fail "distro_list says '$generated_list', data/distros.toml says '$expected'"
generated_list=$(sed -n "s/^        'source') printf '%s\\\\n' '\\(.*\\)' ;;\$/\1/p" \
    "$root/lib/generated/distro-table.sh")
expected=$(sed -n 's/^source-distro-oxford\t//p' "$work/usage-lists.tsv")
[ "$generated_list" = "$expected" ] ||
    fail "distro_list says '$generated_list', data/distros.toml says '$expected'"
pass "the generated distro table matches data/distros.toml"

# 11. usage() "Supported:" lines name every supported platform and distribution.
sed -n '/^Supported:/,/^USAGE/p' "$root/install.sh" > "$work/usage-install-lines.txt"
sed -n '/^Supported:/,/^USAGE/p' "$root/setup-source.sh" > "$work/usage-source-lines.txt"
while IFS=$'\t' read -r needle marker; do
    line=$(grep -F -- "$needle" "$work/usage-install-lines.txt" | head -1 || true)
    [ -n "$line" ] || fail "install.sh usage() 'Supported:' omits: $needle"
    [ -z "$marker" ] || fail "install.sh usage() must not mark a default: $needle"
done < "$work/usage-install.tsv"
while IFS=$'\t' read -r needle marker; do
    line=$(grep -F -- "$needle" "$work/usage-source-lines.txt" | head -1 || true)
    [ -n "$line" ] || fail "setup-source.sh usage() 'Supported:' omits: $needle"
    if [ "$marker" = default ]; then
        printf '%s\n' "$line" | grep -qF 'Rolling (default)' ||
            fail "setup-source.sh usage() must mark Rolling as the default: $needle"
    elif [ "$marker" = explicit ]; then
        printf '%s\n' "$line" | grep -qF 'explicit' ||
            fail "setup-source.sh usage() must require an explicit selection: $needle"
    fi
done < "$work/usage-source.tsv"
pass "usage() 'Supported:' lines name every supported platform"

# 12. README option table lists the same distro and variant values.
expected=$(sed -n 's/^install-distro-pipe\t//p' "$work/usage-lists.tsv")
grep -qF -- "\`--distro ${expected//|/\\|}\`" "$readme" ||
    fail "README options table must list --distro ${expected//|/\\|}"
expected=$(sed -n 's/^variant-pipe\t//p' "$work/usage-lists.tsv")
grep -qF -- "\`--variant ${expected//|/\\|}\`" "$readme" ||
    fail "README options table must list --variant ${expected//|/\\|}"
expected=$(sed -n 's/^source-distro-pipe\t//p' "$work/usage-lists.tsv")
grep -qF -- "\`--distro $expected\`" "$readme" ||
    fail "README source section must list --distro $expected"
pass "README option tables match data/distros.toml and data/profiles.toml"

# 13. Source-only platforms are documented as source-only, and the rolling
# targets in the generated table are the releases data/ marks rolling.
for id in debian fedora opensuse arch alpine freebsd; do
    grep -qF -- "Source build only" "$readme" || fail "README must mark $id as source build only"
done
grep -qF -- "Fedora, Debian, openSUSE, Arch Linux, Alpine Linux, and FreeBSD are not supported for binary installation" "$html" ||
    fail "index.html must state that Fedora, Debian, openSUSE, Arch Linux, Alpine Linux, and FreeBSD are source-only"
grep -qF -- "is supported for [source builds](#build-ros-2-from-source)" "$readme" ||
    fail "README must point Fedora at source builds"
sed -n '/^platform_rolling_target() {/,/^}/p' "$root/lib/generated/platform-table.sh" |
    awk -F"'" '/printf/ { print $2 "|" $(NF-1) }' | sort > "$work/rolling-generated.txt"
same_rows "$work/rolling-generated.txt" "$work/rolling-targets.tsv" "rolling targets"
pass "the generated rolling targets match data/platforms.toml"

# 14. setup-windows.ps1 and the Windows e2e workflow offer exactly the
# supported distributions from data/distros.toml. The pixi binary procedure
# covers every distribution, so the union of install and source rows applies.
ps1="$root/setup-windows.ps1"
[ -f "$ps1" ] || fail "setup-windows.ps1 is missing"
windows_union=$(sed -n 's/^windows-union\t//p' "$work/usage-lists.tsv")
windows_slash=$(sed -n 's/^windows-slash\t//p' "$work/usage-lists.tsv")
# The $ is literal PowerShell text; the backslash makes BRE match it.
# shellcheck disable=SC2016
ps1_list=$(sed -n 's/^\$KnownDistros = @(\(.*\))$/\1/p' "$ps1" | tr -d "'" | sed 's/, / /g')
[ "$ps1_list" = "$windows_union" ] ||
    fail "setup-windows.ps1 offers '$ps1_list', data/distros.toml says '$windows_union'"
grep -qF -- "  -Distro NAME      $windows_slash (default: lyrical)" "$ps1" ||
    fail "setup-windows.ps1 usage must list: $windows_slash"
e2e=$(sed -n '/^        options:$/,/^$/p' "$root/.github/workflows/check-windows-e2e.yml" |
    sed -n 's/^          - //p' | tr '\n' ' ' | sed 's/ $//')
[ "$e2e" = "$windows_union" ] ||
    fail "check-windows-e2e.yml offers '$e2e', data/distros.toml says '$windows_union'"
pass "setup-windows.ps1 and the Windows e2e workflow offer the supported distributions"
printf '# ok - %s checks\n' "$count"
