#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

_tmp_dir=$(mktemp -d)
trap 'sudo rm -rf -- "${_tmp_dir}" >/dev/null 2>&1 || true' EXIT

_input_dir="${_tmp_dir}/dashinput"
mkdir -p "${_input_dir}"

cat >"${_input_dir}/dash-a.json" <<'EOF'
{"title":"dash-a"}
EOF

_archive_src="${_tmp_dir}/archive-src"
mkdir -p "${_archive_src}"
cat >"${_archive_src}/dash-b.json" <<'EOF'
{"title":"dash-b"}
EOF
(cd "${_archive_src}" && zip -q -r "${_input_dir}/dashboards.zip" .)

mkdir -p "${_tmp_dir}/bin"
_docker_stub="${_tmp_dir}/bin/docker"
cat >"${_docker_stub}" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
if [[ "$1" == "run" ]]; then
  exit 0
fi
if [[ "$1" == "rm" || "$1" == "stop" || "$1" == "ps" ]]; then
  exit 0
fi
if [[ "$1" == "image" && "${2:-}" == "rm" ]]; then
  exit 0
fi
exit 0
EOF
chmod +x "${_docker_stub}"

sudo env PATH="${_tmp_dir}/bin:$PATH" DOCKER_HOST=unix:///tmp/nonexistent \
  bash -lc "cd \"${_tmp_dir}\" && \"${PWD}/gsc_grafana.sh\" -d -D \"${_input_dir}\" --override=y" >/dev/null 2>&1
test -f "${_tmp_dir}/dashboards/dash-a.json"
test -f "${_tmp_dir}/dashboards/dash-b.json"
grep -q '"title":"dash-a"' "${_tmp_dir}/dashboards/dash-a.json"
grep -q '"title":"dash-b"' "${_tmp_dir}/dashboards/dash-b.json"
grep -q 'path: /var/lib/grafana/dashboards' "${_tmp_dir}/provisioning/dashboards/dashboards.yaml"

echo "[OK] gsc_grafana ingest regression passed"
