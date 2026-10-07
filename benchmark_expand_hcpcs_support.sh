#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

_script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
_bundle=""
_runs=3
_out_dir=""
_keep_extracts=0
_extra_args=()

usage() {
    cat <<EOF
Usage: $(basename "$0") -f BUNDLE.tar.xz [options]

Benchmark expand_hcpcs_support.sh extraction options against one support bundle.

Required:
  -f, --file PATH       supportLogs_*.tar*.xz or cluster_triage*.tar*.xz archive

Options:
  -n, --runs N          repetitions per variant (default: ${_runs})
  -o, --out-dir DIR     benchmark output directory
                        (default: ./bench_expand_YYYYMMDD_HHMMSS)
      --keep-extracts   do not remove extracted output between runs
      --                pass remaining args to expand_hcpcs_support.sh
  -h, --help            show this help

Variants:
  safe_auto             validation enabled, xz auto threads
  trusted_auto          skips validation, xz auto threads
  trusted_t1            skips validation, xz -T1
  trusted_t4            skips validation, xz -T4
  trusted_t0            skips validation, xz -T0

Example:
  ./benchmark_expand_hcpcs_support.sh \\
    -f /ci/05304447/supportLogs_2026-08-24_12-00-00_test.tar.xz \\
    -n 3
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -f|--file)
            [[ $# -ge 2 ]] || { echo "Missing value for $1" >&2; exit 1; }
            _bundle="$2"
            shift 2
            ;;
        -n|--runs)
            [[ $# -ge 2 ]] || { echo "Missing value for $1" >&2; exit 1; }
            [[ "$2" =~ ^[0-9]+$ && "$2" -gt 0 ]] || { echo "--runs must be a positive integer" >&2; exit 1; }
            _runs="$2"
            shift 2
            ;;
        -o|--out-dir)
            [[ $# -ge 2 ]] || { echo "Missing value for $1" >&2; exit 1; }
            _out_dir="$2"
            shift 2
            ;;
        --keep-extracts)
            _keep_extracts=1
            shift
            ;;
        --)
            shift
            _extra_args+=("$@")
            break
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown argument: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

[[ -n "${_bundle}" ]] || { usage >&2; exit 1; }
[[ -f "${_bundle}" ]] || { echo "Bundle not found: ${_bundle}" >&2; exit 1; }
[[ -x /usr/bin/time ]] || { echo "GNU time not found at /usr/bin/time" >&2; exit 1; }

if [[ -z "${_out_dir}" ]]; then
    _out_dir="${PWD}/bench_expand_$(date +%Y%m%d_%H%M%S)"
fi
mkdir -p "${_out_dir}"

derive_extract_dir() {
    local _file="$1"
    local _dir _base _core _ts
    _dir="$(dirname -- "${_file}")"
    _base="$(basename -- "${_file}")"

    if [[ "${_base}" =~ supportLogs_([0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2})_ ]]; then
        printf '%s\n' "${_dir}/${BASH_REMATCH[1]}"
        return 0
    fi

    _core="${_base}"
    if [[ "${_core}" =~ ^[0-9]{8}\.(.*)$ ]]; then
        _core="${BASH_REMATCH[1]}"
    fi
    if [[ "${_core}" =~ ^cluster_triage_([0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}-[0-9]{2}-[0-9]{2})\.tar ]]; then
        _ts="${BASH_REMATCH[1]}"
        printf '%s\n' "${_dir}/${_ts}"
        return 0
    fi

    printf '%s\n' "${_dir}/${_base%%.tar*}"
}

clean_extract_dir() {
    local _target="$1"
    local _parent _name
    [[ "${_keep_extracts}" -eq 0 ]] || return 0
    _parent="$(dirname -- "${_target}")"
    _name="$(basename -- "${_target}")"
    rm -rf -- "${_target}"
    find "${_parent}" -maxdepth 1 -type d -name "${_name}.partial.*" -exec rm -rf -- {} +
}

seconds_from_elapsed() {
    local _elapsed="$1"
    awk -v e="${_elapsed}" '
        BEGIN {
            n = split(e, p, ":")
            if (n == 3) {
                print (p[1] * 3600) + (p[2] * 60) + p[3]
            } else if (n == 2) {
                print (p[1] * 60) + p[2]
            } else {
                print e
            }
        }'
}

extract_timing() {
    local _pattern="$1" _log="$2"
    awk -v pat="${_pattern}" '
        index($0, pat) {
            sub(/s$/, "", $NF)
            val = $NF
        }
        END {
            if (val == "") val = "NA"
            print val
        }' "${_log}"
}

run_variant() {
    local _variant="$1"
    shift
    local -a _variant_args=("$@")
    local _i _run_name _run_log _time_log _status _elapsed _wall _extract _validation _total

    for ((_i = 1; _i <= _runs; _i++)); do
        clean_extract_dir "${_extract_dir}"
        _run_name="${_variant}_run${_i}"
        _run_log="${_out_dir}/${_run_name}.log"
        _time_log="${_out_dir}/${_run_name}.time"

        printf '[INFO] %s/%s %s\n' "${_i}" "${_runs}" "${_variant}"
        set +e
        /usr/bin/time -v -o "${_time_log}" \
            "${_script_dir}/expand_hcpcs_support.sh" \
            -f "${_bundle}" \
            --no-healthcheck \
            --progress never \
            "${_variant_args[@]}" \
            "${_extra_args[@]}" >"${_run_log}" 2>&1
        _status=$?
        set -e

        _elapsed="$(awk -F': ' '/Elapsed .wall clock. time/{print $2}' "${_time_log}" | tail -n1)"
        _wall="$(seconds_from_elapsed "${_elapsed:-0}")"
        _extract="$(extract_timing "Timing extract " "${_run_log}")"
        _validation="$(extract_timing "Timing archive validation " "${_run_log}")"
        _total="$(extract_timing "Timing support log total " "${_run_log}")"

        printf '%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
            "${_variant}" "${_i}" "${_status}" "${_wall}" "${_extract}" \
            "${_validation}" "${_total}" "${_run_log}" "${_time_log}" >> "${_summary_csv}"
    done
}

_extract_dir="$(derive_extract_dir "${_bundle}")"
_summary_csv="${_out_dir}/summary.csv"

cat > "${_out_dir}/README.txt" <<EOF
Benchmark target: ${_bundle}
Derived extract dir: ${_extract_dir}
Runs per variant: ${_runs}
Extra expand args: ${_extra_args[*]:-}

summary.csv columns:
variant,run,exit_code,wall_seconds,extract_seconds,validation_seconds,total_seconds,log,time_log
EOF

printf 'variant,run,exit_code,wall_seconds,extract_seconds,validation_seconds,total_seconds,log,time_log\n' > "${_summary_csv}"

run_variant safe_auto --xz-threads 0
run_variant trusted_auto --trust-archive
run_variant trusted_t1 --trust-archive --xz-threads 1
run_variant trusted_t4 --trust-archive --xz-threads 4
run_variant trusted_t0 --trust-archive --xz-threads 0

clean_extract_dir "${_extract_dir}"

printf '\n[INFO] Wrote benchmark results to %s\n' "${_out_dir}"
printf '[INFO] Summary: %s\n' "${_summary_csv}"

awk -F',' '
    NR == 1 { next }
    $3 != 0 { failed[$1]++; next }
    $4 != "" && $4 != "NA" {
        count[$1]++
        sum[$1] += $4
    }
    END {
        printf "\nvariant,successful_runs,avg_wall_seconds,failed_runs\n"
        for (v in count) {
            printf "%s,%d,%.3f,%d\n", v, count[v], sum[v] / count[v], failed[v] + 0
        }
    }' "${_summary_csv}"
