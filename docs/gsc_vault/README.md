# gsc_vault

`gsc_vault` is a command-line credential store. One encrypted file can hold a user ID and password for each bucket name. A caller selects a bucket with `-bucket` and requests the user ID, password, or both. Writing an existing bucket replaces that bucket's pair and keeps other buckets.

## Start here

From the repository root:

```bash
make vault-build
make vault-test
make vault-help
install -d -m 700 "$HOME/.local/share/hcpcs"
./gsc_vault -op write -file "$HOME/.local/share/hcpcs/credentials.vault" -bucket reports
./gsc_vault -op read -file "$HOME/.local/share/hcpcs/credentials.vault" -bucket reports -field both
```

The `write` command prompts for the user ID and then accepts the password without displaying it. The `both` response is JSON, for example `{"username":"report-user","password":"example-password"}`. Treat that output as a secret.

## Guides

- [Usage guide](USAGE.md): command options, interactive and programmatic examples, and output formats.
- [Runbook](RUNBOOK.md): setup, backup, credential changes, and troubleshooting.
- [Repository Makefile](../../Makefile): `vault-build`, `vault-test`, `vault-help`, and the full `test` target.

The CLI also retains its original `encrypt` and `decrypt` operations. Omitting `-bucket` from `write` and `read` accesses the original single credential record in the same vault file.
