#!/usr/bin/env bash
set -euo pipefail

_script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_vault_tmp=$(mktemp -d)
trap 'rm -rf -- "${_vault_tmp}"' EXIT

go build -o "${_vault_tmp}/gsc_vault" "${_script_dir}/gsc_vault.go"

_vault_file="${_vault_tmp}/credentials.vault"
printf 'demo-password\nline2' | GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op write -file "${_vault_file}" -username demo-user

python3 -c 'import os, stat, sys; assert stat.S_IMODE(os.stat(sys.argv[1]).st_mode) == 0o600' "${_vault_file}"
GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -field both |
    jq -e '.username == "demo-user" and .password == "demo-password\nline2"' >/dev/null
[[ "$(GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -field user)" == demo-user ]]
printf 'demo-password\nline2' | cmp -s - <(GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -field password)

if GSC_VAULT_KEY=wrong-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" >/dev/null 2>&1; then
    echo "[FAIL] vault accepted the wrong key" >&2
    exit 1
fi

printf 'next-password' | GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op write -file "${_vault_file}" -username next-user
python3 -c 'import os, stat, sys; assert stat.S_IMODE(os.stat(sys.argv[1]).st_mode) == 0o600' "${_vault_file}"
GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -field both |
    jq -e '.username == "next-user" and .password == "next-password"' >/dev/null

printf 'bucket-a-password' | GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op write -file "${_vault_file}" -bucket bucket-a -username bucket-a-user
printf 'bucket-b-password' | GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op write -file "${_vault_file}" -bucket bucket-b -username bucket-b-user
[[ "$(GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -bucket bucket-a -field user)" == bucket-a-user ]]
printf 'bucket-b-password' | cmp -s - <(GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -bucket bucket-b -field password)
GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -bucket bucket-a -field both |
    jq -e '.username == "bucket-a-user" and .password == "bucket-a-password"' >/dev/null

printf 'updated-password' | GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op write -file "${_vault_file}" -bucket bucket-a -username updated-user
GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -bucket bucket-a -field both |
    jq -e '.username == "updated-user" and .password == "updated-password"' >/dev/null
[[ "$(GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -bucket bucket-b -field user)" == bucket-b-user ]]
[[ "$(GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -field user)" == next-user ]]
if GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op read -file "${_vault_file}" -bucket missing >/dev/null 2>&1; then
    echo "[FAIL] vault returned credentials for a missing bucket" >&2
    exit 1
fi
python3 -c 'import os, stat, sys; assert stat.S_IMODE(os.stat(sys.argv[1]).st_mode) == 0o600' "${_vault_file}"

_vault_cipher=$(printf 'legacy-password' | GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op encrypt --stdin)
[[ "$(printf '%s' "${_vault_cipher}" | GSC_VAULT_KEY=regression-key "${_vault_tmp}/gsc_vault" -op decrypt --stdin)" == legacy-password ]]

echo "[OK] gsc_vault regression passed"
