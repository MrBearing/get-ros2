# `scripts/` and `config/` — how the published installers are built

`install.sh` and `setup-source.sh` are **generated files**. Never edit them
directly; change a fragment under `scripts/` or a value in a `config/*.yaml`
table, then regenerate:

```sh
sh build.sh            # rewrite install.sh and setup-source.sh
sh build.sh --check    # fail (write nothing) if the committed scripts drifted
sh build.sh --print-manifest   # list "<target>\t<fragment>" in concatenation order
```

`build.sh` is POSIX sh and deterministic: two runs produce byte-identical
output, and `--check` never writes into the repository (CI mounts it
read-only). Its one dependency is [mikefarah yq](https://github.com/mikefarah/yq)
v4.54.1 or later, used only to read the YAML config tables (the published
scripts stay dependency-free). GitHub's hosted Ubuntu runners ship `yq`
pre-installed; to
install it locally, download the binary and verify its published SHA-256
(same pin-the-checksum convention as the repository configuration packages):

```sh
VERSION=v4.54.3
curl -fsSL -o yq \
    "https://github.com/mikefarah/yq/releases/download/$VERSION/yq_linux_amd64"
echo '129534601871538efe0ba4c5e62a34fb1d5f469bcb975c4fddeb467d82974973  yq' |
    sha256sum -c && chmod +x yq && sudo mv yq /usr/local/bin/
```

`build.sh` checks the yq flavour and required query syntax before reading
configuration. `tests/build-scripts.sh` enforces the build
contracts, plus config-table validation, on every push.

## Layout

| Path | Role |
| --- | --- |
| `scripts/core/` | shared code: output helpers, `run`/`run_root`, cleanup, entrypoints |
| `scripts/bootstrap/` | usage, argument parsing, platform detection, confirmation |
| `scripts/pkgmgr/<mgr>/` | one adapter per package manager (`apt` today) |
| `scripts/pkgmgr/pkg-dispatch.sh` | generated `pkg_*` dispatcher (the seam) |
| `scripts/features/` | install / diagnose / source-build features |
| `config/manifest.yaml` | **concatenation order** of both scripts (one component per fragment) |
| `config/platforms.yaml` | OSes, their per-release data (distro, codename, repository configuration sha256, status), and supported architectures |
| `config/distros.yaml` | distro availability, per-distro dev-tools packages, rosdep skip-keys |
| `config/repository.yaml` | version of the package that configures the ROS 2 repository (ros2-apt-source for apt) |

## The manifest

`config/manifest.yaml` is the single source of truth for fragment ordering.
Each component names one fragment and the entry points that include it:

```yaml
components:
  - path: core/output.sh              # shared by both scripts
    targets: [install, source]
  - path: features/install-ros.sh     # install.sh only
    targets: [install]
```

`install.sh` is the `install` components in file order; `setup-source.sh` is
the `source` components in file order. Entries are grouped by layer with
comments. The build fails when a component file is missing, when a
`scripts/**/*.sh` file is listed twice or not at all, or when an entry point
does not start with its header fragment.

A fragment appearing in both columns must be entry-point-neutral shared
code. Fragment hygiene (checked by the test suite): no shebang except the
per-entry-point header, no surrounding blank lines, trailing newline, and no
runtime reference to `scripts/`, `config/`, or `build.sh` — the published
scripts stay single-file self-contained.

## The package-manager seam

The feature layer (`install-ros.sh`, `prepare-source-environment.sh`) never
calls `apt-get` or an `apt_*` function directly. It calls the neutral
operations below, and `detect_platform` sets `PKG_MGR` from the OS entry's
`pkg_mgr` field so the generated dispatcher routes each call to the selected
adapter:

| Feature-layer call | Adapter function (apt) |
| --- | --- |
| `pkg_update <step>` | `apt_update` |
| `pkg_install <step> <pkg>...` | `apt_install` |
| `pkg_upgrade <step> <pkg>...` | `apt_upgrade` (installs `--only-upgrade`) |
| `pkg_enable_repository <step> <name>` | `apt_enable_repository` |
| `setup_repository` | `apt_setup_repository` (configure the ROS 2 repository) |

Adapters implement the same signature: `$1` is the human-readable step name
passed to `run_root`, the rest are arguments. `build.sh` refuses to generate
when a `pkg_mgr` named by an OS entry has no adapter defining every operation
or its adapter is missing from either generated script. Repository setup must
also be defined for each script.

## Markers

A fragment line that is exactly `#@directive [args]@` is replaced by
generated shell. `#@token@` inside a line is replaced inline. Any `#@`
surviving into the output fails the build.

| Marker | Expands to | Driven by |
| --- | --- | --- |
| `#@platform_case <os>@` | `case "$VERSION_ID"` with supported versions and EOL messages | `platforms.yaml` releases |
| `#@arch_case <os>@` | supported architectures + `E_ARCH` message | `architectures` |
| `#@wsl_versions@` | "Ubuntu 22.04, 24.04, or 26.04" | supported releases |
| `#@distro_whitelist install@` / `... source@` | `--distro` acceptance case | `distributions[].targets` |
| `#@distro_tools@` | per-distro dev-tools package case | `source_tools` |
| `#@skip_keys@` | `rosdep install --skip-keys` arguments | `rosdep_skip_keys` |
| `#@repository_version@` | repository configuration package version | `repository.yaml` version |
| `#@pkg_mgr_case@` | `case "$ID"` setting `PKG_MGR` per OS | OS `pkg_mgr` |
| `#@pkg_dispatch@` | one `pkg_<op>` dispatcher per operation | OS entries, `PKG_OPS` |
| `#@pkg_repository_dispatch@` | `setup_repository` dispatcher | OS entries |

## Adding a supported release (same OS)

1. `config/platforms.yaml`: add a release entry under the OS's `releases`
   (`version`, `distro`, `codename`, `repository_config_sha256`,
   and `status: supported`).
   **Quote `version`** — for example, `"26.04"` must remain a string so its
   trailing zero is preserved. `repository_config_sha256` is the SHA-256 of the repository
   configuration package (the distribution-specific `ros2-apt-source`-style
   package that configures the ROS 2 repository and signing keys); it must
   be the real published checksum — verify it before committing (see
   `tests/verify-download.sh` conventions in AGENTS-style docs).
2. `config/distros.yaml`: ensure the distro has a `distributions` entry (plus
   `source_tools` / `rosdep_skip_keys` if it is offered by `setup-source.sh`).
3. `sh build.sh`, review the diff (detection tables and derived messages
   change), run `bash tests/build-scripts.sh` and the other suites.
4. Update `README.md` tables — but never touch the
   `<!-- BEGIN verify-* -->` marked blocks; `tests/verify-download.sh` parses them.

## Adding a new OS (partial mechanism, not yet exercised)

Only the package-manager seam and config tables are table-driven. Platform
detection is still Ubuntu-specific and needs an OS-specific implementation:

1. `config/platforms.yaml`: add a `platforms` entry with `id`, `display`,
   `pkg_mgr`, `architectures`, and `releases`. `<pkg_mgr>` must be a name
   listed in `PLATFORM_PKG_MGRS` in `build.sh` (add it there first).
2. `scripts/pkgmgr/<mgr>/<mgr>.sh`: a new adapter defining every operation in
   `PKG_OPS` (`update`, `install`, `upgrade`, `enable_repository`) plus
   `<mgr>_setup_repository` (configure the ROS 2 repository). Model it on
   `scripts/pkgmgr/apt/` and add its entries to `config/manifest.yaml`.
3. `scripts/bootstrap/detect-platform-*.sh`: implement a `/etc/os-release`
   `$ID` branch, architecture detection, package-manager prerequisites, and
   OS-specific diagnostics. Today these fragments reject non-Ubuntu systems
   and call apt/dpkg directly. `#@pkg_mgr_case@` configures the dispatcher
   after detection, but does not replace the detection branch.
4. Update OS-specific usage and unsupported-platform messages. Only the
   package-manager dispatcher and platform data tables are config-derived.
5. `sh build.sh && bash tests/build-scripts.sh`, then per-OS suites under
   `tests/` in a real container for that OS.

## Commit rules

- Commit generated scripts together with the fragment/config change.
- `sh build.sh --check` must pass before pushing (also enforced by
  `.github/workflows/check-generate.yml`).
