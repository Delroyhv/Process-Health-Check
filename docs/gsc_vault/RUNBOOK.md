# gsc_vault runbook

## Prepare the vault

1. Build and check the CLI from the repository root:

   ```bash
   make vault-build
   make vault-test
   ```

2. Create a private parent directory and choose a stable vault path:

   ```bash
   install -d -m 700 "$HOME/.local/share/hcpcs"
   vault_file="$HOME/.local/share/hcpcs/credentials.vault"
   ```

3. Write each bucket's credentials. The terminal password prompt does not echo:

   ```bash
   ./gsc_vault -op write -file "$vault_file" -bucket reports
   ./gsc_vault -op write -file "$vault_file" -bucket archive
   ```

4. Confirm the intended user ID without printing the password:

   ```bash
   ./gsc_vault -op read -file "$vault_file" -bucket reports -field user
   ```

Each successful write creates or replaces the vault file with mode `0600`. The persistent `$vault_file.lock` file also has mode `0600` and coordinates concurrent writes. Keep the parent directory private.

## Change a bucket's credentials

Run `write` with the same `-bucket` value and enter the new user ID and password. The selected bucket's pair is replaced; other buckets remain. If only one field changed, enter the unchanged field again.

```bash
./gsc_vault -op write -file "$vault_file" -bucket reports
./gsc_vault -op read -file "$vault_file" -bucket reports -field user
```

There is no separate list or delete command. A typo in the bucket name creates a new entry, so use the exact name when updating or reading.

## Back up and restore

Back up the vault file together with the key used to encrypt it:

- If `GSC_VAULT_KEY` was set when the vault was written, later reads need the same value.
- Otherwise the CLI uses the current user's `~/.gsc_vault_seed`. Preserve that seed securely with the vault. It is created automatically if absent; a newly created seed cannot decrypt a vault encrypted with the old one.

Copy both files into a private backup location if the seed method is used:

```bash
install -d -m 700 "$HOME/private-backup"
cp -p "$vault_file" "$HOME/private-backup/credentials.vault"
cp -p "$HOME/.gsc_vault_seed" "$HOME/private-backup/gsc_vault_seed"
```

Restore the vault and its matching seed under the intended user's account, keeping both files private. If using `GSC_VAULT_KEY`, restore the vault and provide the same key to the calling process. The `.lock` file does not contain credentials and does not need a backup.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| `-file is required` | Supply the same `-file PATH` on both writes and reads. |
| `bucket "..." not found` | Check the exact `-bucket` name and file path. |
| `username is required` | For a piped or programmatic write, supply `-username USER`. |
| Decryption/authentication error | Check that the caller uses the same `GSC_VAULT_KEY` or the original `~/.gsc_vault_seed`. Do not overwrite the vault while investigating. |
| Cannot create a file | Create the parent directory and check its write permissions. |
| Password has an unexpected newline | A pipe stores stdin exactly. Use a producer that sends only the intended bytes, such as Python `subprocess.run(..., input=b"...")`. |

To check access without displaying credentials, run `make vault-test` for the CLI and then read only a known bucket's user ID. Avoid printing a password in logs or shell tracing.
