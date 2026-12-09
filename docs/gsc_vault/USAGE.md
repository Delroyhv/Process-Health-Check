# gsc_vault usage guide

Run these examples from the repository root after `make vault-build`. The parent directory for the vault file must exist.

## Commands and options

| Option | Meaning |
| --- | --- |
| `-op write` | Add a bucket or replace its user ID and password. |
| `-op read` | Read a bucket's credentials. |
| `-file PATH` | Encrypted vault file used by `write` and `read`. |
| `-bucket NAME` | Select the bucket. Omit it only for the original single credential record. |
| `-username USER` | User ID to store. If omitted in a terminal, the CLI prompts for it. Required for a nonterminal write. |
| `-field user` | Write the user ID to stdout, with no added newline. `username` is also accepted. |
| `-field password` | Write the password to stdout, with no added newline. |
| `-field both` | Write a JSON object with `username` and `password` to stdout, followed by a newline. This is the default. |
| `-op encrypt` / `-op decrypt` | Original single-value encryption commands. Use `-stdin` to take input from stdin. |

`write` reads the password from the terminal without echo when stdin is a terminal. For a pipe, it consumes stdin until EOF and stores the exact bytes, including any newline. Never pass a password as a positional argument to `write`.

## Store and update a bucket

```bash
install -d -m 700 "$HOME/.local/share/hcpcs"
vault_file="$HOME/.local/share/hcpcs/credentials.vault"

# Type the user ID, then type the hidden password.
./gsc_vault -op write -file "$vault_file" -bucket reports

# Run the same command again to replace only the reports entry.
./gsc_vault -op write -file "$vault_file" -bucket reports
```

The command replaces both fields in the selected bucket. To preserve one field while changing the other, supply the current value again when writing.

For another program, pass the user ID as an argument and send the password to stdin. This Python example supplies demo values without putting the password in the CLI argument list:

```python
import subprocess

subprocess.run(
    ["./gsc_vault", "-op", "write", "-file", "credentials.vault",
     "-bucket", "reports", "-username", "report-user"],
    input=b"example-password",
    check=True,
)
```

## Retrieve one or both fields

```bash
./gsc_vault -op read -file "$vault_file" -bucket reports -field user
./gsc_vault -op read -file "$vault_file" -bucket reports -field password
./gsc_vault -op read -file "$vault_file" -bucket reports -field both
```

For applications, capture stdout instead of printing a password to a terminal:

```python
import json
import subprocess

base = ["./gsc_vault", "-op", "read", "-file", "credentials.vault",
        "-bucket", "reports"]
user_id = subprocess.check_output(base + ["-field", "user"])
password = subprocess.check_output(base + ["-field", "password"])
record = json.loads(subprocess.check_output(base + ["-field", "both"]))
```

Single-field output has no added newline, so callers can use the exact bytes. `both` returns JSON with `username` and `password` keys. A missing bucket or wrong vault key makes the command fail with a nonzero exit status and an error on stderr.

## Original single-value commands

The original commands remain available to existing callers:

```bash
ciphertext=$(printf '%s' 'example-value' | ./gsc_vault -op encrypt -stdin)
printf '%s' "$ciphertext" | ./gsc_vault -op decrypt -stdin
```

The original single credential record can also be read or written by omitting `-bucket`. Bucket records and the original record can coexist in one vault file.

## Makefile commands

```bash
make vault-build  # Build ./gsc_vault from gsc_vault.go
make vault-test   # Run only the vault regression checks
make vault-help   # Print the common CLI commands
make test         # Run all repository regression checks
```

Building requires Go and the dependencies in the repository's `go.mod`. The vault regression also uses `jq` and Python 3. `make test` runs additional project tests with their own dependencies and environment requirements.
