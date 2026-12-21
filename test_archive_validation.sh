#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

_repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_tmp_dir=$(mktemp -d)
trap 'rm -rf -- "${_tmp_dir}"' EXIT

# shellcheck disable=SC1091
. "${_repo_dir}/gsc_core.sh"
trap 'gsc_cleanup; rm -rf -- "${_tmp_dir}"' EXIT

printf 'not a tar archive\n' >"${_tmp_dir}/invalid.tar"
if gsc_validate_tar_members "${_tmp_dir}/invalid.tar" >/dev/null 2>&1; then
  echo "Invalid archive passed validation" >&2
  exit 1
fi

mkdir -p "${_tmp_dir}/safe"
printf 'ok\n' >"${_tmp_dir}/safe/dashboard.json"
tar -C "${_tmp_dir}/safe" -cf "${_tmp_dir}/safe.tar" dashboard.json
gsc_validate_tar_members "${_tmp_dir}/safe.tar"

tar -C "${_tmp_dir}/safe" --transform='s|dashboard.json|../escape.json|' \
  -cf "${_tmp_dir}/unsafe.tar" dashboard.json
if gsc_validate_tar_members "${_tmp_dir}/unsafe.tar" >/dev/null 2>&1; then
  echo "Traversal archive passed validation" >&2
  exit 1
fi

echo "[OK] archive validation regression passed"
