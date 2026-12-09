#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

_tmp_dir=$(mktemp -d)
trap 'rm -rf -- "${_tmp_dir}"' EXIT

mkdir -p "${_tmp_dir}/bundle"

cat >"${_tmp_dir}/bundle/get-config_aspen_alert-list.out" <<'EOF'
[
  {"timestamp": 1767225600000, "category":"ops", "description":"recent alert"},
  {"timestamp": 1262304000000, "category":"ops", "description":"old alert"}
]
EOF

cat >"${_tmp_dir}/bundle/get-config_aspen_system-info.out" <<'EOF'
{
  "events": [
    {"severity":"INFO","subject":"noise","message":"ignore","subsystem":"sys","timestamp":1767225600000},
    {"severity":"WARN","subject":"disk","message":"first","subsystem":"storage","timestamp":1767225600000},
    {"severity":"WARN","subject":"disk","message":"newest","subsystem":"storage","timestamp":1767228600000}
  ]
}
EOF

_out="${_tmp_dir}/out.log"
(
  cd chk_alerts
  GO111MODULE=off go run main.go --dir "${_tmp_dir}/bundle" --output "${_out}" --days 3650
)

grep -q -- "WARNING: 1 alerts in the past 3650 days" "${_out}"
grep -q -- "WARNING: 1 types of events in the past 3650 days" "${_out}"
grep -q -- "newest" "${_out}"
! grep -q -- "noise" "${_out}"
echo "[OK] chk_alerts regression passed"
