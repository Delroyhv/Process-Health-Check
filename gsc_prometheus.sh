#!/usr/bin/env bash
#
# gsc_prometheus.sh - Extract a Prometheus snapshot and run it in a container
#
# Unified replacement for:
#   - gsc_container_prometheus.sh
#   - gsc_docker_prometheus.sh
#
# Version: 1.6.0
#

set -euo pipefail
IFS=$'\n\t'

_script_version="1.6.0"

# ---------------------------------------------------------------------------
# Source common library (and core if present)
# ---------------------------------------------------------------------------
_gsc_lib_path="${GSC_LIB_PATH:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/gsc_core.sh}"
if [[ ! -r "${_gsc_lib_path}" ]]; then
  echo "ERROR: Unable to read gsc_core.sh at ${_gsc_lib_path}" >&2
  exit 1
fi
# shellcheck disable=SC1090
. "${_gsc_lib_path}"

# ---------------------------------------------------------------------------
# Defaults and globals
# ---------------------------------------------------------------------------
_config_file=""
_base_directory=""
_customer=""
_service_request=""
_snapshot_file=""
_snapshot_kind="snapshot"  # snapshot|pslice
_promtool_path="${GSC_PROMTOOL:-promtool}"
_pslice_push_path="${GSC_PSLICE_PUSH:-}"
_pslice_tsdb_path="${GSC_PSLICE_TSDB:-}"
_pslice_mode="${GSC_PSLICE_MODE:-shell}"
_pslice_workers="${GSC_PSLICE_WORKERS:-}"

_min_port=9090
_max_port=9999

_debug_flag=0
_gsc_debug=0
_timing_enabled="${GSC_PROM_TIMINGS:-1}"

_space_check_enabled=0
_estimate_only=0
_prepare_only=0

_engine=""           # docker|podman|auto
_replace=0
_keep_container=0     # if 1, do not use --rm
_cleanup_mode=0
_cleanup_volumes=0
_override_confirm=""
_use_flock=0

# Prefer fully-qualified image name to avoid podman short-name resolution issues
_image="docker.io/prom/prometheus:latest"

# Snapshot/pslice data is historical; Prometheus measures time retention from the
# newest block, so the default 15d would let blocks compacted from the self-scrape
# expire the case data. Keep it effectively forever unless overridden.
_retention="${GSC_PROM_RETENTION:-100y}"

_log_dir="/var/log/gsc_prometheus/hcpcs"
_last_used_port_file="${_log_dir}/last_used_port.txt"
_last_used_port=9090

_exclude_ports_cfg=""
_exclude_ports_cli=()

_usage() {
  cat <<EOU
gsc_prometheus.sh - Extract a Prometheus snapshot and run it in Docker/Podman

Version: ${_script_version}

Usage:
  sudo gsc_prometheus.sh [options]

Required (via CLI or config file):
  -c, --customer NAME              Customer name
  -s, --service-request SR         Service request / case number
  -f, --snapshot-file PATH         Path to Prometheus snapshot .tar.xz or pslice .pmc.tar.gz
  -b, --base-directory PATH        Base directory for instances

Optional:
  -C, --config-file PATH           Config file (key=value)
      --concurrent                 Enable file locking for concurrent port selection (120s timeout)
      --engine auto|docker|podman|query
                                   Container engine (default: auto); query detects installed engines
      --image IMAGE                Prometheus image (default: ${_image})
      --retention DURATION         TSDB time retention, e.g. 100y, 30d (default: ${_retention})
      --promtool PATH              promtool path for pslice shell assembly / validation
      --pslice-push PATH           pslice_push.sh path (default: beside script)
      --pslice-mode shell|direct   pslice assembly mode (default: shell)
      --pslice-tsdb PATH           pslice_tsdb helper for --pslice-mode direct
      --pslice-workers N           Parallel pslice workers; direct mode defaults to 16
      --timings                    Emit timing lines for major stages (default)
      --no-timings                 Disable timing lines
      --replace                    Replace existing container with same name
      --keep-container             Do not run container with --rm
      --min-port N                 Minimum port (default: ${_min_port})
      --max-port N                 Maximum port (default: ${_max_port})
      --exclude-port N             Additional port(s) to exclude (repeatable)
      --debug                      Enable verbose logging
      -e, --estimate               Enable pre-extract space check
      --estimate-only              Only run estimate (no extract / container)
      --prepare-only               Prepare data and config, then skip container start
      --cleanup                    Stop and remove all managed Prometheus containers
      --volume                     Delete data directories during cleanup (requires --cleanup)
      --override=y                 Skip confirmation prompts for cleanup
      --no-space-check             Disable free-space safety check
      --no-color                   Disable ANSI color output
      --version                    Show version
  -h, --help                       Show help

Notes:
  - Ports are selected automatically and skip:
      * reserved exporter ports: 9093, 9100, 8080, 9115, 9116, 9104
      * ports mapped by running containers
      * extra excluded ports from config/CLI
EOU
}

_read_config() {
  [[ -n "${_config_file}" && -f "${_config_file}" ]] || return 0

  while IFS= read -r _line; do
    [[ -z "${_line}" || "${_line}" =~ ^# ]] && continue
    case "${_line}" in
      customer=*)        _customer="${_line#*=}" ;;
      service_request=*) _service_request="${_line#*=}" ;;
      service-request=*) _service_request="${_line#*=}" ;;
      snapshot_file=*)   _snapshot_file="${_line#*=}" ;;
      promtool=*)        _promtool_path="${_line#*=}" ;;
      pslice_push=*)     _pslice_push_path="${_line#*=}" ;;
      pslice_tsdb=*)     _pslice_tsdb_path="${_line#*=}" ;;
      pslice_mode=*)     _pslice_mode="${_line#*=}" ;;
      pslice_workers=*)  _pslice_workers="${_line#*=}" ;;
      timings=*)         _timing_enabled="${_line#*=}" ;;
      base_directory=*)  _base_directory="${_line#*=}" ;;
      min_port=*)        _min_port="${_line#*=}" ;;
      max_port=*)        _max_port="${_line#*=}" ;;
      last_used_port=*)  _last_used_port="${_line#*=}" ;;
      exclude_ports=*)   _exclude_ports_cfg="${_line#*=}" ;;
      engine=*)          _engine="${_line#*=}" ;;
      image=*)           _image="${_line#*=}" ;;
      retention=*)       _retention="${_line#*=}" ;;
    esac
  done <"${_config_file}"
}

_preparse_config_file() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -C|--config-file|--config_file)
        [[ $# -ge 2 ]] || gsc_die "$1 requires a config file path"
        _config_file="$2"
        return 0
        ;;
      --)
        return 0
        ;;
      *)
        shift
        ;;
    esac
  done
}

_validate_pslice_workers() {
  [[ -z "${_pslice_workers}" || ("${_pslice_workers}" =~ ^[0-9]+$ && "${_pslice_workers}" -gt 0) ]] || gsc_die "--pslice-workers must be a positive integer"
}

_build_extra_excluded_ports() {
  local _token
  if [[ -n "${_exclude_ports_cfg}" ]]; then
    for _token in ${_exclude_ports_cfg//,/ }; do
      [[ "${_token}" =~ ^[0-9]+$ ]] && _exclude_ports_cli+=("${_token}")
    done
  fi
}

_init_excluded_ports() {
  gsc_collect_container_ports

  local _p
  for _p in "${_exclude_ports_cli[@]}"; do
    _gsc_excluded_ports+=("${_p}")
    [[ "${_gsc_debug}" -eq 1 ]] && gsc_log_info "Excluding extra port: ${_p}"
  done

  if ((${#_gsc_excluded_ports[@]} > 1)); then
    local -A _seen=()
    local _uniq=()
    for _p in "${_gsc_excluded_ports[@]}"; do
      if [[ -z "${_seen[${_p}]:-}" ]]; then
        _uniq+=("${_p}")
        _seen["${_p}"]=1
      fi
    done
    _gsc_excluded_ports=("${_uniq[@]}")
  fi
}

_choose_free_port() {
  local _max_attempts=100
  local _attempt=0
  local _candidate

  if [[ -f "${_last_used_port_file}" ]]; then
    _last_used_port="$(<"${_last_used_port_file}")"
  fi

  # Seed random with last used port + PID for better distribution
  _last_used_port=${_last_used_port:-9090}
  RANDOM=$(( _last_used_port + $$ ))

  while ((_attempt < _max_attempts)); do
    # Range: _min_port to _max_port
    _candidate=$(( RANDOM % (_max_port - _min_port + 1) + _min_port ))
    if ! gsc_port_in_use "${_candidate}"; then
      [[ "${_gsc_debug}" -eq 1 ]] && gsc_log_info "Selected random free port: ${_candidate}"
      echo "${_candidate}"
      return 0
    fi
    ((_attempt++))
  done

  # Fallback to sequential scan if random fails too many times
  local _p
  for (( _p=_min_port; _p<=_max_port; _p++ )); do
    if ! gsc_port_in_use "${_p}"; then
      echo "${_p}"
      return 0
    fi
  done

  gsc_die "No free ports available in range ${_min_port}-${_max_port} after random and sequential attempts."
}

_save_last_used_port() {
  mkdir -p "${_log_dir}"
  echo "${_last_used_port}" >"${_last_used_port_file}"
}

_detect_engine() {
  if [[ -n "${_engine}" && "${_engine}" != "auto" ]]; then
    printf '%s\n' "${_engine}"
    return 0
  fi

  if declare -f gsc_detect_engine >/dev/null 2>&1; then
    gsc_detect_engine
    return 0
  fi

  gsc_detect_container_runtime
}


_is_pslice_snapshot() {
  case "$1" in
    *.pmc.tar.gz|*.pmc.tar) return 0 ;;
    *) return 1 ;;
  esac
}

_resolve_pslice_push() {
  if [[ -n "${_pslice_push_path}" ]]; then
    [[ -x "${_pslice_push_path}" ]] || gsc_die "pslice_push.sh is not executable: ${_pslice_push_path}"
    printf '%s\n' "${_pslice_push_path}"
    return 0
  fi

  local _script_dir
  _script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [[ -x "${_script_dir}/pslice_push.sh" ]]; then
    printf '%s\n' "${_script_dir}/pslice_push.sh"
    return 0
  fi

  if command -v pslice_push.sh >/dev/null 2>&1; then
    command -v pslice_push.sh
    return 0
  fi

  gsc_die "pslice input requires pslice_push.sh beside gsc_prometheus.sh, in PATH, or via --pslice-push."
}

_resolve_pslice_tsdb() {
  if [[ -n "${_pslice_tsdb_path}" ]]; then
    [[ -x "${_pslice_tsdb_path}" ]] || gsc_die "pslice_tsdb is not executable: ${_pslice_tsdb_path}"
    printf '%s\n' "${_pslice_tsdb_path}"
    return 0
  fi

  local _script_dir
  _script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [[ -x "${_script_dir}/pslice_tsdb" ]]; then
    printf '%s\n' "${_script_dir}/pslice_tsdb"
    return 0
  fi

  if command -v pslice_tsdb >/dev/null 2>&1; then
    command -v pslice_tsdb
    return 0
  fi

  gsc_die "--pslice-mode direct requires pslice_tsdb beside gsc_prometheus.sh, in PATH, via GSC_PSLICE_TSDB, config pslice_tsdb=, or --pslice-tsdb."
}

_resolve_promtool() {
  if [[ -x "${_promtool_path}" || -f "${_promtool_path}" ]]; then
    printf '%s\n' "${_promtool_path}"
    return 0
  fi
  if command -v "${_promtool_path}" >/dev/null 2>&1; then
    command -v "${_promtool_path}"
    return 0
  fi
  gsc_die "pslice input requires promtool via PATH, GSC_PROMTOOL, config promtool=, or --promtool."
}

_assemble_pslice_tsdb() {
  local _pslice_file="$1"
  local _data_dir="$2"

  _validate_pslice_workers
  gsc_validate_tar_members "${_pslice_file}" || exit 1

  case "${_pslice_mode}" in
    shell)
      local _push_script _promtool
      _push_script="$(_resolve_pslice_push)"
      _promtool="$(_resolve_promtool)"

      gsc_require python3
      gsc_log_info "Assembling pslice '${_pslice_file}' with pslice_push.sh into ${_data_dir}"
      local _args=(
        --in "${_pslice_file}"
        --mode prometheus
        --promtool "${_promtool}"
        --blocks "${_data_dir}"
        --datadir "${_data_dir}"
        --no-restart
      )
      if [[ -n "${_pslice_workers}" ]]; then
        _args+=(--parallel "${_pslice_workers}")
      fi
      "${_push_script}" "${_args[@]}"
      ;;
    direct)
      local _tsdb_helper _workers
      _tsdb_helper="$(_resolve_pslice_tsdb)"
      _workers="${_pslice_workers:-16}"
      gsc_log_info "Assembling pslice '${_pslice_file}' with pslice_tsdb workers=${_workers} into ${_data_dir}"
      "${_tsdb_helper}" -in "${_pslice_file}" -blocks "${_data_dir}" -workers "${_workers}"
      ;;
    *)
      gsc_die "--pslice-mode must be shell or direct"
      ;;
  esac
}

_query_engine() {
  local _found=0
  for _runtime in podman docker; do
    if command -v "${_runtime}" >/dev/null 2>&1; then
      local _path _ver
      _path=$(command -v "${_runtime}")
      _ver=$("${_runtime}" --version 2>/dev/null | head -1) || _ver="(version unavailable)"
      gsc_log_ok "${_runtime}: ${_path} — ${_ver}"
      _found=1
    else
      gsc_log_warn "${_runtime}: not found in PATH"
    fi
  done
  [[ "${_found}" -eq 0 ]] && gsc_die "No container engine found. Install docker or podman."
  return 0
}

_cleanup() {
  local _runtime
  _runtime="$(_detect_engine)"
  gsc_container_cleanup "${_runtime}" "^gsc_prometheus_" "${_override_confirm}" "${_cleanup_volumes}" "${_base_directory:-}"
}

_start_prometheus_container() {
  local _port="$1"
  local _data_dir="$2"
  local _prom_dir="$3"

  local _runtime
  _runtime="$(_detect_engine)"

  local _name="gsc_prometheus_${_customer}_${_service_request}_${_port}"

  gsc_log_info "Starting Prometheus in ${_runtime} on port ${_port} for ${_customer}/${_service_request}"

  if [[ "${_replace}" -eq 1 ]]; then
    if declare -f gsc_container_rm_if_exists >/dev/null 2>&1; then
      gsc_container_rm_if_exists "${_runtime}" "${_name}"
    else
      "${_runtime}" rm -f "${_name}" >/dev/null 2>&1 || true
    fi
  fi

  local _rm_args=()
  [[ "${_keep_container}" -eq 0 ]] && _rm_args+=("--rm")

  local _extra=()
  if [[ "${_runtime}" == "podman" && "${_replace}" -eq 1 ]]; then
    _extra+=("--replace")
  fi

  "${_runtime}" run -d \
    "${_rm_args[@]}" \
    "${_extra[@]}" \
    --name "${_name}" \
    -p "${_port}:9090" \
    -v "${_data_dir}:/prometheus:z" \
    -v "${_prom_dir}/prometheus.yml:/etc/prometheus/prometheus.yml:ro,z" \
    "${_image}" \
    --config.file=/etc/prometheus/prometheus.yml \
    --storage.tsdb.path=/prometheus \
    --storage.tsdb.retention.time="${_retention}"
}

_main() {
  # --engine query and --help/--version do not require root — pre-scan args
  local _a _prev=""
  for _a in "$@"; do
    if [[ "${_prev}" == "--engine" && "${_a}" == "query" ]]; then
      _query_engine; return 0
    fi
    case "${_a}" in
      -h|--help)
        _usage
        return 0
        ;;
      --version)
        echo "${_script_version}"
        return 0
        ;;
    esac
    _prev="${_a}"
  done

  gsc_require_root
  local _total_start
  _total_start="$(gsc_now_s)"

  _preparse_config_file "$@"
  _read_config

  local _arg
  while [[ $# -gt 0 ]]; do
    _arg="$1"
    case "${_arg}" in
      -c|--customer) _customer="$2"; shift 2 ;;
      -s|--service-request|--service_request) _service_request="$2"; shift 2 ;;
      -f|--snapshot-file|--snapshot_file) _snapshot_file="$2"; shift 2 ;;
      -b|--base-directory|--base_directory) _base_directory="$2"; shift 2 ;;
      -C|--config-file|--config_file) _config_file="$2"; shift 2 ;;
      --engine) _engine="$2"; shift 2 ;;
      --image) _image="$2"; shift 2 ;;
      --retention) _retention="$2"; shift 2 ;;
      --promtool) _promtool_path="$2"; shift 2 ;;
      --pslice-push|--pslice_push) _pslice_push_path="$2"; shift 2 ;;
      --pslice-tsdb|--pslice_tsdb) _pslice_tsdb_path="$2"; shift 2 ;;
      --pslice-mode|--pslice_mode) _pslice_mode="$2"; shift 2 ;;
      --pslice-workers|--pslice_workers) _pslice_workers="$2"; shift 2 ;;
      --timings) _timing_enabled=1; shift 1 ;;
      --no-timings|--no_timings) _timing_enabled=0; shift 1 ;;
      --replace) _replace=1; shift 1 ;;
      --keep-container) _keep_container=1; shift 1 ;;
      --min-port|--min_port) _min_port="$2"; shift 2 ;;
      --max-port|--max_port) _max_port="$2"; shift 2 ;;
      --exclude-port|--exclude_port) _exclude_ports_cli+=("$2"); shift 2 ;;
      --cleanup) _cleanup_mode=1; shift 1 ;;
      --volume) _cleanup_volumes=1; shift 1 ;;
      --override=y) _override_confirm="y"; shift 1 ;;
      --concurrent) _use_flock=1; shift 1 ;;
      -e|--estimate) _space_check_enabled=1; shift 1 ;;
      --estimate-only|--estimate_only) _space_check_enabled=1; _estimate_only=1; shift 1 ;;
      --prepare-only|--prepare_only) _prepare_only=1; shift 1 ;;
      --no-space-check|--no_space_check) _space_check_enabled=0; _estimate_only=0; shift 1 ;;
      --debug) _debug_flag=1; _gsc_debug=1; shift 1 ;;
      --no-color) _gsc_enable_color=0; shift 1 ;;
      --version) echo "${_script_version}"; return 0 ;;
      -h|--help) _usage; return 0 ;;
      --) shift; break ;;
      *) gsc_log_warn "Unknown option: ${_arg}"; _usage; return 1 ;;
    esac
  done

  _build_extra_excluded_ports

  if [[ "${_cleanup_volumes}" -eq 1 && "${_cleanup_mode}" -eq 0 ]]; then
    gsc_log_error "--volume requires --cleanup"
    _usage; return 1
  fi

  if [[ "${_cleanup_mode}" -eq 1 ]]; then
    _cleanup
    return 0
  fi

  _customer=$(gsc_require_arg "-c/--customer" "customer name" "${_customer}")
  _service_request=$(gsc_require_arg "-s/--service-request" "service request number" "${_service_request}")
  _snapshot_file=$(gsc_require_arg "-f/--snapshot-file" "snapshot file path (.tar.xz or .pmc.tar.gz)" "${_snapshot_file}")
  _base_directory=$(gsc_require_arg "-b/--base-directory" "base directory path" "${_base_directory}")
  [[ -f "${_snapshot_file}" ]] || gsc_die "Snapshot file '${_snapshot_file}' does not exist."

  if _is_pslice_snapshot "${_snapshot_file}"; then
    _snapshot_kind="pslice"
  fi
  case "${_pslice_mode}" in
    shell|direct) ;;
    *) gsc_die "--pslice-mode must be shell or direct" ;;
  esac
  [[ "${_retention}" =~ ^([0-9]+(y|w|d|h|ms|m|s))+$ ]] \
    || gsc_die "--retention must be a Prometheus duration such as 100y or 30d (got '${_retention}')"

  if [[ ! -d "${_base_directory}" ]]; then
    gsc_log_warn "Base directory '${_base_directory}' does not exist. Creating it..."
    mkdir -p "${_base_directory}" || gsc_die "Failed to create base directory '${_base_directory}'."
    gsc_log_ok "Created base directory '${_base_directory}'."
  fi

  local _resolved_engine
  _resolved_engine="$(_detect_engine)" || gsc_die "Neither podman nor docker found in PATH."
  gsc_require "${_resolved_engine}"
  _engine="${_resolved_engine}"

  mkdir -p "${_log_dir}"

  # Sanitize names for container safety
  _customer=$(gsc_sanitize_name "${_customer}")
  _service_request=$(gsc_sanitize_name "${_service_request}")

  local _customer_dir="${_base_directory}/${_customer}/${_service_request}"
  local _data_dir="${_customer_dir}/prom/data"
  local _prom_dir="${_customer_dir}/prom"
  mkdir -p "${_data_dir}" "${_prom_dir}"

  local _stage_start
  _stage_start="$(gsc_now_s)"
  _init_excluded_ports
  gsc_log_timing "port exclusion scan" "${_stage_start}"

  if [[ "${_snapshot_kind}" == "pslice" ]]; then
    gsc_log_info "Preparing pslice '${_snapshot_file}' into ${_data_dir}"
  else
    gsc_log_info "Extracting snapshot '${_snapshot_file}' into ${_data_dir}"
  fi

  if [[ "${_space_check_enabled}" -eq 1 ]]; then
    _stage_start="$(gsc_now_s)"
    gsc_print_space_estimate "${_snapshot_file}" "${_data_dir}" || true
    gsc_check_extract_space "${_snapshot_file}" "${_data_dir}" || gsc_die "Insufficient space to prepare data in ${_data_dir}"
    gsc_log_timing "space check" "${_stage_start}"
  fi

  if [[ "${_estimate_only}" -eq 1 ]]; then
    gsc_log_info "Estimate-only mode: not preparing data and not starting container."
    return 0
  fi

  _stage_start="$(gsc_now_s)"
  if [[ "${_snapshot_kind}" == "pslice" ]]; then
    _assemble_pslice_tsdb "${_snapshot_file}" "${_data_dir}"
    gsc_log_timing "pslice assembly (${_pslice_mode})" "${_stage_start}"
  elif command -v pv >/dev/null 2>&1; then
    gsc_validate_tar_members "${_snapshot_file}" || exit 1
    pv "${_snapshot_file}" | xz -d -T0 | tar --no-same-owner --no-same-permissions -C "${_data_dir}" --strip-components=1 -xf -
    gsc_log_timing "psnap extraction" "${_stage_start}"
  else
    gsc_validate_tar_members "${_snapshot_file}" || exit 1
    xz -d -T0 <"${_snapshot_file}" | tar --no-same-owner --no-same-permissions -C "${_data_dir}" --strip-components=1 -xf -
    gsc_log_timing "psnap extraction" "${_stage_start}"
  fi

  _stage_start="$(gsc_now_s)"
  cat >"${_prom_dir}/prometheus.yml" <<'EOPROM'
global:
  scrape_interval: 15s
scrape_configs:
  - job_name: 'self'
    static_configs:
      - targets: ['localhost:9090']
EOPROM
  gsc_log_timing "prometheus config write" "${_stage_start}"

  gsc_log_info "Setting data directory permissions (may take a moment)..."
  _stage_start="$(gsc_now_s)"
  chown -R 65534:65534 "${_data_dir}" 2>/dev/null || true
  gsc_log_timing "data chown" "${_stage_start}"
  _stage_start="$(gsc_now_s)"
  chmod -R 0755 "${_data_dir}" || true
  gsc_log_timing "data chmod" "${_stage_start}"

  if [[ "${_prepare_only}" -eq 1 ]]; then
    gsc_log_timing "total" "${_total_start}"
    gsc_log_ok "Prepared Prometheus data for ${_customer}/${_service_request} at ${_data_dir}; container start skipped by --prepare-only."
    return 0
  fi

  local _lock_file="${TMPDIR:-/tmp}/gsc_prometheus_port.lock"
  local _selected_port=""
  
  if [[ "${_use_flock}" -eq 1 ]]; then
    # Protect port selection and container start with a file lock to avoid race conditions
    # Timeout after 120 seconds to avoid indefinite hang
    (
      flock -w 120 -x 200 || gsc_die "Timeout waiting for port selection lock"

      local _port
      _stage_start="$(gsc_now_s)"
      _port="$(_choose_free_port)"
      gsc_log_timing "port selection" "${_stage_start}"
      _last_used_port="${_port}"

      _stage_start="$(gsc_now_s)"
      _start_prometheus_container "${_port}" "${_data_dir}" "${_prom_dir}"
      gsc_log_timing "container start" "${_stage_start}"
      _save_last_used_port

      # Export port for the outer scope
      echo "${_port}" > "${_data_dir}/.selected_port"
    ) 200>"${_lock_file}"
    _selected_port=$(<"${_data_dir}/.selected_port")
  else
    # NO FLOCK: High risk of collision in simultaneous runs
    local _port
    _stage_start="$(gsc_now_s)"
    _port="$(_choose_free_port)"
    gsc_log_timing "port selection" "${_stage_start}"
    _last_used_port="${_port}"
    _stage_start="$(gsc_now_s)"
    _start_prometheus_container "${_port}" "${_data_dir}" "${_prom_dir}"
    gsc_log_timing "container start" "${_stage_start}"
    _save_last_used_port
    _selected_port="${_port}"
  fi

  local _port="${_selected_port}"

  # Auto-patch healthcheck.conf that lives alongside the snapshot file
  local _hc_conf
  _hc_conf="$(dirname -- "${_snapshot_file}")/healthcheck.conf"
  if [[ -f "${_hc_conf}" ]]; then
    sed -i -E "s/^_prom_port=\"[^\"]*\"/_prom_port=\"${_port}\"/" "${_hc_conf}" 2>/dev/null || true
    gsc_log_info "Updated ${_hc_conf}: _prom_port=${_port}"
  fi

  gsc_log_timing "total" "${_total_start}"
  gsc_log_ok "Prometheus for ${_customer}/${_service_request} started on port ${_port}."
}

_main "$@"
