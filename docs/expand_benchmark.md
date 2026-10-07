# Support Bundle Expansion Benchmark

`benchmark_expand_hcpcs_support.sh` runs a repeatable benchmark matrix for
`expand_hcpcs_support.sh` against a single support bundle archive.

## Basic Run

```bash
./benchmark_expand_hcpcs_support.sh \
  -f /ci/05304447/supportLogs_2026-08-24_12-00-00_bundle.tar.xz \
  -n 3
```

The harness derives the extraction directory using the same filename rules as
`expand_hcpcs_support.sh`, removes that directory before each run, disables
progress output noise, and captures:

- the full `expand_hcpcs_support.sh` output for each run
- `/usr/bin/time -v` output for each run
- `summary.csv` with wall time and script timing fields

## Variants

The default matrix is:

| Variant | Purpose |
|---------|---------|
| `safe_auto` | Default safe extraction with tar path validation and `xz -T0`. |
| `trusted_auto` | Skips validation with `--trust-archive`; useful for trusted local bundles. |
| `trusted_t1` | Skips validation and forces `xz -T1`. |
| `trusted_t4` | Skips validation and forces `xz -T4`. |
| `trusted_t0` | Skips validation and forces `xz -T0`. |

## Options

```bash
./benchmark_expand_hcpcs_support.sh -f BUNDLE.tar.xz [options]
```

| Option | Description |
|--------|-------------|
| `-f`, `--file PATH` | Support bundle archive to benchmark. |
| `-n`, `--runs N` | Repetitions per variant. Default is `3`. |
| `-o`, `--out-dir DIR` | Output directory. Default is `./bench_expand_YYYYMMDD_HHMMSS`. |
| `--keep-extracts` | Do not remove extracted output between runs. Mostly for debugging; it makes timing comparisons invalid after the first run because extraction will be skipped. |
| `--` | Pass remaining arguments through to `expand_hcpcs_support.sh`. |

## Reading Results

Start with `summary.csv`. Important columns:

| Column | Meaning |
|--------|---------|
| `wall_seconds` | End-to-end elapsed time from `/usr/bin/time -v`. |
| `extract_seconds` | Script timing for the extraction stage. |
| `validation_seconds` | Time spent listing and validating tar members. `NA` for trusted variants. |
| `total_seconds` | Script timing for the whole support-log handling function. |
| `log` | Per-run `expand_hcpcs_support.sh` output. |
| `time_log` | Per-run `/usr/bin/time -v` output. |

Compare medians or averages across at least three runs. One run can be skewed by
filesystem cache, background I/O, or CPU contention.

## Interpreting xz Thread Results

Each run logs a line like:

```text
xz parallelism: 1 block(s), size metadata=no; decompression may be effectively single-threaded.
```

`xz -T0` helps only when the archive has multiple blocks and block size metadata.
If the log says `1 block` or `size metadata=no`, changing `--xz-threads` will
usually have little effect. In that case, the useful comparisons are:

- `safe_auto` versus `trusted_auto`, to measure validation overhead
- wall time versus `extract_seconds`, to see whether setup/scanning matters
- `/usr/bin/time -v` filesystem I/O fields, to see whether disk throughput is the bottleneck

## Using the Data

For trusted internal bundles where speed matters, use the fastest trusted variant
that is stable across repeated runs:

```bash
./expand_hcpcs_support.sh \
  -f /path/to/supportLogs_2026-08-24_12-00-00_bundle.tar.xz \
  --no-healthcheck \
  --trust-archive \
  --xz-threads 0 \
  --progress never
```

For untrusted or externally supplied archives, keep the safe default validation
path even if it is slower.
