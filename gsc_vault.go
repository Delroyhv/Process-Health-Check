package main

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"syscall"

	"golang.org/x/term"
)

func getSecret() ([]byte, error) {
	key := os.Getenv("GSC_VAULT_KEY")
	if key == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return nil, err
		}
		seedFile := filepath.Join(home, ".gsc_vault_seed")
		data, err := os.ReadFile(seedFile)
		if errors.Is(err, os.ErrNotExist) {
			newSeed := make([]byte, 32)
			if _, err := io.ReadFull(rand.Reader, newSeed); err != nil {
				return nil, err
			}
			temp, err := os.CreateTemp(home, ".gsc_vault_seed-*")
			if err != nil {
				return nil, err
			}
			defer os.Remove(temp.Name())
			if _, err := io.WriteString(temp, hex.EncodeToString(newSeed)); err != nil {
				temp.Close()
				return nil, err
			}
			if err := temp.Sync(); err != nil {
				temp.Close()
				return nil, err
			}
			if err := temp.Close(); err != nil {
				return nil, err
			}
			if err := os.Link(temp.Name(), seedFile); err != nil && !errors.Is(err, os.ErrExist) {
				return nil, err
			}
			data, err = os.ReadFile(seedFile)
		}
		if err != nil {
			return nil, err
		}
		if len(data) == 0 {
			return nil, fmt.Errorf("vault seed is empty: %s", seedFile)
		}
		key = string(data)
	}
	hash := sha256.Sum256([]byte(key))
	return hash[:], nil
}

func encrypt(plaintext string) (string, error) {
	secret, err := getSecret()
	if err != nil {
		return "", err
	}
	block, err := aes.NewCipher(secret)
	if err != nil {
		return "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return "", err
	}
	ciphertext := gcm.Seal(nonce, nonce, []byte(plaintext), nil)
	return hex.EncodeToString(ciphertext), nil
}

func decrypt(cipherhex string) (string, error) {
	data, err := hex.DecodeString(cipherhex)
	if err != nil {
		return "", err
	}
	secret, err := getSecret()
	if err != nil {
		return "", err
	}
	block, err := aes.NewCipher(secret)
	if err != nil {
		return "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", err
	}
	nonceSize := gcm.NonceSize()
	if len(data) < nonceSize {
		return "", fmt.Errorf("ciphertext too short")
	}
	nonce, ciphertext := data[:nonceSize], data[nonceSize:]
	plaintext, err := gcm.Open(nil, nonce, ciphertext, nil)
	if err != nil {
		return "", err
	}
	return string(plaintext), nil
}

type credentials struct {
	Username string `json:"username"`
	Password string `json:"password"`
}

type vaultData struct {
	Username string                 `json:"username,omitempty"`
	Password string                 `json:"password,omitempty"`
	Buckets  map[string]credentials `json:"buckets,omitempty"`
}

func loadVaultFile(path string) (vaultData, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return vaultData{}, err
	}
	plaintext, err := decrypt(strings.TrimSpace(string(data)))
	if err != nil {
		return vaultData{}, err
	}
	var value vaultData
	if err := json.Unmarshal([]byte(plaintext), &value); err != nil {
		return vaultData{}, fmt.Errorf("invalid credentials file: %w", err)
	}
	if value.Username == "" && len(value.Buckets) == 0 {
		return vaultData{}, fmt.Errorf("invalid credentials file: no credentials found")
	}
	return value, nil
}

func writeVaultFile(path, bucket string, value credentials) error {
	if path == "" {
		return fmt.Errorf("-file is required for write")
	}
	lock, err := os.OpenFile(path+".lock", os.O_CREATE|os.O_RDWR, 0600)
	if err != nil {
		return err
	}
	defer lock.Close()
	if err := syscall.Flock(int(lock.Fd()), syscall.LOCK_EX); err != nil {
		return err
	}
	defer syscall.Flock(int(lock.Fd()), syscall.LOCK_UN)

	stored, err := loadVaultFile(path)
	if errors.Is(err, os.ErrNotExist) {
		stored = vaultData{}
	} else if err != nil {
		return err
	}
	if bucket == "" {
		stored.Username = value.Username
		stored.Password = value.Password
	} else {
		if stored.Buckets == nil {
			stored.Buckets = make(map[string]credentials)
		}
		stored.Buckets[bucket] = value
	}

	data, err := json.Marshal(stored)
	if err != nil {
		return err
	}
	ciphertext, err := encrypt(string(data))
	if err != nil {
		return err
	}

	file, err := os.CreateTemp(filepath.Dir(path), ".gsc_vault-*")
	if err != nil {
		return err
	}
	defer os.Remove(file.Name())

	if err := file.Chmod(0600); err != nil {
		file.Close()
		return err
	}
	if _, err := io.WriteString(file, ciphertext+"\n"); err != nil {
		file.Close()
		return err
	}
	if err := file.Sync(); err != nil {
		file.Close()
		return err
	}
	if err := file.Close(); err != nil {
		return err
	}
	return os.Rename(file.Name(), path)
}

func readVaultFile(path, bucket string) (credentials, error) {
	if path == "" {
		return credentials{}, fmt.Errorf("-file is required for read")
	}
	stored, err := loadVaultFile(path)
	if err != nil {
		return credentials{}, err
	}
	var value credentials
	if bucket == "" {
		value = credentials{Username: stored.Username, Password: stored.Password}
	} else {
		var found bool
		value, found = stored.Buckets[bucket]
		if !found {
			return credentials{}, fmt.Errorf("bucket %q not found", bucket)
		}
	}
	if value.Username == "" {
		return credentials{}, fmt.Errorf("credentials for bucket %q not found or username is empty", bucket)
	}
	return value, nil
}

func readUsername() (string, error) {
	fmt.Fprint(os.Stderr, "Username: ")
	var value []byte
	for {
		var one [1]byte
		_, err := os.Stdin.Read(one[:])
		if err != nil {
			return "", err
		}
		if one[0] == '\n' {
			return strings.TrimSuffix(string(value), "\r"), nil
		}
		value = append(value, one[0])
	}
}

func readPasswordInput() (string, error) {
	if term.IsTerminal(int(os.Stdin.Fd())) {
		fmt.Fprint(os.Stderr, "Password: ")
		data, err := term.ReadPassword(int(os.Stdin.Fd()))
		fmt.Fprintln(os.Stderr)
		return string(data), err
	}
	data, err := io.ReadAll(os.Stdin)
	return string(data), err
}

func main() {
	op := flag.String("op", "", "Operation: encrypt, decrypt, write, or read")
	stdin := flag.Bool("stdin", false, "For encrypt/decrypt, read input from stdin instead of argv")
	file := flag.String("file", "", "Encrypted file path for write or read")
	bucket := flag.String("bucket", "", "Bucket name for write or read (omit for legacy credentials)")
	username := flag.String("username", "", "Username to store with -op write")
	field := flag.String("field", "both", "Field to return with -op read: user, password, or both")
	flag.Parse()

	if *op == "write" {
		if *file == "" {
			fmt.Fprintln(os.Stderr, "Error: -file is required for write")
			os.Exit(1)
		}
		if flag.NArg() != 0 {
			fmt.Fprintln(os.Stderr, "Error: write reads the password from stdin; do not pass it as an argument")
			os.Exit(1)
		}
		user := *username
		var err error
		if user == "" && term.IsTerminal(int(os.Stdin.Fd())) {
			user, err = readUsername()
		}
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error: %v\n", err)
			os.Exit(1)
		}
		if user == "" {
			fmt.Fprintln(os.Stderr, "Error: username is required (use -username for non-terminal input)")
			os.Exit(1)
		}
		password, err := readPasswordInput()
		if err == nil {
			err = writeVaultFile(*file, *bucket, credentials{Username: user, Password: password})
		}
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error: %v\n", err)
			os.Exit(1)
		}
		return
	}
	if *op == "read" {
		if *file == "" {
			fmt.Fprintln(os.Stderr, "Error: -file is required for read")
			os.Exit(1)
		}
		if flag.NArg() != 0 {
			fmt.Fprintln(os.Stderr, "Error: read takes no password argument")
			os.Exit(1)
		}
		value, err := readVaultFile(*file, *bucket)
		if err == nil {
			switch *field {
			case "user", "username":
				_, err = io.WriteString(os.Stdout, value.Username)
			case "password":
				_, err = io.WriteString(os.Stdout, value.Password)
			case "both":
				err = json.NewEncoder(os.Stdout).Encode(value)
			default:
				err = fmt.Errorf("-field must be user, password, or both")
			}
		}
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error: %v\n", err)
			os.Exit(1)
		}
		return
	}

	var val string
	if *stdin {
		var err error
		if *op == "encrypt" {
			val, err = readPasswordInput()
		} else {
			var data []byte
			data, err = io.ReadAll(os.Stdin)
			val = string(data)
		}
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error: %v\n", err)
			os.Exit(1)
		}
	} else {
		if flag.NArg() < 1 {
			os.Exit(1)
		}
		val = flag.Arg(0)
	}
	switch *op {
	case "encrypt":
		res, err := encrypt(val)
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error: %v\n", err)
			os.Exit(1)
		}
		fmt.Println(res)
	case "decrypt":
		res, err := decrypt(val)
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error: %v\n", err)
			os.Exit(1)
		}
		fmt.Println(res)
	default:
		os.Exit(1)
	}
}
