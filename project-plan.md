# Repository Guidelines

## Project Structure & Module Organization

This repository is a Bash-first health-check toolkit for HCP Cloud Scale support bundles and Prometheus snapshots. Top-level `chk_*.sh` scripts implement individual checks, while orchestration lives in `runchk.sh`, `gsc_healthcheck.sh`, `gsc_prometheus.sh`, and `gsc_grafana.sh`. Shared shell helpers belong in `gsc_core.sh`, `gsc_library.sh`, or `hcpcs_lib.sh` rather than being duplicated. Go utilities are split between top-level helpers (`gsc_calc.go`, `gsc_vault.go`) and module directories such as `hcpcs_alertengine/`, `hcpcs_db/`, `partition_growth/`, `parse_instances/`, and `chk_snodes/`. Documentation is in `README.md`, `docs/`, and `man/`; dashboard assets are in `DashBoards/` and `dashboards/`.

## Build, Test, and Development Commands

- `./selfcheck.sh`: validates required tools and expected files before local use.
- `make bash-n`: runs `bash -n` over every `*.sh` file.
- `make lint`: runs `shellcheck` on shell scripts when installed.
- `make test`: runs the repository regression checks and `go test ./...` in `hcpcs_alertengine/`.
- `make bundle`: rebuilds optional Go helpers when `go` is available and creates `process_health_<VERSION>.tar.xz`.
- `cd partition_growth && make all`: rebuilds partition-growth binaries.

## Coding Style & Naming Conventions

Use Bash with `#!/usr/bin/env bash`, `set` options appropriate to the script, quoted variable expansions, and `local` variables inside functions. Keep user-facing summaries concise and write operational detail to logs. New check scripts should follow the existing `chk_<area>.sh` pattern; tracked regression scripts should use `regression_<feature>.sh`. Centralize common logic in `gsc_core.sh` to keep behavior consistent. Format Go code with `gofmt`.

## Testing Guidelines

Run `make bash-n`, `make lint`, and `make test` before submitting changes. Add focused regression tests beside existing top-level test scripts when changing shell behavior. For Go modules, run `go test ./...` inside the affected module directory. Integration scripts such as `test_battery.sh` and `test_healthcheck.sh` expect CI-style support-log directories and may require `sudo`, Docker, or Podman.

## Commit & Pull Request Guidelines

Recent commits use short, imperative subjects such as `Fix datasource test and bump version to v1.4.4`. Keep commits focused, mention version or changelog updates when applicable, and avoid committing generated support logs, archives, or sensitive customer data. Pull requests should describe the behavior change, list validation commands run, link related issues or service requests, and include screenshots only for dashboard or report-output changes.

## Security & Configuration Tips

Treat support bundles, logs, vaulted credentials, and local paths as sensitive. Review diffs for secrets before commit. Use `healthcheck.conf.example` as the template for configuration changes, and update `VERSION`, `README.md`, changelog, docs, or man pages when behavior or release packaging changes.
