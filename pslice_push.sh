#!/usr/bin/env bash
# VERSION: 1.0.10.2026-Jun-04
# pslice_push.sh — Push a .pmc slice file into a Prometheus or VictoriaMetrics instance.
#
# Dependencies: python3 (stdlib only)
# Prometheus mode also requires: promtool
#
# Modes:
#   --mode prometheus  (default) Convert → promtool blocks → copy → restart
#   --mode victoria              Convert → remote_write via curl (faster, no promtool)
#
# Usage:
#   # VictoriaMetrics (fast, recommended)
#   ./pslice_push.sh --in slice.pmc --mode victoria \
#       --target http://localhost:9090 \
#       --container vm-debug
#
#   # Prometheus (default)
#   ./pslice_push.sh --in slice.pmc \
#       --promtool  ./promtool \
#       --datadir   ${DIRNAME} \
#       --container ${DOCKNAME} \
#       --port      ${PORT}

set -euo pipefail

# ── defaults ──────────────────────────────────────────────────────────────────
INFILE=""
MODE="prometheus"           # prometheus | victoria
TARGET=""   # derived from PORT if not specified explicitly
PROMTOOL="${PROMTOOL:-./promtool}"
BLOCKS_DIR="${BLOCKS_DIR:-./tsdb-blocks}"
DATA_DIR="${DATA_DIR:-}"
CONTAINER="${CONTAINER:-}"
PORT="${PORT:-9090}"
KEEP_OM=0
NO_RESTART=0
PARALLEL=0          # parallel promtool workers (0 = auto = nproc)

# ── logging ───────────────────────────────────────────────────────────────────
log()  { echo "$(date -u '+%Y-%m-%dT%H:%M:%SZ') [INFO]  $*"; }
warn() { echo "$(date -u '+%Y-%m-%dT%H:%M:%SZ') [WARN]  $*"; }
die()  { echo "$(date -u '+%Y-%m-%dT%H:%M:%SZ') [ERROR] $*" >&2; exit 1; }


# -- container runtime detection --------------------------------------------
detect_runtime() {
    if command -v podman &>/dev/null; then
        echo "podman"
    elif command -v docker &>/dev/null; then
        echo "docker"
    else
        echo ""
    fi
}
RUNTIME=$(detect_runtime)

# ── usage ─────────────────────────────────────────────────────────────────────
usage() {
    cat <<EOF
Usage: $(basename "$0") --in FILE [options]

Required:
  --in FILE           .pmc file produced by prom_collect.py

Mode:
  --mode MODE         Target type: prometheus (default) or victoria

VictoriaMetrics options (--mode victoria):
  --target URL        VictoriaMetrics URL     (default: http://localhost:9090)
  --container NAME    Docker container name for verification
  --port PORT         Port for verification   (default: 9090)

Prometheus options (--mode prometheus):
  --promtool PATH     Path to promtool binary (default: ./promtool)
  --blocks DIR        Output dir for TSDB blocks (default: ./tsdb-blocks)
  --datadir DIR       Prometheus data directory to copy blocks into
  --container NAME    Docker container name to restart after copy
  --port PORT         Port for verification   (default: 9090)
  --keep              Keep the intermediate OpenMetrics text file
  --no-restart        Skip docker restart step
  --parallel N        Parallel promtool workers (default: nproc)

Environment variables:
  PROMTOOL / BLOCKS_DIR / DATA_DIR / CONTAINER / PORT
EOF
    exit 1
}

# ── parse args ────────────────────────────────────────────────────────────────
[[ $# -eq 0 ]] && usage

while [[ $# -gt 0 ]]; do
    case "$1" in
        --in)          INFILE="$2";     shift 2 ;;
        --mode)        MODE="$2";       shift 2 ;;
        --target)      TARGET="$2";     shift 2 ;;
        --promtool)    PROMTOOL="$2";   shift 2 ;;
        --blocks)      BLOCKS_DIR="$2"; shift 2 ;;
        --datadir)     DATA_DIR="$2";   shift 2 ;;
        --container)   CONTAINER="$2";  shift 2 ;;
        --port)        PORT="$2";       shift 2 ;;
        --keep)        KEEP_OM=1;       shift   ;;
        --no-restart)  NO_RESTART=1;    shift   ;;
        --parallel)    PARALLEL="$2";   shift 2 ;;
        --help|-h)     usage ;;
        *) die "Unknown argument: $1" ;;
    esac
done

# ── validate ──────────────────────────────────────────────────────────────────
# Derive target URL from port if not explicitly specified
[[ -z "$TARGET" ]] && TARGET="http://localhost:${PORT}"

[[ -z "$INFILE" ]] && die "--in is required"
[[ -f "$INFILE" ]] || die "Input file not found: $INFILE"
[[ "$MODE" == "prometheus" || "$MODE" == "victoria" ]] \
    || die "Unknown --mode '$MODE'. Use: prometheus or victoria"

if [[ "$MODE" == "prometheus" ]]; then
    [[ -f "$PROMTOOL" ]] \
        || die "promtool not found at $PROMTOOL — copy with: docker cp \$CONTAINER:/bin/promtool ."
fi

OM_FILE="${INFILE%.pmc}.openmetrics.txt"

log "Mode       : $MODE"
log "Input      : $INFILE"
[[ "$MODE" == "victoria"   ]] && log "Target     : $TARGET"
[[ "$MODE" == "prometheus" ]] && log "promtool   : $PROMTOOL"
[[ -n "$CONTAINER"         ]] && log "Container  : $CONTAINER"
if [[ -n "$RUNTIME" ]]; then
    log "Runtime    : $RUNTIME"
else
    warn "No container runtime (docker/podman) found"
fi

# ── Step 1: Convert .pmc to OpenMetrics (Victoria mode only) ──────────────────
if [[ "$MODE" == "victoria" ]]; then
# ── shared: convert .pmc → openmetrics ───────────────────────────────────────
log "─── Step 1: Converting .pmc to OpenMetrics text ───"

python3 - "$INFILE" "$OM_FILE" << 'PYEOF'
import sys, json, math, gzip, struct, os

infile  = sys.argv[1]
outfile = sys.argv[2]

MAGIC = b"PMC1"

def is_safe_member_name(name):
    if not name or name.startswith("/"):
        return False
    parts = name.split("/")
    return all(part not in ("", ".", "..") for part in parts)

def read_single_pmc(raw):
    if raw[:4] != MAGIC:
        raise ValueError("Not a .pmc file: " + repr(raw[:4]))
    start_ts = struct.unpack(">I", raw[4:8])[0]
    pos = 17
    while pos < len(raw):
        label_len = struct.unpack(">H", raw[pos:pos+2])[0]
        pos += 2
        labels = json.loads(raw[pos:pos+label_len].decode("utf-8"))
        pos += label_len
        n_samples = struct.unpack(">H", raw[pos:pos+2])[0]
        pos += 2
        samples = []
        for _ in range(n_samples):
            offset = struct.unpack(">I", raw[pos:pos+4])[0]
            val    = struct.unpack(">d", raw[pos+4:pos+12])[0]
            pos += 12
            samples.append((start_ts + offset, val))
        yield labels, samples

def read_pmc(path):
    if path.endswith(".pmc.tar.gz") or path.endswith(".pmc.tar"):
        import tarfile
        mode = "r:gz" if path.endswith(".pmc.tar.gz") else "r"
        with tarfile.open(path, mode) as tar:
            for member in sorted(tar.getmembers(), key=lambda m: m.name):
                if not is_safe_member_name(member.name):
                    raise ValueError("Unsafe path in PMC archive: " + member.name)
                f = tar.extractfile(member)
                if f is None:
                    continue
                raw = gzip.decompress(f.read())
                for item in read_single_pmc(raw):
                    yield item
    else:
        with gzip.open(path, "rb") as f:
            raw = f.read()
        for item in read_single_pmc(raw):
            yield item

def escape(v):
    return v.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "\\r")

series_count = 0
sample_count = 0
BUFSIZE = 8 * 1024 * 1024
float_cache = {}

def fmt_float(v):
    s = float_cache.get(v)
    if s is None:
        s = repr(v)
        if len(float_cache) > 10000:
            float_cache.clear()
        float_cache[v] = s
    return s

def make_key(labels):
    """Stable key for a series -- detects same series across chunks."""
    return json.dumps(labels, sort_keys=True, separators=(",", ":"))

# Accumulate all samples per series across all chunks, then emit sorted.
# This prevents "out of order sample" errors in promtool when the same
# series appears in multiple chunks or when parallel workers return
# samples slightly outside chunk boundaries.
series_samples = {}   # key -> (prefix, [(ts, val), ...])

for labels, samples in read_pmc(infile):
    name = labels.get("__name__", "")
    if not name:
        continue
    lp = sorted('{}="{}"'.format(k, escape(v))
                for k, v in labels.items() if k != "__name__")
    prefix = name + ("{" + ",".join(lp) + "}" if lp else "") + " "
    key = make_key(labels)
    if key not in series_samples:
        series_samples[key] = (prefix, [])
    for ts_s, val in samples:
        if not (math.isnan(val) or math.isinf(val)):
            series_samples[key][1].append((ts_s, val))

with open(outfile, "w", buffering=BUFSIZE) as f:
    for prefix, samples in series_samples.values():
        # Sort by timestamp and deduplicate (same ts from overlapping chunks)
        seen = set()
        sorted_samples = []
        for ts_s, val in sorted(samples, key=lambda x: x[0]):
            if ts_s not in seen:
                seen.add(ts_s)
                sorted_samples.append((ts_s, val))
        if not sorted_samples:
            continue
        lines_out = []
        for ts_s, val in sorted_samples:
            lines_out.append(prefix + fmt_float(val) + " " + str(ts_s) + "\n")
            sample_count += 1
        f.writelines(lines_out)
        series_count += 1
    f.write("# EOF\n")

size_mb = os.path.getsize(outfile) / 1024.0 / 1024.0
print("Converted %d series, %d samples (%.1f MB)" % (series_count, sample_count, size_mb))
PYEOF

log "Conversion complete: $OM_FILE"
fi

# ══════════════════════════════════════════════════════════════════════════════
# VICTORIA METRICS PATH
# ══════════════════════════════════════════════════════════════════════════════
if [[ "$MODE" == "victoria" ]]; then

    log "─── Step 2: Pushing to VictoriaMetrics via remote_write ───"

    # VM accepts OpenMetrics text directly on /api/v1/import/prometheus
    # This is instant — no TSDB block creation needed
    LINES=$(wc -l < "$OM_FILE")
    log "Sending $LINES lines to ${TARGET}/api/v1/import/prometheus ..."

    HTTP_CODE=$(curl -sf -o /dev/null -w "%{http_code}" \
        --max-time 3600 \
        -X POST \
        -H "Content-Type: text/plain" \
        --data-binary "@$OM_FILE" \
        "${TARGET%/}/api/v1/import/prometheus")

    if [[ "$HTTP_CODE" == "204" || "$HTTP_CODE" == "200" ]]; then
        log "Push successful (HTTP $HTTP_CODE)"
    else
        die "Push failed: HTTP $HTTP_CODE — is VictoriaMetrics running at $TARGET ?"
    fi

    # Clean up OpenMetrics file unless --keep
    if [[ $KEEP_OM -eq 0 ]]; then
        rm -f "$OM_FILE"
        log "Removed intermediate OpenMetrics file (use --keep to retain it)"
    fi

    # Verify
    if [[ -n "$CONTAINER" ]]; then
        log "─── Verifying data ───"
        sleep 2   # give VM a moment to index
        METRIC_COUNT=$(curl -sf \
            "${TARGET%/}/api/v1/label/__name__/values" \
            | python3 -c "import json,sys; print(len(json.load(sys.stdin).get('data',[])))" \
            2>/dev/null || echo "?")
        log "Metrics visible in VictoriaMetrics: $METRIC_COUNT"
    fi

    log "Done."
    exit 0
fi

# ══════════════════════════════════════════════════════════════════════════════
# PROMETHEUS PATH — parallel promtool processing
# ══════════════════════════════════════════════════════════════════════════════

# Determine parallelism
if [[ "$PARALLEL" -eq 0 ]] 2>/dev/null; then
    N_WORKERS=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
else
    N_WORKERS="$PARALLEL"
fi
log "─── Step 2: Creating TSDB blocks with promtool ($N_WORKERS parallel workers) ───"

rm -rf "$BLOCKS_DIR"
mkdir -p "$BLOCKS_DIR"

# Each .pmc chunk is an independent time window — convert and process in parallel.
# This avoids the cross-chunk sort/merge problem and uses all available CPU cores.

CHUNKS_DIR="${BLOCKS_DIR}/_om_chunks"
mkdir -p "$CHUNKS_DIR"

log "Extracting and converting chunks from $INFILE ..."

# Extract each .pmc chunk from the tar, convert to OpenMetrics, save as separate file
python3 - "$INFILE" "$CHUNKS_DIR" "$PROMTOOL" "$BLOCKS_DIR" "$N_WORKERS" "$KEEP_OM" << 'PYEOF'
import sys, os, gzip, struct, json, math, tarfile, subprocess, time, threading

infile     = sys.argv[1]
chunks_dir = sys.argv[2]
promtool   = sys.argv[3]
blocks_dir = sys.argv[4]
n_workers  = int(sys.argv[5])
keep_om    = sys.argv[6] == "1"

MAGIC = b"PMC1"

def is_safe_member_name(name):
    if not name or name.startswith("/"):
        return False
    parts = name.split("/")
    return all(part not in ("", ".", "..") for part in parts)

def read_single_pmc(raw):
    if raw[:4] != MAGIC:
        raise ValueError("Not a .pmc file")
    start_ts = struct.unpack(">I", raw[4:8])[0]
    pos = 17
    while pos < len(raw):
        ll = struct.unpack(">H", raw[pos:pos+2])[0]; pos += 2
        labels = json.loads(raw[pos:pos+ll].decode("utf-8")); pos += ll
        ns = struct.unpack(">H", raw[pos:pos+2])[0]; pos += 2
        samples = []
        for _ in range(ns):
            off = struct.unpack(">I", raw[pos:pos+4])[0]
            val = struct.unpack(">d", raw[pos+4:pos+12])[0]; pos += 12
            samples.append((start_ts + off, val))
        yield labels, samples

def escape(v):
    return v.replace("\\","\\\\").replace('"','\\"').replace("\n","\\n").replace("\r","\\r")

def fmt_float(v, cache={}):
    if v not in cache:
        s = repr(v)
        if len(cache) > 10000: cache.clear()
        cache[v] = s
    return cache[v]

def convert_chunk(raw, om_path):
    """Convert a raw decompressed .pmc to an OpenMetrics file. Returns (series, samples)."""
    series_data = {}
    for labels, samples in read_single_pmc(raw):
        name = labels.get("__name__", "")
        if not name: continue
        lp = sorted('{}="{}"'.format(k, escape(v))
                    for k, v in labels.items() if k != "__name__")
        prefix = name + ("{" + ",".join(lp) + "}" if lp else "") + " "
        key = str(sorted(labels.items()))
        if key not in series_data:
            series_data[key] = (prefix, [])
        for ts, val in samples:
            if not (math.isnan(val) or math.isinf(val)):
                series_data[key][1].append((ts, val))

    sc = samp = 0
    with open(om_path, "w", buffering=8*1024*1024) as out:
        for prefix, samples in series_data.values():
            seen = set(); sorted_s = []
            for ts, val in sorted(samples, key=lambda x: x[0]):
                if ts not in seen:
                    seen.add(ts); sorted_s.append((ts, val))
            if not sorted_s: continue
            out.writelines([prefix + fmt_float(v) + " " + str(ts) + "\n"
                            for ts, v in sorted_s])
            samp += len(sorted_s); sc += 1
        out.write("# EOF\n")
    return sc, samp

# ── pipelined: convert chunk → immediately launch promtool ────────────────────
# Semaphore limits concurrent promtool processes to n_workers
sem      = threading.Semaphore(n_workers)
procs    = []   # (proc, chunk_name, om_path)
lock      = threading.Lock()
failed    = [0]
completed = [0]

def fmt_elapsed(seconds):
    s = int(seconds)
    if s < 60:   return "%ds" % s
    m, s = divmod(s, 60)
    if m < 60:   return "%dm%02ds" % (m, s)
    h, m = divmod(m, 60)
    return "%dh%02dm" % (h, m)

def launch_promtool(om_path, chunk_name):
    """Run promtool in a thread, releases semaphore when done."""
    out_dir  = os.path.join(blocks_dir, chunk_name)
    log_path = os.path.join(blocks_dir, chunk_name + ".log")
    os.makedirs(out_dir, exist_ok=True)
    t0 = time.time()
    try:
        with open(log_path, "w") as lf:
            r = subprocess.run(
                [promtool, "tsdb", "create-blocks-from", "openmetrics", om_path, out_dir],
                stdout=lf, stderr=lf)
        elapsed = fmt_elapsed(time.time() - t0)
        if r.returncode != 0:
            with lock:
                failed[0] += 1
                completed[0] += 1
                print("  [%d/%d] FAILED: %s [%s] (see %s)" % (
                      completed[0], n_chunks, chunk_name, elapsed, log_path), flush=True)
        else:
            with lock:
                completed[0] += 1
                print("  [%d/%d] promtool done: %s [%s]" % (
                      completed[0], n_chunks, chunk_name, elapsed), flush=True)
            # Move TSDB blocks (ULIDs) up from per-chunk dir to blocks_dir
            for entry in os.listdir(out_dir):
                block_path = os.path.join(out_dir, entry)
                if os.path.isdir(block_path):
                    os.rename(block_path, os.path.join(blocks_dir, entry))
            os.rmdir(out_dir)
            if not keep_om:
                try: os.unlink(om_path)
                except: pass
    finally:
        sem.release()

mode = "r:gz" if infile.endswith(".pmc.tar.gz") else "r"
with tarfile.open(infile, mode) as tar:
    import re
    def natural_key(member):
        return [int(part) if part.isdigit() else part for part in re.split(r"(\d+)", member.name)]
    members = [m for m in sorted(tar.getmembers(), key=natural_key) if m.isfile()]
    for member in members:
        if not is_safe_member_name(member.name):
            raise ValueError("Unsafe path in PMC archive: " + member.name)
    n_chunks = len(members)
    print("Found %d chunk(s), %d parallel worker(s)" % (n_chunks, n_workers), flush=True)

    for i, member in enumerate(members, 1):
        chunk_name = os.path.splitext(os.path.basename(member.name))[0]
        om_path    = os.path.join(chunks_dir, chunk_name + ".txt")

        # Convert
        f = tar.extractfile(member)
        if f is None: continue
        raw = gzip.decompress(f.read())
        sc, samp = convert_chunk(raw, om_path)
        print("  Chunk %d/%d: %s -> %s series, %s samples" % (
              i, n_chunks, chunk_name,
              "{:,}".format(sc), "{:,}".format(samp)), flush=True)

        # Acquire worker slot (blocks if all workers busy)
        sem.acquire()
        t = threading.Thread(target=launch_promtool, args=(om_path, chunk_name), daemon=True)
        t.start()

# Wait for all promtool threads to finish
# (re-acquire all slots = all done)
for _ in range(n_workers):
    sem.acquire()

if failed[0] > 0:
    print("FAILED: %d chunk(s) failed" % failed[0], flush=True)
    sys.exit(1)

print("All %d chunks processed successfully" % n_chunks, flush=True)
PYEOF

# Clean up any leftover per-chunk dirs and logs
find "$BLOCKS_DIR" -maxdepth 1 -name "*.log" -delete
rm -rf "$CHUNKS_DIR"

BLOCK_COUNT=$(find "$BLOCKS_DIR" -mindepth 1 -maxdepth 1 -type d | wc -l)
log "Created $BLOCK_COUNT TSDB block(s) total in $BLOCKS_DIR"



# ── copy blocks to data dir ───────────────────────────────────────────────────
if [[ -n "$DATA_DIR" ]]; then
    # Resolve real paths to handle trailing slashes and symlinks
    _blocks_real=$(realpath "$BLOCKS_DIR" 2>/dev/null || echo "$BLOCKS_DIR")
    _datadir_real=$(realpath "$DATA_DIR"  2>/dev/null || echo "$DATA_DIR")
    if [[ "$_blocks_real" == "$_datadir_real" ]]; then
        log "─── Step 3: Skipped (--blocks and --datadir are the same directory) ───"
    else
        log "─── Step 3: Copying blocks to $DATA_DIR ───"
        [[ -d "$DATA_DIR" ]] || die "Data directory not found: $DATA_DIR"
        cp -rv "$BLOCKS_DIR"/. "$DATA_DIR/"
        log "Blocks copied to $DATA_DIR"
    fi
else
    log "─── Step 3: Skipped (no --datadir specified) ───"
    log "Copy manually: cp -r $BLOCKS_DIR/* \$DATA_DIR/"
fi

# ── fix ownership before restart (promtool runs as root, Prometheus as nobody) ──
if [[ -n "$DATA_DIR" ]]; then
    log "Setting ownership of $DATA_DIR to nobody (65534)..."
    chown -R 65534:65534 "$DATA_DIR"         || warn "chown failed — Prometheus may not start if it cannot write to $DATA_DIR"
fi

# ── restart container ─────────────────────────────────────────────────────────
if [[ $NO_RESTART -eq 1 ]]; then
    log "─── Step 4: Skipped (--no-restart) ───"
elif [[ -n "$CONTAINER" ]]; then
    log "─── Step 4: Restarting container $CONTAINER ───"
    [[ -z "$RUNTIME" ]] && die "No container runtime found — install docker or podman"
    $RUNTIME restart "$CONTAINER"
    log "Waiting for Prometheus to be ready..."
    for (( _attempt=1; _attempt<=20; _attempt++ )); do
        if curl -sf "http://localhost:${PORT}/-/ready" &>/dev/null; then
            log "Prometheus is ready"
            break
        fi
        sleep 1
    done
else
    log "─── Step 4: Skipped (no --container specified) ───"
    log "Restart Prometheus manually to pick up the new blocks"
fi

# ── verify ────────────────────────────────────────────────────────────────────
if [[ -n "$CONTAINER" && $NO_RESTART -eq 0 ]]; then
    log "─── Verifying data ───"
    METRIC_COUNT=$(curl -sf "http://localhost:${PORT}/api/v1/label/__name__/values" \
        | python3 -c "import json,sys; print(len(json.load(sys.stdin).get('data',[])))" \
        2>/dev/null || echo "?")
    log "Metrics visible in target Prometheus: $METRIC_COUNT"
fi

log "Done."
