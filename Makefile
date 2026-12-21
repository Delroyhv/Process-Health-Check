SHELL := /usr/bin/env bash

VERSION := $(shell cat VERSION 2>/dev/null | tr -d '[:space:]')
# VERSION now contains 'v1.x.x', so BUNDLE_NAME will be 'process_health_v1.x.x'
BUNDLE_NAME ?= process_health_$(VERSION)
OUT ?= $(BUNDLE_NAME).tar.xz

.PHONY: bundle lint bash-n docs readme test vault-build vault-test vault-help

# See docs/gsc_vault/ for examples and operational instructions.
vault-build:
	@go build -o gsc_vault gsc_vault.go

vault-test:
	@./regression_vault.sh

vault-help:
	@echo 'Build:       make vault-build'
	@echo 'Test:        make vault-test'
	@echo 'Store:       ./gsc_vault -op write -file credentials.vault -bucket BUCKET'
	@echo 'Read user:   ./gsc_vault -op read -file credentials.vault -bucket BUCKET -field user'
	@echo 'Read secret: ./gsc_vault -op read -file credentials.vault -bucket BUCKET -field password'
	@echo 'Read both:   ./gsc_vault -op read -file credentials.vault -bucket BUCKET -field both'

readme:
	@sed -i 's/^\*\*Current version:\*\* .*/\*\*Current version:\*\* $(VERSION)/' README.md
	@echo "README.md updated to version $(VERSION)"

bundle: readme
	@echo "Archiving previous release bundles and SHA256s..."
	@mkdir -p archive
	@for f in process_health_v*.tar.xz process_health_v*.sha256 SHA256SUMS; do \
	  [ -f "$$f" ] && mv -v "$$f" archive/ || true; \
	done
	@echo "Creating $(OUT)"
	@if command -v go >/dev/null 2>&1; then \
	  echo "Building gsc_calc..."; \
	  go build -o gsc_calc gsc_calc.go; \
	  echo "Building gsc_vault..."; \
	  go build -o gsc_vault gsc_vault.go; \
	fi
	@tar -C . \
	  --exclude='./.git' \
	  --exclude='./.github' \
	  --exclude='./.claude' \
	  --exclude='*.tar.xz' \
	  --exclude='*.xz' \
	  --exclude='*.sha256' \
	  --exclude='./2026*' \
	  --exclude='./supportLogs*' \
	  --exclude='*.log' \
	  --exclude='*.log.*' \
	  --exclude='._*' \
	  --exclude='./test_*.sh' \
	  --exclude='./regression_*.sh' \
	  --exclude='./test_*.go' \
	  --exclude='./mock_curl.sh' \
	  --exclude='./CODE.md' \
	  --exclude='./collect_metrics.sh' \
	  --exclude='./chk_collected_metrics.sh' \
	  --exclude='./hcpcs_db' \
	  --exclude='./archive' \
	  --exclude='./dist' \
	  --exclude='./cd' \
	  --exclude='./get' \
	  --exclude='./go' \
	  --exclude='./init' \
	  --exclude='./mod' \
	  --exclude='./modernc.org' \
	  --exclude='./tidy' \
	  -cJf "/tmp/$(OUT)" . && mv "/tmp/$(OUT)" "$(OUT)"
	@echo "Wrote $(OUT)"

docs:
	@echo "Generating docs/ (Markdown + PDF) from man pages"
	@mkdir -p docs
	@for f in man/man1/*.1 man/man7/*.7; do \
	    base=$$(basename "$$f" | sed 's/\.[0-9]$$//'); \
	    pandoc -f man -t gfm "$$f" -o "docs/$${base}.md" && echo "  MD  docs/$${base}.md"; \
	    groff -mandoc -T ps "$$f" | ps2pdf - "docs/$${base}.pdf" && echo "  PDF docs/$${base}.pdf"; \
	done

bash-n:
	@echo "Running bash -n on scripts"
	@find . -type f -name '*.sh' -print0 | xargs -0 -n1 bash -n

lint:
	@echo "Running shellcheck (if installed)"
	@if command -v shellcheck >/dev/null 2>&1; then \
	  find . -type f -name '*.sh' -print0 | xargs -0 shellcheck; \
	else \
	  echo "shellcheck not installed"; \
	fi

test:
	@echo "Running repository regression checks"
	@$(MAKE) vault-test
	@./test_archive_validation.sh
	@./test_expand_results.sh
	@./regression_partition_growth.sh
	@./regression_chk_alerts.sh
	@./regression_gsc_grafana_ingest.sh
	@./test_gsc_grafana_datasources.sh
	@cd hcpcs_alertengine && go test ./...
	@cd hcpcs_db && go test ./...
