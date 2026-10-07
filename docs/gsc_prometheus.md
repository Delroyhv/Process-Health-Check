# NAME

gsc_prometheus.sh - extract a Prometheus snapshot or pslice and run it in Docker
or Podman

# SYNOPSIS

**sudo gsc_prometheus.sh** **-s** *SR* **-c** *CUSTOMER* **-f** *PSNAP*
**-b** *BASEDIR* \[**options**\]

# DESCRIPTION

**gsc_prometheus.sh** extracts a Prometheus snapshot archive
(*psnap\_\*.tar.xz*) into a working directory and starts a Prometheus
container (using Docker or Podman, auto-detected) that serves the
snapshot data.

It automatically selects the lowest free TCP port in the range
**9090–9200** by scanning ports already bound by the system and mapped
to running containers. The following ports are always excluded as they
are reserved for common exporters: **9093** (Alertmanager), **9100**
(node_exporter), **8080** (generic HTTP), **9115** (blackbox_exporter),
**9116** (SNMP exporter), **9104** (mysqld_exporter).

When the container starts successfully the selected port is printed:

>     [ OK  ] Prometheus for CUSTOMER/SR started on port PORT.

If a *healthcheck.conf* file is found in the same directory as the
snapshot file, **\_prom_port** is automatically updated to the selected
port. If no *healthcheck.conf* is present, note the port and supply it
to **expand_hcpcs_support.sh --healthcheck-only -u -p *PORT*** before
running **runchk.sh**. See **hcpcs-health-check**(7).

The container is named *gsc_prometheus_CUSTOMER_SR_PORT* and is started
with **--rm** so it is removed automatically when stopped unless
**--keep-container** is given.

# OPTIONS

## Required

**-c**, **--customer** *NAME*
Customer name. Used to construct the container name and the working
directory path under *BASEDIR*.

**-s**, **--service-request** *SR*
Service request or case number. Combined with *CUSTOMER* to form the
unique working directory and container name.

**-f**, **--snapshot-file** *PATH*
Path to the Prometheus snapshot archive (*psnap\_\*.tar.xz*) or pslice archive
(*.pmc.tar.gz*). Must be an existing file.

**-b**, **--base-directory** *PATH*
Base directory under which per-customer working directories are created.
If it does not exist it will be created. The final data path is
*BASEDIR/CUSTOMER/SR/prom/data*.

## Optional

**-C**, **--config-file** *PATH*
Key=value config file. Supports the same keys as the CLI options:
*customer*, *service_request*, *snapshot_file*, *base_directory*,
*min_port*, *max_port*, *exclude_ports*, *engine*, *image*, *promtool*,
*pslice_push*, *pslice_tsdb*, *pslice_mode*, *pslice_workers*, and *timings*.
CLI options take precedence over config file values.

**--engine auto\|docker\|podman**
Force the container engine. Default: **auto** (prefers Docker if both
are present).

**--image IMAGE**
Prometheus container image to use. Default:
*docker.io/prom/prometheus:latest*

**--promtool PATH**
Path to the Prometheus *promtool* binary used when **--snapshot-file** is a pslice
archive. Defaults to *promtool* from *PATH* or **GSC_PROMTOOL**.

**--pslice-push PATH**
Path to *pslice_push.sh* used for shell pslice-to-TSDB assembly. Defaults to a copy
beside **gsc_prometheus.sh** or **GSC_PSLICE_PUSH**.

**--pslice-mode shell|direct**
Select pslice assembly mode. **shell** preserves the existing *pslice_push.sh*
path. **direct** calls *pslice_tsdb* and writes Prometheus TSDB blocks directly.
Default: **shell**.

**--pslice-tsdb PATH**
Path to *pslice_tsdb* used when **--pslice-mode direct** is selected. Defaults to
**GSC_PSLICE_TSDB**, a copy beside **gsc_prometheus.sh**, or *pslice_tsdb* in
**PATH**.

**--pslice-workers N**
Number of parallel pslice workers. In direct mode this defaults to **16** when
not specified. In shell mode the helper keeps its own default.

**--timings**, **--no-timings**
Enable or disable timing lines for major stages, including port scan, space
check, pslice assembly or psnap extraction, config write, recursive permission
updates, port selection, container start, and total runtime. Timings are enabled
by default.

**--replace**
Remove any existing container with the same name before starting.

**--keep-container**
Start the container without **--rm**; the container persists after it is
stopped.

**--min-port N**
Lowest port to consider. Default: *9090*

**--max-port N**
Highest port to consider. Default: *9200*

**--exclude-port N**
Exclude an additional port from selection. May be repeated.

**-e**, **--estimate**
Check available disk space before extracting and warn or abort if
insufficient.

**--estimate-only**
Print space estimate and exit without extracting or starting the
container.

**--prepare-only**
Prepare the Prometheus data directory and config file, then exit before port
selection and container startup. Use this for extraction and pslice assembly
timing tests.

**--no-space-check**
Disable free-space checking even when **-e** was given.

**--debug**
Enable verbose diagnostic output.

**--no-color**
Disable ANSI colour output.

**--version**
Print the script version and exit.

**-h**, **--help**
Print a usage summary and exit.

# EXIT STATUS

**0**
Container started successfully.

**1**
A required argument was missing, the snapshot file was not found, no
free port was available, or the container failed to start.

# ENVIRONMENT

**GSC_LIB_PATH**
Override the path to *gsc_core.sh* (default: same directory as the
script).

**GSC_PROM_LOG_DIR**
Override the directory used to store the last-used-port file. Default:
*/var/log/gsc_prometheus*

**GSC_PSLICE_MODE**
Default pslice assembly mode, **shell** or **direct**.

**GSC_PSLICE_TSDB**
Default *pslice_tsdb* path for direct pslice assembly.

**GSC_PROM_TIMINGS**
Set to **0** to disable timing lines by default.

# FILES

*BASEDIR/CUSTOMER/SR/prom/data/*
Extracted snapshot data directory. Mounted into the container as
*/prometheus*.

*BASEDIR/CUSTOMER/SR/prom/prometheus.yml*
Minimal Prometheus configuration written by the script.

*/var/log/gsc_prometheus/v*VERSION*/last_used_port.txt*
Records the last allocated port so subsequent invocations start scanning
from the next port rather than 9090.

*BASEDIR/CUSTOMER/SR/prom/data/* for pslice input
Prometheus TSDB blocks assembled from the pslice archive.

# EXAMPLES

## Basic invocation (Step 3 of workflow)

    sudo gsc_prometheus.sh \
        -s 05304447 \
        -c AcmeCorp \
        -f psnap_2026-Jul-04_12-53-12.tar.xz \
        -b /opt/prom_instances

## Force Podman and a specific port range

    sudo gsc_prometheus.sh \
        -s 05304447 -c AcmeCorp \
        -f psnap_2026-Jul-04_12-53-12.tar.xz \
        -b /opt/prom_instances \
        --engine podman --min-port 9150 --max-port 9160

## Check space before extracting a large snapshot

    sudo gsc_prometheus.sh \
        -s 05304447 -c AcmeCorp \
        -f psnap_2026-Jul-04_12-53-12.tar.xz \
        -b /opt/prom_instances --estimate-only

## Replace an existing container for the same SR

    sudo gsc_prometheus.sh \
        -s 05304447 -c AcmeCorp \
        -f psnap_2026-Jul-04_12-53-12.tar.xz \
        -b /opt/prom_instances --replace


## Load a pslice archive with the existing shell path

    sudo gsc_prometheus.sh \
        -s 00000000 -c AcmeCorp \
        -f cluster.example.pmc.tar.gz \
        -b /opt/prom_instances \
        --promtool /opt/sdt/diagtools/promtool \
        --pslice-workers 12

## Prepare a pslice archive with the direct TSDB path

    sudo gsc_prometheus.sh \
        -s 00000000 -c AcmeCorp \
        -f cluster.example.pmc.tar.gz \
        -b /opt/prom_instances \
        --pslice-mode direct \
        --pslice-tsdb /opt/sdt/diagtools/pslice_tsdb \
        --pslice-workers 16 \
        --prepare-only

## Start Prometheus from a pslice archive with the direct TSDB path

    sudo gsc_prometheus.sh \
        -s 00000000 -c AcmeCorp \
        -f cluster.example.pmc.tar.gz \
        -b /opt/prom_instances \
        --pslice-mode direct \
        --pslice-tsdb /opt/sdt/diagtools/pslice_tsdb \
        --pslice-workers 16 \
        --replace

## Decode a running psnap with diagpsnapdecoder

Start Prometheus from a psnap first, note the selected port, then run:

    /opt/sdt/diagtools/diagpsnapdecoder \
        -c 127.0.0.1 \
        -n PORT \
        -e 2026-07-31T16:34:42Z \
        -i 480 \
        -s 60 \
        -k http \
        -p psnap_info_00000000

`diagpsnapdecoder` reads from the running Prometheus endpoint; it does not unpack
`psnap_*.tar.xz` directly.

# BENCHMARK METHOD

Use **--prepare-only** to measure data preparation without starting a container. Use a fresh base directory for each run.

## Direct PMC preparation

    export PMC_FILE=/ci/<case>/logs/<cluster>_<timestamp>.pmc.tar.gz
    export PSLICE_TSDB=/home/dablake/src/advanced_diag_and_helpers/bin/pslice_tsdb
    export BASE_DIR=/tmp/gsc_prometheus_validate_direct

    sudo -n gsc_prometheus.sh \
        -c Validation \
        -s 00000000 \
        -f "$PMC_FILE" \
        -b "$BASE_DIR" \
        --pslice-mode direct \
        --pslice-tsdb "$PSLICE_TSDB" \
        --pslice-workers 16 \
        --prepare-only \
        --no-color

For worker comparisons, rerun with only **--pslice-workers** changed. The sampled
48-chunk PMC archive was faster with **16** workers than with **24** workers.

## Full direct PMC startup

Omit **--prepare-only** to include port selection and container startup:

    sudo -n gsc_prometheus.sh \
        -c Validation \
        -s 00000000 \
        -f "$PMC_FILE" \
        -b "$BASE_DIR" \
        --pslice-mode direct \
        --pslice-tsdb "$PSLICE_TSDB" \
        --pslice-workers 16 \
        --replace \
        --no-color

Then check readiness with the selected port:

    curl -sS http://127.0.0.1:PORT/-/ready

Stop the validation container after the readiness check.

## Psnap preparation

    export PSNAP_FILE=/ci/<case>/logs/psnap_<timestamp>.tar.xz
    export BASE_DIR=/tmp/gsc_prometheus_validate_psnap

    sudo -n gsc_prometheus.sh \
        -c Validation \
        -s 00000000 \
        -f "$PSNAP_FILE" \
        -b "$BASE_DIR" \
        --prepare-only \
        --no-color

## Validation commands

    sudo -n /opt/sdt/diagtools/promtool tsdb analyze "$BASE_DIR/Validation/00000000/prom/data"
    du -sh "$BASE_DIR/Validation/00000000/prom/data"

Record the script timing lines, chunk count, output size, block count, sample
total, and *promtool* result for every run.

# PERFORMANCE NOTES

For PMC input, direct TSDB assembly is the primary optimization path. It avoids
OpenMetrics intermediates and per-chunk *promtool* block creation. Keep shell
mode available for compatibility checks until direct block-shape differences are
accepted for the workflow.

For psnap input, the script still uses the existing multi-threaded xz extraction
path. Initial comparison showed `tar -I 'xz -T0'` was not materially faster than
`xz -d -T0 | tar`, so further psnap work should focus on timing permission
updates and container startup separately before replacing extraction.

# VALIDATION NOTES

The `1.6.0` direct pslice path was validated with **--prepare-only** and with a
full Podman startup on a sampled PMC archive. The full direct run completed
pslice assembly in about **67s**, started the container in about **1s**, passed
*promtool tsdb analyze*, and reached `/-/ready`.

A sampled psnap prepare-only run spent about **457s** in extraction while config
write, recursive `chown`, and recursive `chmod` each rounded to **0s**. For that
input, psnap extraction is the optimization target.

# SEE ALSO

**expand_hcpcs_support**(1), **runchk**(1), **hcpcs-health-check**(7),
**docker**(1), **podman**(1)

# AUTHORS

Hitachi Vantara GSC
