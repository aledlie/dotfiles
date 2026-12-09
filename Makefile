# Dotfiles Makefile

.PHONY: help install backup clean test test-syntax test-suite lint

# Absolute path to this repo (matches install.sh's DOTFILES_DIR resolution).
# Used to tell repo symlinks apart from real files during backup/clean.
# ?= honors a DOTFILES_DIR override from the environment, just like install.sh's
# ${DOTFILES_DIR:-...}; otherwise realpath (a GNU make builtin, not the shell
# command) resolves symlinks to match install.sh's `pwd -P`, keeping the
# repo-symlink case-matches stable.
DOTFILES_DIR ?= $(patsubst %/,%,$(dir $(realpath $(lastword $(MAKEFILE_LIST)))))

# Files install.sh symlinks into $HOME — the $HOME target column of the shared
# symlinks.conf manifest (single source of truth, also read by install.sh).
DOTFILES := $(shell awk 'NF && $$1 !~ /^\#/ {print $$2}' $(DOTFILES_DIR)/symlinks.conf)

# Bash-parsed files for `make lint` (shellcheck has no zsh support, so the zsh
# files get only `zsh -n` in test-syntax). git/git-prompt.sh is vendored upstream.
LINT_FILES := shell/bash/bashrc shell/bash/bash_profile shell/common.sh \
	shell/functions.sh shell/aliases.sh shell/doppler-secrets.sh shell/otel.sh shell/claude.sh \
	shell/bash/prompt.bash install.sh $(wildcard tests/*.sh)

# Default target
help:
	@echo "Available targets:"
	@echo "  install      - Install dotfiles (create symlinks)"
	@echo "  backup       - Backup existing dotfiles"
	@echo "  clean        - Remove symlinks (restore from backup)"
	@echo "  test         - Run syntax checks + test suite"
	@echo "  test-syntax  - Syntax-check shell files (bash -n / zsh -n)"
	@echo "  test-suite   - Run tests/test-*.sh"
	@echo "  lint         - shellcheck the bash files (warnings and errors)"
	@echo "  help         - Show this help message"

# Install dotfiles
install:
	@echo "Installing dotfiles..."
	@./install.sh

# Backup existing dotfiles (matches install.sh timestamped layout).
# Non-destructive: copies (cp -RP) and leaves originals in place, unlike
# install.sh's backup_file which moves (mv -f) them out of $HOME to make room
# for symlinks.
# Skips symlinks that already point into the repo: those have no original
# worth saving, and snapshotting them would make `clean` restore them.
backup:
	@echo "Creating backup of existing dotfiles..."
	@dest="$$HOME/.dotfiles.backup/$$(date +%Y%m%dT%H%M%S)-$$$$"; \
	for file in $(DOTFILES); do \
		target="$$HOME/$$file"; \
		{ [ -e "$$target" ] || [ -L "$$target" ]; } || continue; \
		case "$$(readlink "$$target" 2>/dev/null)" in \
			"$(DOTFILES_DIR)"/*) echo "Skipping $$file (symlink into repo)"; continue ;; \
		esac; \
		mkdir -p "$$dest/$$(dirname "$$file")"; \
		echo "Backing up $$file"; \
		cp -RP "$$target" "$$dest/$$file"; \
	done; \
	if [ -d "$$dest" ]; then echo "Backup created at $$dest"; else echo "Nothing to back up"; fi

# Clean installation: remove repo symlinks, then restore originals.
# Only removes symlinks that point into the repo (never real files), and
# restores per-file — only files this repo manages, only when absent in $HOME,
# never re-creating a repo symlink captured in an older backup.
clean:
	@echo "Removing dotfiles symlinks..."
	@for file in $(DOTFILES); do \
		target="$$HOME/$$file"; \
		[ -L "$$target" ] || continue; \
		case "$$(readlink "$$target" 2>/dev/null)" in \
			"$(DOTFILES_DIR)"/*) echo "Removing symlink $$file"; rm "$$target" ;; \
			*) echo "Leaving $$file (not a repo symlink)" ;; \
		esac; \
	done
	@echo "Restoring from most recent backup if available..."
	@latest=$$(ls -1d "$$HOME"/.dotfiles.backup/*/ 2>/dev/null | sort | tail -n1); \
	latest=$${latest%/}; \
	if [ -z "$$latest" ] || [ ! -d "$$latest" ]; then echo "No backup found"; exit 0; fi; \
	echo "Restoring from $$latest"; \
	for file in $(DOTFILES); do \
		src="$$latest/$$file"; \
		{ [ -e "$$src" ] || [ -L "$$src" ]; } || continue; \
		case "$$(readlink "$$src" 2>/dev/null)" in \
			"$(DOTFILES_DIR)"/*) echo "Skipping $$file (backup is a repo symlink)"; continue ;; \
		esac; \
		if [ -e "$$HOME/$$file" ] || [ -L "$$HOME/$$file" ]; then \
			echo "Skipping $$file (already present)"; continue; \
		fi; \
		echo "Restoring $$file"; \
		mkdir -p "$$HOME/$$(dirname "$$file")"; \
		cp -RP "$$src" "$$HOME/$$file"; \
	done

# Test shell configurations
test: test-syntax test-suite

test-syntax:
	@echo "=== Syntax checks ==="
	@failed=0; \
	bash -n shell/bash/bashrc && echo "  ✓ bashrc" || { echo "  ✗ bashrc"; failed=1; }; \
	bash -n shell/bash/bash_profile && echo "  ✓ bash_profile" || { echo "  ✗ bash_profile"; failed=1; }; \
	bash -n shell/common.sh && echo "  ✓ common.sh" || { echo "  ✗ common.sh"; failed=1; }; \
	bash -n shell/functions.sh && echo "  ✓ functions.sh" || { echo "  ✗ functions.sh"; failed=1; }; \
	bash -n shell/aliases.sh && echo "  ✓ aliases.sh" || { echo "  ✗ aliases.sh"; failed=1; }; \
	bash -n shell/doppler-secrets.sh && echo "  ✓ doppler-secrets.sh" || { echo "  ✗ doppler-secrets.sh"; failed=1; }; \
	bash -n shell/otel.sh && echo "  ✓ otel.sh" || { echo "  ✗ otel.sh"; failed=1; }; \
	bash -n shell/claude.sh && echo "  ✓ claude.sh" || { echo "  ✗ claude.sh"; failed=1; }; \
	bash -n shell/bash/prompt.bash && echo "  ✓ prompt.bash" || { echo "  ✗ prompt.bash"; failed=1; }; \
	if command -v zsh >/dev/null 2>&1; then \
		zsh -n shell/zsh/zshenv && echo "  ✓ zshenv" || { echo "  ✗ zshenv"; failed=1; }; \
		zsh -n shell/zsh/zprofile && echo "  ✓ zprofile" || { echo "  ✗ zprofile"; failed=1; }; \
		zsh -n shell/zsh/zshrc && echo "  ✓ zshrc" || { echo "  ✗ zshrc"; failed=1; }; \
		zsh -n shell/zsh/prompt.zsh && echo "  ✓ prompt.zsh" || { echo "  ✗ prompt.zsh"; failed=1; }; \
		zsh -n shell/zsh/doppler-secrets.zsh && echo "  ✓ doppler-secrets.zsh" || { echo "  ✗ doppler-secrets.zsh"; failed=1; }; \
	else \
		echo "  - zsh files (skipped: zsh not installed)"; \
	fi; \
	exit $$failed

# Settings (shell=bash, disabled checks) live in .shellcheckrc.
lint:
	@command -v shellcheck >/dev/null 2>&1 || { echo "shellcheck not installed (brew install shellcheck)"; exit 1; }
	@echo "=== shellcheck ==="
	@shellcheck --severity=warning $(LINT_FILES) && echo "  ✓ $(words $(LINT_FILES)) files clean"

test-suite:
	@echo ""
	@if ! ls tests/test-*.sh >/dev/null 2>&1; then \
		echo "  No test files found in tests/"; exit 0; \
	fi; \
	failed=""; \
	for t in tests/test-*.sh; do \
		echo "--- Running $$t ---"; \
		bash "$$t" || failed="$$failed $$t"; \
		echo ""; \
	done; \
	if [ -n "$$failed" ]; then echo "Failed test files:$$failed"; exit 1; fi
