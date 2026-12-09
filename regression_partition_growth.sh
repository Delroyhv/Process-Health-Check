#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

_tmp_dir=$(mktemp -d)
trap 'rm -rf -- "${_tmp_dir}"' EXIT

_input="${_tmp_dir}/partitionSplit.json"
cat >"${_input}" <<'EOF'
[
  {"date":"Jan 1, 2026, 1:00:00 AM","parentId":1,"firstChildId":2,"secondChildId":3,"leaderNodeInfo":"n1"},
  {"date":"Feb 1, 2026, 1:00:00 AM","parentId":4,"firstChildId":5,"secondChildId":6,"leaderNodeInfo":"n2"},
  {"date":"Mar 1, 2026, 1:00:00 AM","parentId":7,"firstChildId":8,"secondChildId":9,"leaderNodeInfo":"n3"},
  {"date":"Apr 1, 2026, 1:00:00 AM","parentId":10,"firstChildId":11,"secondChildId":12,"leaderNodeInfo":"n4"},
  {"date":"May 1, 2026, 1:00:00 AM","parentId":13,"firstChildId":14,"secondChildId":15,"leaderNodeInfo":"n5"},
  {"date":"Jun 1, 2026, 1:00:00 AM","parentId":16,"firstChildId":17,"secondChildId":18,"leaderNodeInfo":"n6"}
]
EOF

_out="${_tmp_dir}/out.txt"
(
  cd partition_growth
  GO111MODULE=off go run main.go -f "${_input}" -a >"${_out}"
)

grep -q -- "--- 6-Month Average Monthly Growth ---" "${_out}"
grep -q -- "avg_monthly_growth: 1 splits/month" "${_out}"
grep -q -- "2026-01: 1 splits" "${_out}"
grep -q -- "2026-06: 1 splits" "${_out}"
echo "[OK] partition_growth regression passed"
