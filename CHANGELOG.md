## v1.4.3
- gsc_grafana.sh: Add datasource CRUD/list support against a specific Grafana API endpoint with stable Grafana `uid` handling. Datasource add/remove/list now supports `--grafana-server`, `--grafana-user`, and `--grafana-token`, and remove can match by datasource name or `uid`.
- gsc_grafana.sh: Add `--cleanup` and `--increment`, improve `-D` dashboard ingestion for directories and archives, and make the help path available without requiring root.
- gsc_grafana.sh, gsc_prometheus.sh, gsc_airgap.sh: Normalize help handling so `-h|--help` works without root or other privileged prechecks.
- Helper scripts: Normalize legacy `usage()` handling across the repo so `-h|--help` exits cleanly for the remaining check and parser scripts.
- gsc_core.sh: Harden size parsing to accept fractional inputs safely.
- test_concurrency.sh: Fix background PID tracking and update Grafana port/container-path handling for concurrent runs.
- Add regression coverage for `partition_growth`, `chk_alerts`, Grafana dashboard ingestion, Grafana datasource CRUD/listing, and `hcpcs_alertengine`; wire the new tests into `make test` and the `hcpcs_alertengine` Makefile.
- Update `README.md`, `CODE.md`, and script help text to document the new Grafana and test workflows.

## Unreleased
- Release downloads v1.2.53 to v1.2.64 and v1.2.68 to v1.2.70 were rebuilt on 2026-12-19 without local development files (`.claude/`, the old guidance doc). Their SHA256 values changed; the release notes and `.sha256` assets carry the new values, so checksums quoted in older entries below no longer match those downloads.
- gsc_prometheus.sh: Start Prometheus with `--storage.tsdb.retention.time` (default `100y`; `--retention`, config `retention=`, or `GSC_PROM_RETENTION`). The default 15d retention is measured from the newest block, so once the self-scrape compacted a current-time block (about 3h uptime) older snapshot/pslice blocks could be deleted. The image's default `--config.file` and `--storage.tsdb.path` are now passed explicitly because extra arguments replace them.
- Archive older release bundles under `archive/` and ignore them in Git so future releases keep only the current release artifacts at the repo root.
- `v1.4.3` release checksum file `process_health_v1.4.3.tar.xz.sha256` is now tracked so the release artifact can be verified from source control.

## v1.4.2
- gsc_prometheus.sh: Log directory changed from version-stamped path (`/var/log/gsc_prometheus/v<version>/`) to static `/var/log/gsc_prometheus/hcpcs/` — `last_used_port.txt` now persists across releases without relocation.
- All scripts: Sync `_script_version` / `SCRIPT_VERSION` to match project `VERSION` file (`v1.4.1` → `v1.4.2`). Affected: `gsc_prometheus.sh`, `gsc_airgap.sh`, `expand_hcpcs_support.sh`, `chk_metrics.sh`, `chk_collected_metrics.sh`, `collect_metrics.sh`.

### SHA256
```
52f2c7652c4b7c3eedb6482703d8015358f52a9296952ea9e5cf1fa1f4eb312f  process_health_v1.4.2.tar.xz
```

## v1.4.1
- gsc_core.sh: Add `gsc_require_arg()` — validates required CLI arguments are non-empty. Interactive mode re-prompts until a valid value is entered; non-interactive (CI/pipe) exits immediately with a clear `[ERROR]` message. Usage: `_var=$(gsc_require_arg "--flag" "description" "${_var}")`.
- gsc_prometheus.sh: Replace single "Missing required arguments" die with per-flag `gsc_require_arg` calls for `-c`, `-s`, `-f`, `-b` so the user is told exactly which argument is missing and prompted to enter it.
- gsc_healthcheck.sh: Same — `-c` and `-s` now use `gsc_require_arg` instead of bare `gsc_die`.
- gsc_prometheus.sh: Increase default `--max-port` from `9200` to `9999` (wider auto-select range).
- Security: `chmod -R 0777` on Prometheus data dir replaced with chown-first then `chmod -R 0755` in both `gsc_prometheus.sh` and `gsc_airgap.sh` — eliminates world-writable window.
- gsc_grafana.sh, gsc_healthcheck_report.sh: Add explicit `set -euo pipefail` + `IFS=$'\n\t'` after shebang.
- gsc_core.sh: Add `gsc_add_tmp_file()` + `_gsc_tmp_files` array; `gsc_cleanup()` now removes individual temp files as well as directories. Replace bare `echo` with `gsc_log_warn`/`gsc_log_info` in cleanup confirmation. Fix `read -p` → `read -rp` (SC2162).
- gsc_healthcheck.sh: Fix `read -p` → `read -rp`.
- runchk.sh: Register mktemp output file with `gsc_add_tmp_file` for cleanup on exit.
- README.md: Fix `--engine` missing `query` option; correct `--max-port` default; update `-D` description to `FILE|DIR`.

### SHA256
```
ca28e515abe3e7ffb75fc6d4d82ee4b1ff8b4a381ec8b4209b9d9ef346e10f8a  process_health_v1.4.1.tar.xz
```

## v1.4.0
- gsc_grafana.sh: Major refactor — unified container launch via direct `docker run`/`podman run` (removes docker-compose dependency). Named containers `gsc_grafana_<customer>_<sr>` for multi-instance safety. Directory input support for `-D` (copies all `.json` from dir). `_wait_for_grafana()` health poll replaces fixed `sleep 5`. MIME-type detection for URL downloads without recognised extension. Proper `mktemp -d` + `gsc_add_tmp_dir` for URL/git temp dirs. `--volume` requires `--cleanup` guard. Root only required for docker. Default datasource changed from `http://prometheus:9090` to `http://127.0.0.1:9090`.
- gsc_prometheus.sh: Fix `_min_port`/`_max_port` ignored in port selection — both random and sequential fallback now use configured range. Fix `command -v` → `declare -f` for bash function detection. Fix lock file hardcoded `/tmp` → `${TMPDIR:-/tmp}`. Add `--volume` requires `--cleanup` guard. Validate selected engine with `gsc_require` after `--engine` switch. Add `--engine query` — detects and reports installed docker/podman with path and version; runs without root.
- gsc_core.sh: Shellcheck SC2155 fixes — split `local _var=$(...)` into separate declare + assign in `gsc_vault_encrypt`, `gsc_vault_decrypt`, `gsc_compare_value`, `gsc_pretty_bytes`, `gsc_check_extract_space`, `gsc_print_space_estimate`. Rename `gsc_arithmetic()` locals `_v1/_v2/_op` → `_arith_a/_arith_b/_arith_op` to avoid masking outer scope vars; replace `echo $((...))` with explicit `case` per operator.
- chk_filesystem.sh: Rename `_missing` → `_missing_mounts` to avoid variable shadowing.
- selfcheck.sh: Rename `_missing` → `_missing_files` to avoid variable shadowing.
- print_node_memory_summary.sh: Fix `${fn "arg"}` → `$(fn "arg")` command substitution in swap warning messages.
- runchk.sh: Fix array subscript `_chk_metrics_args[$_ci]` → `_chk_metrics_args[_ci]`.
- dashboards: Replace Dashboard 9 (LP variant) with Dashboard 6 (Services Health).

### SHA256
```
2d6966dc3ade3e069fca6a5dd07a9f717f1616b68247ab72f185209f968fbdf7  process_health_v1.4.0.tar.xz
```

## v1.3.4
- runchk.sh: Always print quarterly partition growth to screen — removed guard that suppressed it when `--report` was set.
- test_battery.sh: Add `--chart yearly,quarterly,monthly` to both `gsc_healthcheck_report.sh` calls so Growth Trends section is included in generated reports.

### SHA256
```
112cdac768ae440cd9a6ba6f4aed3d2234150dc819853fde4f6a0cbe1e9e456c  process_health_v1.3.4.tar.xz
```

## v1.3.3
- get_partition_details.sh: Colorize all display output following logging conventions. Fix `_use_color` detection to read `_gsc_enable_color` from `gsc_core.sh` (was always 0 due to missing `_gsc__use_color` function). Add ANSI color codes to previously plain messages: leadership `[WARNING]`, END block `CRITICAL:`/`DANGER:`/`[ALERT]`/`[INFO ] Cluster Expansion Sizing`. Replace `echo "Error:..."` with `gsc_die`. Use `gsc_log_info` for Top 10 header.

### SHA256
```
d7b20c345ecf42ee7af30afad4c41b5bc79a5190c656514d4b10866748f1c66f  process_health_v1.3.3.tar.xz
```

## v1.3.2
- chk_split_threshold.sh: New check — parses `partition_split_threshold.out` from support bundles. Reports Metadata-Coordination and all Metadata-Gateway node thresholds (Gi → GB label). Validates all nodes share the same threshold (WARNING on mismatch). Emits ACTION when threshold < 16 GB and partition count > 1500. Uses `mapfile+sort` for SIGPIPE-safe file discovery; prefers `collect_healthcheck_data/` files over standalone runs. Wired into `runchk.sh` after `get_partition_details.sh`.

### SHA256
```
92b4d50d3531ec88f3e169a842cdba3915365076436523c41d1529f566d82601  process_health_v1.3.2.tar.xz
```

## v1.3.1
- runchk.sh: Fix ordering — move `parse_instances_info.sh` to run before `prep_services_instances.sh` so `hcpcs_services_info.log` exists when service instance counts (MDGW/S3GW/DLS) are read. Previously all three showed N/A.
- runchk.sh, print_cluster_identity_summary.sh: Fix false S3 count — `grep -oE "[0-9]+"` on `"S3GW instances: N/A"` extracted `3` from the service name `S3GW`. Replaced with `awk '{print $NF}' | grep -E "^[0-9]+$"` to match only a trailing integer.
- runchk.sh, print_cluster_identity_summary.sh: Show `SN not defined` instead of `N/A` when `cluster.serial` is empty or missing.

### SHA256
```
5b32f7fa86ad8cbfeb1ef78ef926f3a8b6eebdb6138d4c606ba7ee291ec83fb6  process_health_v1.3.1.tar.xz
```

## v1.3.0
- chk_dls.sh: New check — surfaces DLS task health from `dls-tasks-check_all.out` and `dls-tasks-count_all_all.out` collected by support bundles. Reports ERROR for ❌ hole detection failures (data integrity risk, contact ASPSUS) and WARNING for FAILED/CANCELED task states. Prints OK for all clean task types. Wired into `runchk.sh` after `chk_snodes.sh`.
- get_partition_details.sh: Add Top 10 Largest Partitions section. Reads `partition_size_analysis.log` (produced by `chk_partition_sizes`), formats sizes with 4-tier unit display (B / KB / MB / GB), prints ranked table with partition ID and human-readable size.
- print_cluster_identity_summary.sh: Extend cluster identity banner to include Total Nodes, MDGW, S3GW, and DLS instance counts from `health_report_services*.log`. Moved call in `runchk.sh` to after `prep_services_instances.sh` so counts are available. Treat whitespace-only serial/name as N/A.
- runchk.sh: Add cluster identity header to final summary output showing Serial Number, Cluster Name, Total Nodes, MDGW, S3, DLS before the issue count line.
- Consolidation: Remove 14 orphaned scripts no longer called by any entry point: `parse_services_memory.sh`, `psnap_extract.sh`, `get_psnap.sh`, `insert_sizes_1dir.sh`, `cp_all.sh`, `generate_partition_report.sh`, `get_partition_info.sh`, `dls_get_all_logs.sh`, `dls_parse.sh`, `dls_log_parse.sh`, `dls_sort_parse.sh`, `generate_report.sh`, `gen_telemetry_def.sh`, `gen_collection_def.sh`.
- gsc_core.sh: Add `gsc_ver_gte()` — shared 4-part version comparison (major.minor.patch.build). Remove duplicate local `_ver_gte()` from `chk_cluster.sh` and `chk_docker.sh`.
- Makefile: Add `collect_metrics.sh` and `chk_collected_metrics.sh` to bundle excludes (Phase 3 Go conversion candidates, kept in repo).

### SHA256
```
e2d8f2d623de1311ec59d86ba5c63cf23fe70ce8e171b1705679a3f5f3657644  process_health_v1.3.0.tar.xz
```

## v1.2.73
- gsc_core.sh: Add `gsc_extract_flat()` — shared archive extraction helper (zip + tar.gz/xz/bz2). Strips one top-level directory when present (zip via temp-dir inspect+mv; tar via `--strip-components=1`). Registers temp dir with `gsc_add_tmp_dir` for safe cleanup. Uses `XZ_OPT="-T0"` to enable multi-threaded xz decompression when archive has multiple blocks.
- expand_hcpcs_support.sh: Fix `xz -d -9` → `xz -d -T0`. The `-9` compression-level flag is silently ignored during decompression; `-T0` enables multi-threaded decompression (parallelism realized when source archive has multiple xz blocks).
- test_battery.sh: Integrate `HCPCS_DB` / `HCPCS_CUSTOMER` env vars into runchk.sh Step D calls to record results in hcpcs_db. Fix Step E to call `gsc_healthcheck_report.sh` directly instead of re-running all 20+ check scripts via `runchk.sh --report`. Fix `_HCPCS_DB` default path to use `${HOME}` instead of hardcoded user path.
- test_concurrency.go: Add `context.WithTimeout` (10 min per goroutine) so hung Prometheus calls are cancelled automatically. Add error checking on setup/cleanup commands. Remove stale sed-based seeding workaround (fix is now in gsc_prometheus.sh source).
- CODE.md: Add coding conventions (variable naming, inline comments, modularity), Version Bump Rules section, and clarify Release Process step 1.

### SHA256
```
3735a04709013c53a19c9430760bcfcbdb02fe0d31175519d0eaf43605904fd0  process_health_v1.2.73.tar.xz
```

## v1.2.72
- chk_services_memory.sh: Add warning when node physical memory is not a tested production configuration (128 GB or 256 GB). Non-standard sizes (192 GB, >300 GB, 512 GB) emit `WARNING: Node memory (X GB) is not a tested production configuration. Tested production memory is 128 GB or 256 GB.` The existing `CRITICAL ERROR` for <128 GB is excluded from this warning.
- chk_services_memory.sh: Replace vague `CRITICAL ERROR: INSUFFICIENT NODE MEMORY` with a clear `CRITICAL: Service memory over allocation: X MB used, Y MB available (Z GB node, 30 GB reserved for OS/Docker/Foundry)` and an ACTION recommendation. Remove the redundant hardcoded 256 GB baseline check.
- chk_services_memory.sh: Fix float parsing bug — `tr -cd '0-9'` on values like `5000.0` produced `50000` (decimal stripped, concatenating remaining digits). Replaced with `awk int()` conversion.
- chk_services_memory.sh: Fix silent `set -e` exits on arithmetic increments — `(( counter++ ))` evaluates to 0 (falsy) when counter starts at 0, killing the script under `set -euo pipefail`. Added `|| true` to all arithmetic increments.
- chk_services_memory.sh: Replace per-service `parse_services_memory.sh` subprocess loop with a single `jq` call and associative array lookup, reducing subprocess forks from ~310 to 1 (4× faster: 0.85 s → 0.21 s).
- chk_cluster.sh: Use `_CS_MIN_VERSION` sourced from `cs_version.conf` instead of a hardcoded version string. Remove duplicate version check.
- cs_version.conf: Update minimum HCP-CS version from `2.1.65` to `2.6.1.65`.
- get_partition_details.sh: Fix leadership imbalance prefix from `WARNING:` to `[WARNING]` so the line surfaces correctly in the runchk.sh summary grep.
- Makefile: Expand bundle `--exclude` list to cover `hcpcs_db/` source dir, empty stray `go mod` dirs (`cd`, `get`, `go`, `init`, `mod`, `modernc.org`, `tidy`), old release artifact dirs (`archive`, `dist`), and `.claude/`. Reformat excludes one-per-line for readability.
- rsync_excludes.txt: New file — single source of truth for rsync `--exclude-from`, mirroring the Makefile bundle excludes. Used by test deploy scripts.
- test_battery.sh, test_healthcheck.sh: Replace inline `--exclude` flags with `--exclude-from="${_REPO_DIR}/rsync_excludes.txt"`.

### SHA256
```
3c0884f0f2506d52e17f0776b6db24d27adba56e459ef74c3de5df6050c464bf  process_health_v1.2.72.tar.xz
```

## v1.2.71
- gsc_airgap.sh: New script for air-gapped Prometheus + Grafana deployment. Supports four modes: `--save-images OUTDIR` (pull and export image tars + airgap_manifest.txt on a connected host), `--load-images BUNDLEDIR` (idempotent image load on the air-gapped host), `--start` (extract psnap, auto-select port, start Prometheus then Grafana with auto-provisioned datasource), `--stop` (stop and remove managed containers). Follows all project conventions: gsc_core.sh shared functions (gsc_detect_engine, gsc_collect_container_ports, gsc_port_in_use, gsc_container_cleanup, gsc_sanitize_name, gsc_log_*), :z SELinux volume labels, _rm_args/@-expansion pattern for set -u safety, healthcheck.conf auto-patch. Grafana startup is optional: proceeds with warning when its image is absent. Image tags configurable via --prom-tag / --grafana-tag.
- man/man1/gsc_airgap.1: New man page (same format as gsc_prometheus.1).
- docs/gsc_airgap.md, docs/gsc_airgap.pdf: Generated by `make docs`.
- README.md: Add "Air-Gapped Deployment" section with four-step workflow and full flag reference.

## v1.2.70
- gsc_prometheus.sh: Fix Prometheus container immediately crashing on SELinux-enforcing systems (RHEL/AlmaLinux/Fedora). Both volume mounts now include the `:z` shared-relabel flag (`-v data:/prometheus:z` and `-v prometheus.yml:/etc/prometheus/prometheus.yml:ro,z`). Without `:z`, SELinux blocked Prometheus (UID 65534) from reading the config file and writing `queries.active`, causing an immediate panic and container exit. The `:z` flag is a no-op on non-SELinux systems.

### SHA256
```
082767b887c6a2a822010f6c0c0d5d8740e645241b773353b98e4e09cc56da22  process_health_v1.2.70.tar.xz
```

## v1.2.69
- get_partition_details.sh: Emit a dedicated `CRITICAL: Partition count: N node(s) with partition copies/node >= 2000 (max: M)` summary line when any node exceeds the critical partition threshold (>= 2000 copies/node). Similarly emits `DANGER: Partition count: ...` for the danger threshold (>= 1500). These lines surface in the `CRITICAL / ALERT` and `DANGER` sections of the runchk.sh summary output, consistent with the format of other check scripts. The table rows (one per node) remain in the detail section and are still excluded from the summary by `_issues_filter`.

### SHA256
```
8d3ce4e03e70fdcaf54b65dfd9d0fc13abc87ba4eae3b7a63e68eb283c69c467  process_health_v1.2.69.tar.xz
```

## v1.2.68
- hcpcs_db: Add `serve` subcommand — JSON-RPC 2.0 MCP stdio server exposing four tools: `list_runs`, `show_run`, `trend_sr`, `record_run`. Refactored `cmdList/Show/Trend/Record` to use `io.Writer` helpers so CLI and MCP paths share the same query logic. Registered as an MCP server and as a `/hcpcs-db` database skill.
- chk_partition_sizes: New Go binary (`chk_partition_sizes/`) that reads `partitionSize` from all `clusterPartitionState_Metadata-Coordination_*.json` files, deduplicates by partition ID, sorts descending, writes a flat tab-separated file, and emits `[WARNING]` if the largest partition ≥ 1.5× the split threshold. Threshold accepts unit suffixes (Gi/G/Mi/M/Ki/K, all binary). Shell wrapper `chk_partition_sizes.sh` dispatches the binary with platform detection and falls back to jq.
- chk_cluster.sh: Add minimum CS product version check. Sources `cs_version.conf` (`_cs_version=2.1.65`); emits `[WARNING]` when the detected version is below the minimum.
- chk_docker.sh: Add minimum Docker version check. Sources `docker_version.conf` (`_minimum_version=20.10.5`); emits `[WARNING]` when the detected Docker version is below the minimum.
- docker_version.conf, cs_version.conf: New configuration files for version floor overrides.
- .gitignore: Exclude SQLite database files (`*.db`, `*.db-wal`, `*.db-shm`, `*.sqlite`, `*.sqlite3`) and the bare `hcpcs_db/hcpcs_db` local build artifact.
- test_battery.sh, test_healthcheck.sh, test_concurrency.sh, test_port_logic.sh: Add `-d DIR` / `--dir DIR` option; default to `/ci` if it exists, else `/opt/ci`.

### SHA256
```
f8bac6c3a1608eaf5ef14a4fcc5206ee08774ed103ae72307770ba3f16322430  process_health_v1.2.68.tar.xz
```

## v1.2.67
- hcpcs_db: New Go binary (`hcpcs_db/`) backed by SQLite (`modernc.org/sqlite`, pure Go / CGO-free). Stores health check run results for trending and audit. Commands: `record` (scan `health_report*.log`, apply `_issues_filter` noise exclusions, insert run + issues in one transaction); `list` (aligned table with SR, customer, version, node count, elapsed, severity counts); `show <id>` (issues grouped by severity with headers); `trend <sr>` (per-run severity counts with ↑/↓/→ trend arrows). Auto-called by `runchk.sh` after each run when `HCPCS_DB` env var is set.
- runchk.sh: After computing `_elapsed`, dispatch `hcpcs_db record --elapsed N [--customer NAME]` when `HCPCS_DB` is set. Customer name sourced from `HCPCS_CUSTOMER` env var (set by `gsc_healthcheck.sh`).
- gsc_healthcheck.sh: Pass `HCPCS_CUSTOMER="${_customer}"` when invoking `runchk.sh` so the DB record captures the customer name from `-c` flag.
- hcpcs_db compiled for linux/darwin × amd64/arm64. Default DB path: `~/.local/share/hcpcs/results.db`.

### SHA256
```
c76add0214d3bc12a43e7fe97f9ad1a7c85e2258617511f1da0036f883231287  process_health_v1.2.67.tar.xz
```

## v1.2.66
- hcpcs_alertengine: New Go binary (`hcpcs_alertengine/`) that replaces the curl+jq pipeline in `chk_metrics.sh`. Issues all Prometheus range/instant queries in parallel (goroutines), eliminating the sequential-per-query bottleneck. Handles protocol auto-switch (https→http), unreachable Prometheus (clean exit 0), per-alert step overrides, consecutive probe logic, label fan-out, Exclude filter, Ignore criteria, TELEMETRY mode (min/max/avg), and %PROBESTEP/%THRESHOLD substitution. Output format matches `chk_metrics.sh` exactly so runchk.sh summary grep works. Falls back to curl+jq if binary absent.
- chk_metrics.sh: Add Go binary dispatch block after `gsc_rotate_log`; passes `--host`, `--port`, `--proto`, `--output`, `--json`, `--probes`, `--interval`, `--date`, `--threshold`, `--no-range` as appropriate from shell parameters.

### SHA256
```
a011d94264650f001bfa35860142f5e8385aff9e37916f04451ee58bf0a4c81e  process_health_v1.2.66.tar.xz
```

## v1.2.65
- parse_instances: New Go binary (`parse_instances/`) that replaces the N×M jq subprocess loop in `parse_instances_info.sh`. Reads instances JSON (strips leading `#` comment line), outputs per-node and per-service summary to `hcpcs_services_info.log`. Preserves insertion-order service registry. Falls back to jq if binary absent.
- chk_snodes: New Go binary (`chk_snodes/`) that replaces grep-on-JSON checks in `chk_snodes.sh`. Validates `storageType==HCPS_S3`, `https==true`, `port==443`, `maxConnections==1024` using struct fields — fixes false negatives from the original `grep "https" | grep -c "true"` pattern. Falls back to jq if binary absent.
- chk_alerts: New Go binary (`chk_alerts/`) that replaces jq+awk alert and event processing in `chk_alerts.sh`. Fixes two bugs in the original bash: events used `.time` (non-existent field, always null → zero events reported) instead of `.timestamp`; event deduplication used `sort -u -k4,4` (first word of subject) instead of full subject string. Uses `filepath.WalkDir`+`strings.Contains` to find numerically-prefixed bundle files. Binary dispatch placed before `find|grep|head` pipelines to avoid SIGPIPE exit 141 under `set -euo pipefail`. Falls back to jq if binary absent.
- All three binaries compiled for linux/darwin × amd64/arm64 and dispatched from their shell wrappers with platform detection.

### SHA256
```
1bd5cefe66c4508e5c69255e34f8b9f931c83e90716e9cc6ac5ef90914d091eb  process_health_v1.2.65.tar.xz
```

## v1.2.64
- cluster_forecast: New Go binary (`cluster_forecast/`) that reads partition counts, MDGW instance count, and avg_monthly_growth from health check logs and produces a 12-month MDGW node sizing forecast. Supports Ideal (≤500 copies/node) and Cautious (≤900 copies/node) targets. Optional `--threshold-new N` models the effect of increasing the partition size threshold (e.g. 1 GB → 16 GB reduces growth rate by 16x). `--mdgw N` overrides the MDGW count when logs report N/A. Compiled for linux/darwin × amd64/arm64.
- cluster_forecast: Handles `MDGW instances: N/A` gracefully — defaults to 1 with a warning, or accepts `--mdgw N` override.
- gsc_healthcheck_report.sh: Add `--forecast N` option to embed the cluster growth forecast after the Density Details section in both Markdown and HTML/PDF reports. N is the proposed new partition size threshold in GB.
- runchk.sh: Add `--forecast N` option; parses and forwards the value to `gsc_healthcheck_report.sh` when `--report` is also set.

### SHA256
```
137d0d61def3753b5730d88645346c9e713dcc223b1343d45d4de267045126d2  process_health_v1.2.64.tar.xz
```

## v1.2.63
- gsc_healthcheck.sh: Fix auto-discovery mode (no -f) — resolve SR base directory before calling expand_hcpcs_support.sh and pass it via -r so bundles are found under the SR directory rather than the current working directory. This enables the multi-support-log path: without -f, all supportLogs_*.tar.xz under the SR dir are expanded and each resulting YYYY-MM-DD_HH-MM-SS directory is processed with a unique customer name suffix.

### SHA256
```
07576d33a6e5e964be045a72ae921b35fa1e07264321eca11caae1d490dedf9c  process_health_v1.2.63.tar.xz
```

## v1.2.62
- gsc_healthcheck.sh: Handle multiple support log bundles. After expansion, all `YYYY-MM-DD_HH-MM-SS` directories are collected (not just the most recent). When more than one is present each gets a unique random 4-digit suffix appended to the customer name (e.g. `ACME_2341`, `ACME_8076`) before calling `gsc_prometheus.sh`, preventing container name collisions. Single support log behaviour is unchanged. Extracted Steps 3-5 into `_run_dir_checks()` helper called in a subshell per directory.

### SHA256
```
c8e8290c26565d68dde5f877bcd437c6fa3bfa78afa330d43326f815cb64184d  process_health_v1.2.62.tar.xz
```

## v1.2.61
- gsc_healthcheck_report.sh: Add `--chart <sections>` option to control partition growth chart output in reports. Accepts a comma-separated list of sections: `yearly`, `quarterly`, `monthly`. When omitted, no chart section is included. Sections are always rendered in file order (yearly → quarterly → monthly) regardless of list order. Converts option parsing from `getopts` to `while/case` to support long options.
- runchk.sh: Add `--chart` option; parses and forwards the value to `gsc_healthcheck_report.sh` when `--report` is also set.
- generate_report.sh: Add `--chart` support with the same section-selection logic, sourcing from `partition_splits.log`. When `--chart` is absent, the Growth Trends section is omitted. Converts option parsing from `getopts` to `while/case`.

### SHA256
```
0f6897bd2c7bbe1801fce5c451d60221e1b9f6b4a62329dbc0f22f8cbacb5237  process_health_v1.2.61.tar.xz
```

## v1.2.60
- parse_instances_info.sh: Fix missing `hcpcs_services_info.log` on modern bundles. Added fallback candidate search: `config_foundry_instances.out` → `foundry_instances.json` → `instances.json`. Resolves `[WARN] Cannot find 'hcpcs_services_info.log'` in `chk_service_placement.sh`, `prep_services_instances.sh`, and `chk_services_memory.sh`.

### SHA256
```
16f1b35d7b50e827388a47f77fced301b5bd7b2a2da5aa66c48f48cb3486dcb6  process_health_v1.2.60.tar.xz
```

## v1.2.59
- partition_growth: Add 6-month average monthly growth trend (`avg_monthly_growth`). Trend direction (increasing/decreasing) is detected using cross-multiplication comparison of the first and second halves of the 6-month window; increasing trend rounds up (ceiling), decreasing rounds down (floor).
- runchk.sh: Run `partition_growth` binary before `get_partition_details.sh` so the `avg_monthly_growth` rate is available for the "Projected Monthly Growth" line in partition detail output.
- runchk.sh: Add Prometheus reachability probe (`curl -sf --max-time 5 .../​-/ready`) before running `chk_metrics.sh`. If Prometheus is unreachable, emit `[WARN] # SKIP chk_metrics.sh` and skip gracefully instead of flooding output with per-metric errors. `--no-metrics` path also emits a `[WARN]` skip message.
- gsc_healthcheck.sh: Fix `mktemp` failure on systems where `/tmp` is not writable. Changed from `mktemp` (file in TMPDIR) to `mktemp -d` (unique subdir); register only the subdir with `gsc_add_tmp_dir`, not the parent TMPDIR, preventing subsequent SR runs from failing when cleanup wipes the base temp directory.
- gsc_healthcheck_report.sh: Fix `_count_severity` arithmetic error — `grep -c` exits 1 on no match; using `|| echo 0` produced `"0\n0"` which broke `$(( ... ))`. Changed to `|| true`.
- test_battery.sh: New full-sequence battery integration test — deploys repo, runs global Prometheus cleanup, then for each SR: expand → find run dir → find psnap → start Prometheus → runchk → runchk --report. Supports optional SR filter arguments. Logs per-SR and per-run.
- Makefile: Exclude `test_*.sh`, `test_*.go`, `mock_curl.sh`, and `CODE.md` from the release bundle.
- docs: Standardise all examples to customer `ACME`, SR `17762026`.

### SHA256
```
11467a79f1296779464423e699a2633b8e3b577be46fab5267a21891ec7e0f74  process_health_v1.2.59.tar.xz
```

## v1.2.58
- chk_metrics.sh: add Prometheus connectivity re-probe after protocol auto-switch; if Prometheus is unreachable after both https and http attempts, log a single clear ERROR and exit cleanly instead of flooding the log with one INTERNAL-ERROR: FAILED QUERY line per metric (23+ lines in typical deployments).

### SHA256
```
84fe4ffafddad98250609a3771c55a50cde3aa369bdd2303746ae9658baaa4c4  process_health_v1.2.58.tar.xz
```

## v1.2.01
- **Optimization:** Implemented randomized port selection (9090-9599) to minimize lock contention.
- **Concurrency:** Integrated `flock` for atomic port allocation and container startup.
- **Security:** Added robust name sanitization for all container-related inputs.
- **Improved I/O:** Snapshot extraction moved outside the critical lock section for better performance.

### SHA256
```
876fc08c69cac4d3872540be599e7f7a8e0e454d5f46e38fdbc5a06c5cf5b77d  process_health_v1.2.01.tar.xz
```

## v1.2.00
- **Major Update:** Integrated Go-based secure vault (`gsc_vault`) for AES-GCM credential encryption.
- **Performance:** Optimized arithmetic and comparison logic using compiled Go utility (`gsc_calc`), replacing slow `bc` calls.
- **Maintenance:** Centralized all common functions into `gsc_core.sh`.
- **Resource Management:** Added robust `--cleanup` functionality to `gsc_prometheus.sh` and `gsc_grafana.sh` to release ports and containers.
- **Compliance:** Established mandatory senior developer security review process for all commits.

### SHA256
```
bbd89446a8ec1080e8ecf0cd0b8673f0584384782f2fd527b18142f2b0b22c2a  process_health_v1.2.00.tar.xz
```

## v1.1.67
- Integrated partition growth analysis with gnuplot visualization.
- Standardized all documentation examples with numeric dummy IDs (01234567).
- Updated versioning methodology to use the 'v' prefix in filenames.
- Scrubbed all AI tool references from the repository.

### SHA256
```
2a7198d07b45a91326b8ba669ae80b3c89b0e64f363c7d50ab34dbce9e3ceddb  process_health_v1.1.67.tar.xz
```

## v1.1.65
- Fix gsc_grafana.sh: support both Docker Compose V2 plugin (`docker compose`) and V1 standalone (`docker-compose`) via a local array `_compose_cmd`; clear error if neither is found.
- Fix gsc_grafana.sh: auto-detect container engine via `gsc_detect_engine()` when neither `--docker` nor `--podman` is passed; `--docker`/`--podman` flags are now optional.
- Fix gsc_grafana.sh: write `docker-compose.yaml` only when engine is docker; podman path no longer leaves a stray compose file on disk.
- Fix gsc_grafana.sh: add preflight `gsc_require` checks for the selected container engine, `curl`/`wget` (when `--url` is used), and `git` (when `--git` is used); engine detection moved before download/clone so all checks run before any work begins.
- Fix gsc_grafana.sh: replace hardcoded `sleep 5` + one-shot container check with `_wait_for_container()` polling helper (5 s interval, 60 s max); returns immediately on success and logs progress on each retry.
- Remove gsc_grafanav3.sh: buggy duplicate of gsc_grafana.sh (literal-string URL guard, missing gsc_core.sh, unscoped variable in clone_git_repo).
- Add Grafana dashboards archive (`DashBoards/GrafanaDashboards_2.6.zip`) for HCP CS 2.6.
- Makefile: add `make readme` target that stamps the VERSION file value into the `**Current version:**` line of README.md; wire as a dependency of `make bundle` so README.md is always in sync with the release version.
- Mark all `.sh` files executable (mode 100755).

### SHA256
```
3d8d7c5f8afa6139fdb9f0509cc0518ce5f97a6e0145736d03b79824163088c9  process_health_1.1.65.tar.xz
```

## v1.1.63
- Fix runchk.sh: uncomment partition info gathering scripts (`get_partition_info.sh`, `get_partition_tool_info.sh`, `chk_partInfo.sh`) and remove duplicates.
- Repository Cleanup: Removed obsolete `./release/` directory containing broken code and cleared dozens of old `.tar.xz` bundles from the root.
- Build Improvement: `make bash-n` now passes correctly across the entire toolkit.

### SHA256
```
547753c5c1a8a18f2a0e20c3912de8a25f1cdf3341f4b57f5ddb1d8d9ccbd52c  process_health_v1.1.63.tar.xz
```

## v1.1.62
- Cleaned up repository by removing old scan reports and Mac OS X resource forks.

### SHA256
```
b28e26a69b97f002fb30d125cebbf26dc46198d33c06b84b43d48648e3fc9315  process_health_v1.1.62.tar.xz
```

## v1.1.61
- Added `healthcheck.conf.example` template for easier configuration setup.
- Enhanced partition details with a color-coded threshold legend.
- Implemented service placement check for master nodes in partition details.
- Included EXTENDED partition information in details search for deeper analysis.
- Fixed memory summary logic and refined reporting filters for better accuracy.

### SHA256
```
99f4122fd1ce651876eda9d2280d11195164adcf8ba9cc05435643473dfa84d6  process_health_v1.1.61.tar.xz
```

## v1.1.60
- Implement "Latest Per Node" deduplication logic in print_node_memory_summary.sh (lsmem/free) to ensure reporting reflects the 7-node cluster state.
- Consolidated final summary in runchk.sh:
    - Sort issues by severity: CRITICAL/ALERT > ERROR > WARNING > ACTION.
    - Improved visual style for CRITICAL: high-intensity bright red background with bold white text (\033[1;101;97m).
    - New ACTION log level with precise blue color (#2563EB).
    - Prefixes (health_report_*.log:) stripped from terminal output for better readability.
- Enhanced get_partition_details.sh:
    - Added cluster expansion sizing logic: (total partitions * 3) / 900 + 1 growth node.
    - Integrated monthly growth projection from splitpartition history.
    - Leadership imbalance detection (>10%) with MDCO troubleshooting note.
- chk_services_memory.sh:
    - Add 512GB node memory profile detection.
    - Implement baseline tested configuration check (256GB - 30GB OS = 226GB limit).
    - Automated JIRA recommendation for high-memory configurations exceeding baseline.
- chk_chrony.sh: group and consolidate NTP source warnings by specific reachable/total patterns (e.g., '1 of 1', '2 of 2').
- chk_partInfo.sh: intelligently skip partition state analysis if input log has < 15 lines (incomplete sample).
- Rearrange runchk.sh execution order: chk_cluster executes after node OS summary; get_partition_details captured to log for summary.

### SHA256
```
d29a43d1f872f8cea152a35e00ec2f104df4f1dbe79b656a192df652116a14ee  process_health_v1.1.60.tar.xz
```

## v1.1.59
- Implement "Latest Per Node" deduplication logic in chk_chrony.sh, chk_top.sh, and chk_lshw.sh to ensure reporting reflects the 7-node cluster state by ignoring historical data files.
- Consolidate Chrony reporting: group unreachable, degraded, and insufficient sources into node-count summaries.
- Consolidate service run config reporting: group modified .sh files by service type with per-node details moved to logs.
- Integrated chk_buckets.sh into runchk.sh with automatic terminal output.
- chk_partInfo.sh: replace gawk-specific asorti with mawk-compatible manual sort for partition split growth.
- chk_top.sh: replace gawk-specific match() captures with portable index/substr logic; add non-empty check for metrics.
- chk_service_placement.sh: consolidate error reports — group master nodes by flagged service type for cleaner output.
- runchk.sh: correct variable name mapping (VERSION_NUM, PROM_CMD_PARAM_DAILY) to match healthcheck.conf.
- Add get_partition_details.sh: granular partition map/state analysis with tiered thresholds, leadership imbalance detection (>10%), and ASPSUS JIRA recommendation for high partition counts at 1Gi thresholds.
- Add generate_partition_report.sh: high-level summary of partition balance and safety.

### SHA256
```
207cd0ea4aed3b6e4369c6d2bf1ab3f6cd6d295524ecafe07e6c38b7bfc2c404  process_health_v1.1.59.tar.xz
```

## v1.1.58
- runchk.sh: fix healthcheck.conf sourcing — prepend `./` to bare filename so bash 5.2's `.` command resolves the file from CWD instead of PATH; without this, the install-dir template (`/usr/local/bin/healthcheck.conf`) was sourced instead of the customer conf, causing chk_metrics.sh to run against the wrong Prometheus port.

### SHA256
```
bedb16080f7edffae7904b1cd79278cdcddd76010d95f76eac45c9ffdd466327  process_health_v1.1.58.tar.xz
```

## v1.1.57
- Add docs/: Markdown and PDF renderings of all four man pages generated via pandoc (man→gfm) and groff+ps2pdf (man→ps→pdf); add Makefile target `make docs` to regenerate from source man pages (requires pandoc, groff, ghostscript/ps2pdf).

### SHA256
```
bf0c523c539128193d938cfad98bde80b5886707fd26934cb2ba0c4d2a4ce644  process_health_v1.1.57.tar.xz
```

## v1.1.56
- runchk.sh: modular option parsing — replace positional-only config arg with -f <file>; add --full-detail flag (enables chk_disk_perf.sh, chk_filesystem.sh, chk_messages.sh which are skipped by default); add --no-metrics flag (skips chk_metrics.sh); backward-compatible bare positional argument still accepted; startup banner logs active flags; man/man1/runchk.1 and man/man7/hcpcs-health-check.7 updated to reflect new interface.

### SHA256
```
1563211186d12a4932a46069f98b04bb7c59f40b4a8b0998aa0afc8a8b34cd45  process_health_v1.1.56.tar.xz
```

## v1.1.55
- chk_filesystem.sh: remove LV active+open check — LV state warnings are no longer reported; LVM section now checks PV allocatable flag and VG free space only.

### SHA256
```
d2c49c31d36ee64f1b36051c21d37ce214d8367e3c7418e7081182c2a91caa3b  process_health_v1.1.55.tar.xz
```

## v1.1.54
- chk_messages.sh: limit scope to last 30 days — entries older than the cutoff date are skipped in both error and warning passes (short-format "Mon DD" dates are converted to YYYY-MM-DD using current year, rolling back one year when log month exceeds current month); consolidate multiple journal files per node — all files mapping to the same node name are processed together in a single awk pass so only one screen summary line is emitted per node; remove log filenames from screen output (only brief per-node WARNING count lines and final totals appear on screen; full detail remains in health_report_messages.log).

### SHA256
```
d73c9099a315a68d76e5b497b7d53176b424c9fc54b82794685f6904f8cf0690  process_health_v1.1.54.tar.xz
```

## v1.1.53
- chk_messages.sh: reduce screen verbosity — per-error lines are now written to health_report_messages.log only; screen shows one brief WARNING line per affected node (unique pattern count and total occurrences); log file retains full per-node section (=== node ===), per-day deduplicated ERROR lines (date-only, no time), and per-node summary; final totals continue to print to both screen and log.

### SHA256
```
dccd95ee4d3df2846cf76ee273e1e9766da1204aa8851709eff49850dca21de6  process_health_v1.1.53.tar.xz
```

## v1.1.52
- Add man pages: hcpcs-health-check(7) five-step workflow overview; expand_hcpcs_support(1) full reference; gsc_prometheus(1) full reference; runchk(1) full reference; installed under /usr/local/share/man/man1/ and /usr/local/share/man/man7/.

### SHA256
```
5442604fcd22d8fa455a290a8a948528fbddca94e490264d952ded1b51ba7606  process_health_v1.1.52.tar.xz
```

## v1.1.51
- print_node_memory_summary.sh: add Section 2 — runtime memory pressure from collected free(1) output (*free*.out); per-node table (Total/Used/Avail/Avail%/SwapUsed); WARNING available <20% of total, CRITICAL <10%; WARNING any swap in use, CRITICAL swap >10% of total; unit auto-detection handles free -m (MiB integers), free -h (G/M/K/B suffixes), free -k (large KiB integers heuristic: >2,000,000); fallback for older free without "available" column (RHEL 6/7); results written to health_report_node_memory.log (picked up by runchk.sh issue aggregation); Section 1 lsmem hardware capacity unchanged (ref: free(1) man7.org; Red Hat RHEL8 monitoring memory usage; Red Hat KB 406773 /proc/meminfo; Brendan Gregg USE Method memory saturation).

### SHA256
```
b5b56cb8c174842d09b31611fb31262d350bae0f8c02c40469437e303217f252  process_health_v1.1.51.tar.xz
```

## v1.1.50
- chk_messages.sh: replace per-line error output with per-day deduplication — repeated journal error messages are now collapsed by (day, normalised message key) and reported as a single line with an occurrence count; sort order is day ascending, count descending within each day; message key normalisation strips volatile tokens before grouping: PIDs process[1234]→process[N], hex kernel addresses 0xffff...→0xN, numeric exit/error codes Exited(137)→Exited(N); summary updated to show unique pattern count and total occurrences separately; MSG_MAX_ERRORS limit removed (no longer needed); warning pass unchanged (individual lines written to messages_warn.log).

### SHA256
```
bd36ec9f1b902b51b2790646468c701c157d4f6477a109f5796e8eeecde8a3f4  process_health_v1.1.50.tar.xz
```

## v1.1.49
- Add chk_messages.sh: parses collected journald log files (*journal*.out) per node; classifies lines by syslog priority — ERROR (priorities 0–3: emerg/alert/crit/err patterns: error, failed, failure, BUG:, panic, oom-kill, emerg, crit:, Call Trace, segfault, I/O error, MCE hardware) are printed to screen and written to health_report_messages.log; WARNING (priority 4: warning/warn:, degraded, deprecated, timeout) written to messages_warn.log only; screen output capped at MSG_MAX_ERRORS (default 50) per node, full list always in log file (ref: journalctl(1) man7.org; Red Hat RHEL 8 Viewing and Managing Log Files; Red Hat KB Article 4177861).
- runchk.sh: wire in chk_messages.sh after chk_filesystem.sh.

### SHA256
```
26b64dfd701739c0f0e582b2263ff4376db235677f0e8cfec02d09ca2c3de1b2  process_health_v1.1.49.tar.xz
```

## v1.1.48
- Add chk_docker.sh: parses collected Docker diagnostics per node (*_dockerinfo_docker-v.out, docker-ps-a, inotify, ulimit-Ha); WARNING on Docker major version < 25 (EOL), exited/stale containers, inotify max_user_instances < 8192, numeric max locked memory hard limit (mlock constraint for Kafka/ES); raw output written to docker.log.
- Add chk_disk_perf.sh: parses collected iostat extended output (*iostat*.out); averages r/s, w/s, rkB/s, wkB/s, await, aqu-sz, %util across all intervals per device per node; WARNING %util >75%, CRITICAL >90%; WARNING await >20ms, CRITICAL >100ms; WARNING queue depth >=8 (ref: Red Hat RHEL 8 Performance Tuning Guide; Brendan Gregg USE method).
- Add chk_filesystem.sh: parses collected df (*_diskinfo_df-h*.out), lsblk (*_diskinfo_lsblk*.out), and LVM pvs/vgs/lvs (*_diskinfo_pvs/vgs/lvs*.out); WARNING filesystem Use% >75%, CRITICAL >90%; cross-node mount-point layout diff (missing/extra mounts flagged); LVM exceptions only: PVs not allocatable, VGs with <10% free, LVs not active+open (ref: Red Hat Managing File Systems; Red Hat Configuring and Managing Logical Volumes).
- runchk.sh: wire in chk_docker.sh, chk_disk_perf.sh, chk_filesystem.sh after chk_top.sh.

### SHA256
```
764ee3943b2e898f62ce0f5ba5b31413e090f594e28b8578583175e7e6ded742  process_health_v1.1.48.tar.xz
```

## v1.1.47
- Add chk_top.sh: parses collected top batch output files (top -b -d1 -n30); averages CPU fields (us/sy/id/wa) across all 30 iterations; thresholds for load average (warn >20, crit >40), CPU idle (warn <20%, crit <10%), iowait (warn >10%, crit >20%), memory used % (warn >80%, crit >90%), swap in use (warn), zombies (warn); raw output written to top.log (ref: man7.org/linux/man-pages/man1/top.1.html).
- runchk.sh: wire in chk_top.sh before chk_alerts.sh.

### SHA256
```
58c63c12636abaad2b8caf7f4442c74eef62c36e4be2523bdb23a8cc9795529c  process_health_v1.1.47.tar.xz
```

## v1.1.46
- chk_lshw.sh: log all raw lshw detail per node to lshw.log; print per-node breakdown to screen for each mismatch (WARNING prefix); add NOTICE advice for mixed CPU (standardise hardware, complete refresh before production), mixed memory (capacity imbalance risk), and mixed NICs (verify bonding/throughput consistency).

### SHA256
```
9939865cf624686d4d24dd717c848e9534d197644d43c3039ee9e9b3766482c7  process_health_v1.1.46.tar.xz
```

## v1.1.45
- Add chk_lshw.sh: parses collected lshw hardware inventory files; produces per-node table (memory, NICs, CPU model, sockets, DIMMs populated/total, disk); WARNING on mixed CPU models, memory sizes, or NIC counts across nodes (ref: linux.die.net/man/1/lshw).
- runchk.sh: wire in chk_lshw.sh before chk_chrony.sh.

### SHA256
```
73df393cc52a27cb686c44aefcc146f3c268db00717c78638e621bc4b788b5fb  process_health_v1.1.45.tar.xz
```

## v1.1.44
- Add chk_chrony.sh: checks chrony NTP source reachability across all cluster nodes; ERROR if any source unreachable or degraded (reach != 377); WARNING if valid sources < 4 (per RH #58025 and NTP.org §5.3.3 minimum); detailed raw output written to chronyc.log.
- runchk.sh: wire in chk_chrony.sh before chk_alerts.sh.

### SHA256
```
efd9db302465ba09b9456f3437766245fb20c4ca598e0472974e01601819683f  process_health_v1.1.44.tar.xz
```

## v1.1.43
- hcpcs_parse_partitions_map.sh: fix Partition Count using nodesLeaderFirst[] (all replica positions) instead of nodesLeaderFirst[0]; with replication factor 10 this caused counts to be 10× too high (e.g. 26190 instead of 2619).
- chk_partInfo.sh: print quarterly partition split growth to screen; all detail (yearly/quarterly/monthly/weekly) continues to be written to log file.

### SHA256
```
c40259857e32baafb1be06f6b4dfcb9b4ac9ab669f965c66b7eff9c3aa1ea27f  process_health_v1.1.43.tar.xz
```

## v1.1.42
- gsc_core.sh: uniform 10-char bracket labels for all log levels; add CRITICAL (bright red) and NOTICE (cyan) levels; ERROR is now bold red; all labels padded: [INFO    ] [NOTICE  ] [WARNING ] [ERROR   ] [CRITICAL] [ OK     ]; bump gsc_core version 1.9.0 → 1.9.1.
- gsc_core.sh: gsc_loga() routes WARNING/ERROR/CRITICAL/NOTICE/INFO: prefixes through _gsc__log_line for consistent colored bracket output; raw prefix stripped from screen display.
- gsc_core.sh: log2()/log2a() legacy HCPCS functions route stdout through _gsc__log_line INFO for uniform screen output.
- chk_metrics.sh: replace bare echo "ERROR: ..." with gsc_log_error for consistent formatting.

### SHA256
```
be3c470b71209fb6447fdbb903fcf8b1c28bd8d157f8accc6b59124659e34223  process_health_v1.1.42.tar.xz
```

## v1.1.41
- Terse display: runchk.sh now shows only high-level summary and issues on screen; all detail data (partition tables, service lists, split growth breakdown, per-node thresholds) is written to log files only.
- gsc_core.sh: change gsc_loga() so that when _output_file is set, detail lines go to file only; WARNING/ERROR/CRITICAL/NOTICE/INFO: prefixed lines still echo to screen.
- chk_partInfo.sh: separate partition-per-node table from its label so table data goes to file only.
- hcpcs_parse_partitions_map.sh: remove echo/paste of partition count table (data already in log file); change "Created" message to gsc_log_info.
- hcpcs_parse_partitions_state.sh: replace plain echo calls with gsc_log_info.
- parse_instances_info.sh: replace plain echo calls with gsc_loga/gsc_log_info so they go to file only or display as progress.

### SHA256
```
15213d6da89ffefc4e672b43b78e523a48581d7821204fa4901c850a6a3a816e  process_health_v1.1.41.tar.xz
```

## v1.1.40
- Fix hcpcs_parse_partitions_map.sh: deduplicate partition entries by partition ID before counting (partition map is built from 10 files; without deduplication counts were 10× too high, e.g. 26190 instead of 2619).
- Fix chk_cluster.sh: add gsc_rotate_log at startup so health_report_cluster.log is cleared on each run (missing rotation caused every line to be duplicated in the final issue summary).
- Add print_node_os_summary.sh: source os.conf (if present) and warn when any node group is running an OS version older than _current_os.
- Add os.conf: configurable current OS version reference (_current_os="8.10").

### SHA256
```
5fded9c46e8a7cc6a8c7c05d23f4442f54464223bc16d06d05480af8463a6dcf  process_health_v1.1.40.tar.xz
```

## v1.1.39
- Refactor: standardize all user-defined variables to `_lowercase_underscore` prefix across 23 scripts (all chk_*.sh, partition/data scripts, runchk.sh, gsc_grafana.sh, hcpcs_lib.sh, healthcheck.conf).
- Extend gsc_core.sh with new shared helpers: `gsc_loga` (tee to log + stdout), `gsc_log_debug` (conditional debug), `gsc_find_file`, `gsc_is_empty`, `gsc_is_number`, `gsc_is_float`, `gsc_is_json`; bump version 1.8.31 → 1.9.0.
- Consolidate duplicated helper functions (debug, loga, isEmpty, isNumber, isFloatNumber, progress, find_file_by_shortname) from individual scripts into gsc_core.sh; remove duplicates from chk_collected_metrics.sh, chk_metrics.sh, chk_buckets.sh, chk_snodes.sh, parse_instances_info.sh.
- Fix get_partition_info.sh: add missing gsc_core.sh sourcing (script called gsc_truncate_log without sourcing the library).

### SHA256
```
7f51e09107fa2d3bae5acf262572c8120cd182e1f347ae4c2068e664766b454b  process_health_v1.1.39.tar.xz
```

## v1.1.38
- Add chk_partInfo.sh: chk_partition_split_growth() function; finds all *splitpartition.json files under the log directory, deduplicates events by parentId across multiple collection runs, and reports partition splits per week (top 10 busiest), month, quarter, and year.

### SHA256
```
bb0b0080c9330f6eb6ef2675c71405b04d99f6806a063fb3a0531a793516bc02  process_health_v1.1.38.tar.xz
```

## v1.1.37
- Fix runchk.sh: add CRITICAL to issue summary grep so CRITICAL-level findings (e.g. partition count) are counted and listed in the final report.

### SHA256
```
5c6f11208a03bc6abbfe1cdb371e9c3b703f53a1429ad7f63c919dd18be641b7  process_health_v1.1.37.tar.xz
```

## v1.1.36
- Fix runchk.sh: wire chk_partInfo.sh into the main run sequence after get_partition_tool_info.sh so partition count and split threshold checks appear in the issue summary.
- Fix chk_partInfo.sh: change state-file completeness guard from exit to warning so partition count and split threshold checks run even when state data is incomplete.

### SHA256
```
1311868ab210de65dd0c4182423b3be7b5a4134f3c830ddccdc11d3ead167f7a  process_health_v1.1.36.tar.xz
```

## v1.1.35
- Fix chk_partInfo.sh: add partition split threshold check; finds all *split*.out files under the log directory, deduplicates across multiple collection runs, sorts by service and threshold, and reports each node's configured split size with the largest value highlighted.

### SHA256
```
686206e7e73021ff193860f9649ca14f346fd4cc1e4fab943e878c44cbce45f9  process_health_v1.1.35.tar.xz
```

## v1.1.34
- Fix chk_partInfo.sh: align partition-per-node severity labels to spec (normal <1000 prints OK, high >1000 WARNING, dangerous >1500 DANGEROUS, critical >2000 CRITICAL); add per-node IP and count to each violation message; fix typo EXTREMLY → EXTREMELY.
- Fix hcpcs_hourly_alerts.json A00012: raise Error threshold from >1500 to >2000 (critical); update Description to document all four severity levels; add comment noting dangerous (>1500) is checked offline by chk_partInfo.sh.

### SHA256
```
6dbce1e9da0714461d86a0b017c8906a7cab0a59fd498f6460b1f1891c3591a5  process_health_v1.1.34.tar.xz
```

## v1.1.33
- Add chk_service_placement.sh: detect data-plane services (Metadata-Gateway, S3-Gateway, Data-Lifecycle) co-located on master nodes (those running Service-Deployment); reports each violation in red via gsc_log_error with advice to move the service off the master.
- Update runchk.sh: call chk_service_placement.sh after prep_services_instances.sh; violations are included in the final issue summary.

### SHA256
```
c0f55dd9584b944389bf5f76a7c3592a3b30da74080e9d43d44c75ee202fbf2f  process_health_v1.1.33.tar.xz
```

## v1.1.32
- Fix hcpcs_parse_partitions_map.sh: add `.[] |` before `.entryMapping` in all four jq queries; partitionMap.json is a slurped array of N documents so indexing `.entryMapping` on the array root produced "Cannot index array with string" errors.
- Fix chk_metrics.sh: source gsc_core.sh and replace manual `mv ... .bak` rotation in setLogFile() with gsc_rotate_log (2 timestamped backups); remove redundant pre-rotation block before setLogFile call.

### SHA256
```
1276262438a0e76df8548da072b47472b6a561f4f467dab53babe3d9f73ae782  process_health_v1.1.32.tar.xz
```

## v1.1.31
- Fix gsc_core.sh (gsc_check_extract_space): guard at line 525 checked _fs_total was numeric but not non-zero; division at line 531 would crash with an arithmetic error on filesystems where df reports 0 total (e.g. unlimited tmpfs). Add -ne 0 check, matching the existing guard in sibling gsc_print_space_estimate.

## v1.1.30
- Fix services_sh_25/coordination.sh, services_sh_25/data-lifecycle.sh: missing newline at end of file (POSIX violation); _26 counterparts already had the trailing newline.

### SHA256
```
5d25f159c7538089a9e609de587f4a0ecc572ab750820eb57d97e179e712c390  process_health_v1.1.30.tar.xz
```

## v1.1.29
- Fix generate_healthcheck.sh: _cs_version auto-detection ran under set -euo pipefail with a misplaced redirect; script aborted at startup if chk_cluster.sh was not in PATH or failed. Move 2>/dev/null inside the subshell and add || true to make auto-detection non-fatal.
- Fix generate_healthcheck.sh: _prom_time_stamp never initialised; write_full_config() caused an unbound variable abort under set -u when -P was not passed. Initialise to empty string.
- Fix runchk.sh: "issuess:" typo in user-facing log output.

### SHA256
```
88912e3ac85fd4ef21291d5dc5ace35d1bbd8a32f4ac9419138e1edb2f61e483  process_health_v1.1.29.tar.xz
```

## v1.1.28
- Fix parse_instances_info.sh: -s flag set INPUT_SHORTNAME_FILE (typo) instead of INPUT_FILE_SHORTNAME; shortname override had no effect and the script always searched using the default filename.
- Fix collect_metrics.sh: convert AUTH from a word-split string to a proper bash array so the curl -u flag and value are separate array elements without relying on unquoted word splitting.

### SHA256
```
edc732cab45ad68dda59979949fd2447c665932abd932d017cddf235de55b47d  process_health_v1.1.28.tar.xz
```

## v1.1.27
- Fix collect_metrics.sh: AUTH built as "user:pass" without the curl -u flag; curl received credentials as a positional URL argument, silently breaking authentication. Prepend -u so the flag+value pair is correct.
- Fix parse_instances_info.sh: $clusterName referenced in log header but never assigned; always expanded to empty string. Replace with $INPUT_JSON_FILE.
- Fix chk_services_memory.sh: -f and -F flags parsed into INPUT_FILE_SERVICE / INPUT_FILE_NODE but those variables were never read; full-path override silently did nothing. Initialise vars and wire them into the file-finding logic.

### SHA256
```
225d58de3a02175f2dc050b6c7914d71f234508a7d5d4a6f8aaf5c84632a0737  process_health_v1.1.27.tar.xz
```

## v1.1.26
- Fix chk_collected_metrics.sh, chk_metrics.sh, collect_metrics.sh: replace let num_queries=0 with plain assignment; let returns exit code 1 when the result is 0, which would kill the script under errexit.
- Fix Makefile: add --exclude='*.tar.xz' --exclude='*.sha256' to the bundle target so previously built archives are not included in new bundles.

### SHA256
```
127f12c192787db5c92fd7cd72027f529fba3f748fc7e6917f17c2c2ec17e17c  process_health_v1.1.26.tar.xz
```

## v1.1.25
- Fix services_sh_25/data.sh, services_sh_26/data.sh: quote $TOMCAT_TMP in rm -rf and mkdir -p to prevent word splitting if SERVICE_DATA_DIR is empty.
- Fix dls_get_all_logs.sh: add xargs -d '\n' so filenames with spaces are not word-split when concatenating log files.

### SHA256
```
23864487bbdff6c9660a387b55bb01847ed8216fb256cc9b45712bd0230e09e8  process_health_v1.1.25.tar.xz
```

## v1.1.24
- Fix hcpcs_parse_partitions_map.sh: replace deprecated egrep with grep -E.
- Fix hcpcs_parse_partitions_state.sh: add -r to read to prevent backslash mangling in property file lines.
- Fix dls_get_all_logs.sh: add explicit . path to find for portability.

### SHA256
```
18b0e6e23055992f4eed01bccc5091d23c22ad0c8a4b8ed7e2e89239cc682820  process_health_v1.1.24.tar.xz
```

## v1.1.23
- Fix services_sh_25/service-funcs.sh: shebang was on line 4 (after a comment) instead of line 1; moved to first line so bash recognises it correctly.
- Fix chk_metrics.sh: add missing o: to getopts string so -o OUTPUT_FILE_PREFIX flag is reachable.
- Fix chk_metrics.sh: unquoted values+=($value) replaced with values+=("$value") to prevent word splitting.
- Fix detect_app_per_bucket.sh: printf '%*s' "$nspaces" missing second argument; add empty string so width is applied correctly.
- Fix dls_get_all_logs.sh: add || exit 1 guards to pushd, cd, and popd; replace fragile `ls -d */` with glob; fix ${dirname} (unassigned) to ${ALL_DLS_DIR} so the output directory is correctly skipped during iteration.
- Fix services_sh_25/rabbitMQServer.sh, services_sh_26/rabbitMQServer.sh: quote erlang cookie subshell in echo to prevent word splitting; split export RABBITMQ_NODENAME to avoid masking exit code; split local val assignment to avoid masking exit code; replace backtick with $() and quote erl version subshell.
- Fix services_sh_25/common.sh, services_sh_26/common.sh: split local TIMESTAMP assignment to avoid masking exit code.

### SHA256
```
0c9d62df8a4ccdfd14cb33df435b822906a20d98f1c910818f0e9b04135b1a73  process_health_v1.1.23.tar.xz
```

## v1.1.22
- Fix chk_collected_metrics.sh: unquoted values+=($value) replaced with values+=("$value") to prevent word splitting on metric values containing spaces.
- Fix chk_collected_metrics.sh: remove permanently dead elif branch testing value_minmax_json (assignment was commented out; branch could never execute).
- Fix parse_partInfo_keyspaces.sh: add || exit 1 guard to cd so script fails clearly if directory argument is invalid.
- Fix services_sh_25/cassandra.sh, services_sh_26/cassandra.sh: split export CASSANDRA_DATA_HOME=$(escape_spaces ...) into assign then export to avoid masking subshell exit code.
- Fix services_sh_25/chronos.sh, services_sh_26/chronos.sh: quote $($SERVICE_TOOLS_DIR/localIp.sh) in exec args to prevent word splitting.

### SHA256
```
109480edcb6ff25fde84ea5ddce053c128c1acbd7af8049dc34bbbdfa12adffd  process_health_v1.1.22.tar.xz
```

## v1.1.21
- Fix gen_collection_def.sh, gen_telemetry_def.sh: mv used unassigned $output_file instead of $log_file for backup — backup was silently written to wrong path.
- Fix services_sh_25/rabbitMQServer.sh, services_sh_26/rabbitMQServer.sh: grep -v used $RABBIT_ADMIN_USER (unassigned) instead of $RABBITMQ_ADMIN_USER — admin credentials were not redacted from logged config output.

### SHA256
```
99a30a1e62d8cb258f77f45ad3a699fc5d896ad1a7818b1d8f176f800ab8897f  process_health_v1.1.21.tar.xz
```

## v1.1.20
- Fix gsc_core.sh: add * fallback to getOptions() to warn and exit on unknown flags.
- Fix detect_app_per_bucket.sh: replace let max=$2 with parameter expansion guard to fail clearly on missing argument.
- Fix parse_instances_info.sh: remove duplicate d) case in getopts (dead code); remove duplicate d from getopts string.
- Fix print_node_os_summary.sh: add :-0 default to associative array lookup inside $(( )) to guard against unset key.
- Fix chk_cluster.sh, cp_all.sh: add missing #!/usr/bin/env bash shebang.
- Fix services_sh_25/common.sh, services_sh_25/service-funcs.sh, services_sh_26/common.sh, services_sh_26/service-funcs.sh: add missing #!/usr/bin/env bash shebang.

## v1.1.19
- Fix dls_log_parse.sh: unclosed $(...) on all awk substitutions, unclosed " on echo, and unclosed (( on jobs++ — script was entirely broken and could not execute.
- Fix gsc_core.sh: guard against divide-by-zero on _fs_total in gsc_print_space_estimate.
- Fix gsc_grafana.sh: [[ -n "_url" ]] was testing a literal string instead of $\_url — download branch now correctly gated.
- Fix chk_metrics.sh: string < comparison on epoch integers replaced with -lt.
- Fix chk_metrics.sh: echo "mycmd=${mycmd[@]}" array re-splitting; use ${mycmd[*]}.
- Fix collect_metrics.sh: string < comparisons on epoch integers replaced with -lt.
- Fix collect_metrics.sh: echo "mycmd=${mycmd[@]}" array re-splitting; use ${mycmd[*]}.
- Fix chk_partInfo.sh: string > comparison on numeric error count replaced with -gt.
- Fix dls_get_all_logs.sh: shebang #/bin/bash corrected to #!/bin/bash.
- Fix kafka-server-start.sh (services_sh_25 + services_sh_26): quote "$@" in exec to prevent argument re-splitting.

## v1.1.18
- Bump version to v1.1.18.
- Tag v1.1.17 closed; v1.1.18 marked as latest release.

### SHA256
```
217af179a296eb989ac8dc2a7483500339ceb21e8c37d1bc9d5a70dce4430006  process_health_v1.1.18.tar.xz
```

## v1.1.17
- Rewrite README.md with full usage, configuration, script reference, and partition growth tool documentation.
- Update Makefile to derive bundle name from VERSION file (produces process_health_<version>.tar.xz).
- Consolidate gsc_library.sh into gsc_core.sh as the single source of truth for all shared functions; gsc_library.sh retained as a compatibility shim. All scripts updated to source gsc_core.sh directly.

### SHA256
```
b4f60694c4753b482da72bef5a92b2c473b49156c17f7b4deb0470b27da6343c  process_health_v1.1.17.tar.xz
```

## v1.1.16
- Fix bash syntax error in partition artifact parser logging; use gsc_rotate_log() + tee with clean newlines.
- Partition parser logs rotated with keep=2 via unified function.

## v1.1.15
- Add unified log rotation helpers: gsc_rotate_log() and gsc_truncate_log() (keep 2 backups).
- Update gsc_library.sh to rotate logs instead of single .bak.
- Replace direct log truncation (': > file') in scripts with gsc_truncate_log for consistent retention.

## v1.1.14
- Add retention cleanup for partition parser logs: keep only 2 timestamped backups per log.

## v1.1.13
- Add automatic timestamped backup of partitionMap_parse.log and partitionState_parse.log before overwrite.

## v1.1.12
- Stream partition parser output to screen and save logs via tee:
  - supportLogs/partitionMap_parse.log
  - supportLogs/partitionState_parse.log
- Selfcheck now verifies 'tee' dependency.

## v1.1.11
- Ensure gsc_prep_partition_artifacts_and_parse runs partition map parser with mp-preference and prints output to screen.

## v1.1.10
- Update partition prep to write artifacts under supportLogs/: partitionMap.json, partitionState.json, partitionStateProperties.txt.
- Seed properties extracted from *seed*.json into supportLogs/partitionStateProperties.txt.
- Map parser prefers hcpcs_parse_partitions_mp.sh if present, else hcpcs_parse_partitions_map.sh.

## v1.1.9
- Fix partition parser execution paths: call parsers via bundle directory instead of current working directory.
- Clean up warning text (no duplicate '(or ...)').

## v1.1.8
- Remove all residual mp references (use hcpcs_parse_partitions_map.sh only).
- Add selfcheck.sh and run it at start of runchk.sh.
- Flatten release: ZIP contains full source tree (no nested tar).

## v1.1.7
- Simplify partition parser log message to reference hcpcs_parse_partitions_map.sh only.

## v1.1.6
- Use hcpcs_parse_partitions_map.sh as primary partition map parser (fallback to hcpcs_parse_partitions_mp.sh).

## v1.1.5
- Fix partition parser invocation: use hcpcs_parse_partitions_mp.sh and ensure partition parser scripts are executable; add fallback to *_map.sh.

## v1.1.4
- Fix gsc_require not found by ensuring bundle-local gsc_core.sh is sourced and adding gsc_require helper.

## v1.1.2
- Add partition JSON prep function (map/state) and helper script.

# Changelog

## v1.0.12 - Core runtime + Prometheus unification

- Add `gsc_core.sh` core runtime (logging, dependency checks, safe tar extraction, container helpers).
- Add `gsc_prometheus.sh` unified Prometheus snapshot extractor/runner.
- Keep legacy wrappers `gsc_container_prometheus.sh` and `gsc_docker_prometheus.sh`.
- Default Prometheus image set to fully-qualified `docker.io/prom/prometheus:latest` to avoid Podman short-name registry errors.
- Add Makefile + GitHub Actions CI workflow for `bash -n` + `shellcheck`.

## v1.0.11 - JSON helper fix

- Fix stray anonymous function in `hcpcs_lib.sh` that caused syntax errors.
- Use `hcpcs_json_body_from_file()` + `hcpcs_json_is_valid()` for safe JSON parsing of partition map files.
