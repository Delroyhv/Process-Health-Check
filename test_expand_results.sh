#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

_repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_tmp_dir=$(mktemp -d)
trap 'rm -rf -- "${_tmp_dir}"' EXIT

mkdir -p "${_tmp_dir}/payload" "${_tmp_dir}/2025-01-01_00-00-00"
printf 'fixture\n' >"${_tmp_dir}/payload/setup.txt"
_bundle="${_tmp_dir}/supportLogs_2026-01-02_03-04-05_fixture.tar.xz"
tar -C "${_tmp_dir}/payload" -cJf "${_bundle}" .

_results="${_tmp_dir}/results.paths"
"${_repo_dir}/expand_hcpcs_support.sh" --no-healthcheck \
  --result-file "${_results}" -f "${_bundle}" >/dev/null

_expected="$(cd "${_tmp_dir}/2026-01-02_03-04-05" && pwd -P)"
[[ "$(wc -l <"${_results}")" -eq 1 ]]
grep -Fxq "${_expected}" "${_results}"
if grep -q '2025-01-01' "${_results}"; then
  echo "Stale extraction directory appeared in result file" >&2
  exit 1
fi

printf 'invalid\n' >"${_tmp_dir}/supportLogs_2026-02-03_04-05-06_invalid.tar.xz"
if "${_repo_dir}/expand_hcpcs_support.sh" --no-healthcheck \
  --result-file "${_results}" \
  -f "${_tmp_dir}/supportLogs_2026-02-03_04-05-06_invalid.tar.xz" >/dev/null 2>&1; then
  echo "Invalid support bundle unexpectedly succeeded" >&2
  exit 1
fi

echo "[OK] expansion result regression passed"
