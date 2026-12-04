#!/usr/bin/env python3
"""Turn the human-edited data/*.toml tables into the shell tables the installers embed.

This generator runs on a developer machine and on the CI runner, never inside a
target OS container: the published install.sh and setup-source.sh are
self-contained, so the target OSes only ever run the generated shell code. That
is what makes a real parser affordable here, and why build.sh keeps the
container-side --check gate free of any interpreter requirement.

Usage:
  python3 tools/generate_tables.py            write lib/generated/*.sh
  python3 tools/generate_tables.py --check    fail if a committed table is stale
  python3 tools/generate_tables.py --outdir D write the tables into D
"""

from __future__ import annotations

import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
GEN_DIR = ROOT / "lib" / "generated"

# The generated tables are shell case statements. A single quote or a pipe in a
# data value would break that syntax, so the data files must not contain them.
FORBIDDEN = ("'", "|")

PLATFORM_KEYS = (
    "id",
    "release",
    "match",
    "major",
    "codename",
    "pkg_mgr",
    "mode",
    "distro",
    "rolling",
    "bootstrap_key",
    "label",
    "status",
    "message",
)
PLATFORM_REQUIRED = (
    "id",
    "release",
    "match",
    "pkg_mgr",
    "mode",
    "label",
    "status",
)
PLATFORM_MATCH_MODES = ("release", "codename", "id", "prefix")
PLATFORM_STATUSES = ("supported", "eol")
PLATFORM_MODES = ("install", "source", "both")
PLATFORM_PKG_MGRS = ("apt", "dnf", "zypper", "pacman", "apk", "pkg")
# A pkg_mgr whose distribution has no official ROS 2 repository package at all has
# nothing to verify, so its rows carry no bootstrap_key. openSUSE, Arch Linux,
# Alpine Linux, and FreeBSD are source-only everywhere, and their development tools
# come from the distribution plus PyPI.
NO_REPOSITORY_PKG_MGRS = ("zypper", "pacman", "apk", "pkg")


class DataError(Exception):
    """A data file is malformed. Reported with the file name and a precise reason."""


def load(path: Path, section: str) -> list[dict]:
    if not path.is_file():
        raise DataError(f"Missing data file: {path.relative_to(ROOT)}")
    with path.open("rb") as handle:
        try:
            doc = tomllib.load(handle)
        except tomllib.TOMLDecodeError as exc:
            raise DataError(f"{path.relative_to(ROOT)}: invalid TOML: {exc}") from exc
    rows = doc.get(section)
    if not isinstance(rows, list) or not rows:
        raise DataError(f"{path.relative_to(ROOT)}: expected at least one [[{section}]] entry")
    return rows


def check_value(path: Path, where: str, key: str, value: str) -> None:
    if not isinstance(value, str):
        raise DataError(f"{path.relative_to(ROOT)}: {where}: {key} must be a string")
    for char in FORBIDDEN:
        if char in value:
            raise DataError(
                f"{path.relative_to(ROOT)}: {where}: {key} contains {char!r}, "
                "which is shell syntax in the generated tables"
            )


def check_package(path: Path, where: str, key: str, value: str) -> None:
    """Package names reach the installer through word splitting and the {distro}
    substitution, so they must be a single word with no placeholder other than
    {distro}; a typo there would install a package that does not exist."""
    check_value(path, where, key, value)
    if any(char.isspace() for char in value):
        raise DataError(
            f"{path.relative_to(ROOT)}: {where}: {key} '{value}' contains whitespace, "
            "which the installer would split into separate packages"
        )
    stripped = value.replace("{distro}", "")
    if "{" in stripped or "}" in stripped:
        raise DataError(
            f"{path.relative_to(ROOT)}: {where}: {key} '{value}' uses a placeholder "
            "other than {distro}"
        )


def require_keys(path: Path, where: str, row: dict, keys: tuple[str, ...]) -> None:
    for key in keys:
        if key not in row:
            raise DataError(f"{path.relative_to(ROOT)}: {where}: missing required key '{key}'")


def reject_unknown_keys(path: Path, where: str, row: dict, allowed: tuple[str, ...]) -> None:
    for key in sorted(set(row) - set(allowed)):
        raise DataError(f"{path.relative_to(ROOT)}: {where}: unknown key '{key}'")


def field(row: dict, key: str) -> str:
    """Render one platform value. Absent values become '-' so the generated
    field list keeps every position, and POSIX field splitting cannot collapse
    an empty value."""
    value = row.get(key)
    if value is None:
        return "-"
    if isinstance(value, bool):
        return "1" if value else "0"
    return str(value)


def platform_row(row: dict) -> str:
    return "|".join(field(row, key) for key in PLATFORM_KEYS)


def validate_platforms(path: Path, rows: list[dict]) -> None:
    seen: set[str] = set()
    for index, row in enumerate(rows, start=1):
        where = f"[[platform]] #{index}"
        require_keys(path, where, row, PLATFORM_REQUIRED)
        reject_unknown_keys(path, where, row, PLATFORM_KEYS)
        for key in row:
            if key != "rolling":
                check_value(path, where, key, row[key])
        for key, allowed in (
            ("match", PLATFORM_MATCH_MODES),
            ("pkg_mgr", PLATFORM_PKG_MGRS),
            ("mode", PLATFORM_MODES),
            ("status", PLATFORM_STATUSES),
        ):
            if row[key] not in allowed:
                raise DataError(
                    f"{path.relative_to(ROOT)}: {where}: {key} must be one of "
                    f"{', '.join(allowed)} (got: {row[key]})"
                )
        if not isinstance(row.get("rolling", False), bool):
            raise DataError(f"{path.relative_to(ROOT)}: {where}: rolling must be a boolean")
        if row["status"] == "supported":
            required = ["distro", "rolling"]
            if row["pkg_mgr"] not in NO_REPOSITORY_PKG_MGRS:
                required.append("bootstrap_key")
            for key in required:
                if key not in row:
                    raise DataError(f"{path.relative_to(ROOT)}: {where}: supported rows need '{key}'")
            if row["pkg_mgr"] in NO_REPOSITORY_PKG_MGRS and "bootstrap_key" in row:
                raise DataError(
                    f"{path.relative_to(ROOT)}: {where}: {row['pkg_mgr']} targets have no "
                    "official ROS 2 repository package, so the row must not set 'bootstrap_key'"
                )
        else:
            for key in ("message",):
                if key not in row:
                    raise DataError(f"{path.relative_to(ROOT)}: {where}: {row['status']} rows need '{key}'")
        key = f"{row['id']}|{row['release']}"
        if key in seen:
            raise DataError(f"{path.relative_to(ROOT)}: {where}: duplicate platform {key}")
        seen.add(key)


def validate_distros(path: Path, rows: list[dict]) -> None:
    seen: set[str] = set()
    for index, row in enumerate(rows, start=1):
        where = f"[[distro]] #{index}"
        require_keys(path, where, row, ("name", "mode", "status"))
        reject_unknown_keys(path, where, row, ("name", "mode", "status"))
        for key in ("name", "mode", "status"):
            check_value(path, where, key, row[key])
        if row["mode"] not in ("install", "source"):
            raise DataError(f"{path.relative_to(ROOT)}: {where}: mode must be install or source")
        if row["status"] not in PLATFORM_STATUSES:
            raise DataError(f"{path.relative_to(ROOT)}: {where}: status must be supported or eol")
        key = f"{row['mode']}|{row['name']}"
        if key in seen:
            raise DataError(f"{path.relative_to(ROOT)}: {where}: duplicate distro {key}")
        seen.add(key)


def validate_bootstrap(path: Path, rows: list[dict], platforms: list[dict]) -> None:
    seen: set[str] = set()
    for index, row in enumerate(rows, start=1):
        where = f"[[package]] #{index}"
        require_keys(path, where, row, ("key", "sha256"))
        reject_unknown_keys(path, where, row, ("key", "sha256", "note"))
        for key in ("key", "sha256", "note"):
            if key in row:
                check_value(path, where, key, row[key])
        sha = row["sha256"]
        if len(sha) != 64 or any(char not in "0123456789abcdef" for char in sha):
            raise DataError(f"{path.relative_to(ROOT)}: {where}: sha256 must be 64 lowercase hex digits")
        if row["key"] in seen:
            raise DataError(f"{path.relative_to(ROOT)}: {where}: duplicate key {row['key']}")
        seen.add(row["key"])
    for row in platforms:
        key = row.get("bootstrap_key")
        if key and key not in seen:
            raise DataError(
                f"{path.relative_to(ROOT)}: [[platform]] {row.get('id')}|{row.get('release')} "
                f"references bootstrap key '{key}', which data/bootstrap.toml does not define"
            )


def var_name(key: str) -> str:
    return "BOOTSTRAP_SHA256_" + "".join(c.upper() if c.isalnum() else "_" for c in key)


def validate_packages(path: Path, section: str, row: dict, where: str) -> None:
    require_keys(path, where, row, ("apt_packages", "dnf_packages"))
    allowed = ("apt_packages", "dnf_packages", "note", "variant")
    if section == "dev_tools":
        allowed += ("dnf_provides",)
    reject_unknown_keys(path, where, row, allowed)
    for key in ("apt_packages", "dnf_packages", "dnf_provides"):
        if key not in row:
            continue
        value = row[key]
        if not isinstance(value, list) or not value:
            raise DataError(f"{path.relative_to(ROOT)}: {where}: {key} must be a non-empty array")
        for item in value:
            check_package(path, where, key, item)
    if "note" in row:
        check_value(path, where, "note", row["note"])


def validate_profiles(path: Path, rows: list[dict]) -> None:
    seen: set[str] = set()
    for index, row in enumerate(rows, start=1):
        where = f"[[profile]] #{index}"
        require_keys(path, where, row, ("variant",))
        check_value(path, where, "variant", row["variant"])
        validate_packages(path, "profile", row, where)
        if row["variant"] in seen:
            raise DataError(f"{path.relative_to(ROOT)}: {where}: duplicate variant {row['variant']}")
        seen.add(row["variant"])


def validate_dev_tools(path: Path, rows: list[dict]) -> None:
    if len(rows) != 1:
        raise DataError(
            f"{path.relative_to(ROOT)}: expected exactly one [[dev_tools]] entry (got {len(rows)})"
        )
    validate_packages(path, "dev_tools", rows[0], "[[dev_tools]]")
    for key in ("apt_packages", "dnf_packages"):
        for item in rows[0][key]:
            if "{distro}" in item:
                raise DataError(
                    f"{path.relative_to(ROOT)}: [[dev_tools]]: {key} must not contain "
                    "'{distro}', dev tools packages are distribution independent"
                )


def join_list(names: list[str]) -> str:
    """Oxford-comma join: 'a', 'a or b', 'a, b, or c'."""
    if len(names) == 1:
        return names[0]
    if len(names) == 2:
        return f"{names[0]} or {names[1]}"
    return ", ".join(names[:-1]) + f", or {names[-1]}"


def arm(pattern: str, body: str) -> str:
    return f"        '{pattern}') printf '%s\\n' '{body}' ;;"


def platform_table(platforms: list[dict]) -> str:
    lines = [
        "# Generated by build.sh from data/platforms.toml. Do not edit by hand.",
        "# Regenerate with: sh build.sh",
        "#",
        "# Rows are \"|\"-separated and ordered exactly like the keys of a [[platform]] entry:",
        "#   1 id  2 release  3 match  4 major  5 codename  6 pkg_mgr  7 mode",
        "#   8 distro  9 rolling  10 bootstrap_key  11 label  12 status  13 message",
        "platform_row() {",
        '    case "$1|$2" in',
    ]
    for row in platforms:
        lines.append(arm(f"{row['id']}|{row['release']}", platform_row(row)))
    lines += [
        "        *) return 1 ;;",
        "    esac",
        "}",
        "",
        "# platform_field <row> <index> prints one field of a platform_row result.",
        "platform_field() {",
        "    _pf_row=$1",
        "    _pf_index=$2",
        "    _pf_ifs=$IFS",
        "    IFS='|'",
        "    # shellcheck disable=SC2086  # the row is split on the \"|\" separator on purpose.",
        "    set -- $_pf_row",
        "    IFS=$_pf_ifs",
        "    while [ \"$_pf_index\" -gt 1 ]; do",
        "        shift",
        "        _pf_index=$((_pf_index - 1))",
        "    done",
        "    printf '%s\\n' \"$1\"",
        "}",
        "",
        "# platform_rolling_target <id> prints the release that carries ROS 2 rolling for",
        "# that distribution, matched the same way as the platform_row key.",
        "platform_rolling_target() {",
        '    case "$1" in',
    ]
    for row in platforms:
        if row.get("rolling") is True:
            lines.append(arm(row["id"], row["release"]))
    lines += [
        "        *) return 1 ;;",
        "    esac",
        "}",
        "",
        "# platform_row_codename <id> <codename> prints the row for a codename-matched",
        "# platform, or fails. Debian reports a codename instead of a release number.",
        "platform_row_codename() {",
        '    case "$1|$2" in',
    ]
    for row in platforms:
        if row["match"] == "codename":
            lines.append(arm(f"{row['id']}|{row['codename']}", platform_row(row)))
    lines += ["    esac", "}"]
    return "\n".join(lines) + "\n"


def bootstrap_table(packages: list[dict]) -> str:
    lines = [
        "# Generated by build.sh from data/bootstrap.toml. Do not edit by hand.",
        "# Regenerate with: sh build.sh",
    ]
    for row in packages:
        lines.append(f"{var_name(row['key'])}={row['sha256']}")
    lines.append("bootstrap_sha() {")
    lines.append('    case "$1" in')
    for row in packages:
        # The value is expanded by the shell, so it is not quoted as a literal.
        lines.append(f"        '{row['key']}') printf '%s\\n' \"${var_name(row['key'])}\" ;;")
    lines += ["    esac", "}"]
    return "\n".join(lines) + "\n"


def distro_table(distros: list[dict]) -> str:
    lines = [
        "# Generated by build.sh from data/distros.toml. Do not edit by hand.",
        "# Regenerate with: sh build.sh",
        "distro_allowed() {",
        '    case "$1|$2" in',
    ]
    for row in distros:
        lines.append(f"        '{row['mode']}|{row['name']}') return 0 ;;")
    lines += ["    esac", "    return 1", "}", "distro_list() {", '    case "$1" in']
    for mode in ("install", "source"):
        names = [row["name"] for row in distros if row["mode"] == mode]
        lines.append(arm(mode, join_list(names)))
    lines += ["    esac", "}"]
    return "\n".join(lines) + "\n"


def profile_table(profiles: list[dict], dev_tools: list[dict]) -> str:
    tools = dev_tools[0]
    lines = [
        "# Generated by build.sh from data/profiles.toml. Do not edit by hand.",
        "# Regenerate with: sh build.sh",
        "#",
        "# Package sets are printed one package per line, so a caller can append them",
        "# to its positional parameters without word splitting. {distro} is replaced",
        "# by the selected ROS 2 distribution.",
        "# profile_sub <name> <distro> replaces the {distro} placeholder.",
        "profile_sub() {",
        '    printf \'%s\\n\' "$1" | sed "s/{distro}/$2/g"',
        "}",
        "",
        "# profile_packages <variant> <pkg_mgr> <distro> prints the profile package set.",
        "profile_packages() {",
        '    case "$1|$2" in',
    ]
    for row in profiles:
        for mgr, key in (("apt", "apt_packages"), ("dnf", "dnf_packages")):
            for package in row[key]:
                lines.append(
                    f"        '{row['variant']}|{mgr}') profile_sub '{package}' \"$3\" ;;"
                )
    lines += ["        *) return 1 ;;", "    esac", "}", ""]
    lines += [
        "# variant_allowed <variant> succeeds when --variant accepts the value.",
        "variant_allowed() {",
        '    case "$1" in',
    ]
    for row in profiles:
        lines.append(f"        '{row['variant']}') return 0 ;;")
    lines += ["    esac", "    return 1", "}", ""]
    lines += [
        "# variant_list prints the accepted --variant values.",
        "variant_list() {",
        f"    printf '%s\\n' '{join_list([row['variant'] for row in profiles])}'",
        "}",
        "",
        "# dev_tools_packages <pkg_mgr> prints the set --with-dev-tools adds.",
        "dev_tools_packages() {",
        '    case "$1" in',
    ]
    for mgr, key in (("apt", "apt_packages"), ("dnf", "dnf_packages")):
        args = " ".join(f"'{package}'" for package in tools[key])
        lines.append(f"        '{mgr}') printf '%s\\n' {args} ;;")
    lines += ["    esac", "}"]
    if "dnf_provides" in tools:
        lines += [
            "",
            "# dev_tools_provides <pkg_mgr> prints the packages a dev tools metapackage",
            "# provides, for the repository precheck.",
            "dev_tools_provides() {",
            '    case "$1" in',
        ]
        args = " ".join(f"'{package}'" for package in tools["dnf_provides"])
        lines.append(f"        'dnf') printf '%s\\n' {args} ;;")
        lines += ["    esac", "}"]
    return "\n".join(lines) + "\n"


def read_all() -> tuple[list[dict], list[dict], list[dict], list[dict], list[dict]]:
    platforms_path = DATA_DIR / "platforms.toml"
    distros_path = DATA_DIR / "distros.toml"
    bootstrap_path = DATA_DIR / "bootstrap.toml"
    profiles_path = DATA_DIR / "profiles.toml"
    platforms = load(platforms_path, "platform")
    distros = load(distros_path, "distro")
    packages = load(bootstrap_path, "package")
    profiles = load(profiles_path, "profile")
    dev_tools = load(profiles_path, "dev_tools")
    validate_platforms(platforms_path, platforms)
    validate_distros(distros_path, distros)
    validate_bootstrap(bootstrap_path, packages, platforms)
    validate_profiles(profiles_path, profiles)
    validate_dev_tools(profiles_path, dev_tools)
    return platforms, distros, packages, profiles, dev_tools


TABLES = {
    "platform-table.sh": "platform_table",
    "bootstrap-table.sh": "bootstrap_table",
    "distro-table.sh": "distro_table",
    "profile-table.sh": "profile_table",
}


def main(argv: list[str]) -> int:
    check = False
    outdir = GEN_DIR
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg == "--check":
            check = True
        elif arg == "--outdir":
            if not args:
                print("[generate_tables] ERROR E_ARGUMENT: --outdir needs a directory", file=sys.stderr)
                return 2
            outdir = Path(args.pop(0))
        else:
            print(f"[generate_tables] ERROR E_ARGUMENT: Unknown argument: {arg}", file=sys.stderr)
            return 2

    try:
        platforms, distros, packages, profiles, dev_tools = read_all()
    except DataError as exc:
        print(f"[generate_tables] ERROR E_DATA: {exc}", file=sys.stderr)
        return 1

    rendered = {
        "platform-table.sh": platform_table(platforms),
        "bootstrap-table.sh": bootstrap_table(packages),
        "distro-table.sh": distro_table(distros),
        "profile-table.sh": profile_table(profiles, dev_tools),
    }

    if check:
        for name, text in rendered.items():
            committed = GEN_DIR / name
            if not committed.is_file():
                print(
                    f"[generate_tables] ERROR E_STALE: lib/generated/{name} is missing. Run: sh build.sh",
                    file=sys.stderr,
                )
                return 1
            if committed.read_text() != text:
                print(
                    f"[generate_tables] ERROR E_STALE: lib/generated/{name} does not match data/. "
                    "Run: sh build.sh",
                    file=sys.stderr,
                )
                return 1
            print(f"[generate_tables] lib/generated/{name} matches data/")
        return 0

    outdir.mkdir(parents=True, exist_ok=True)
    for name, text in rendered.items():
        (outdir / name).write_text(text)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
