#!/usr/bin/env bash
# Install Lean 4 via elan
# elan manages Lean toolchains (lean, lake) and honours per-project lean-toolchain files

set -euo pipefail

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$DOTFILES_DIR/tools/common.sh"

ELAN_HOME="${ELAN_HOME:-$HOME/.elan}"

log_header "Lean 4 Setup (elan)"

log_section "Installing elan"

if command -v elan &> /dev/null; then
    log_info "elan is already installed, checking for updates..."
    elan self update || log_warn "elan self update failed; continuing with the installed version"
    log_success "elan updated"

    # Respect an existing default; only set stable when none is configured
    if ! grep -q '^default_toolchain' "$ELAN_HOME/settings.toml" 2>/dev/null; then
        log_step 1 "No default toolchain configured, setting stable..."
        elan default stable
    fi
else
    log_step 1 "Installing elan..."
    # Install with --no-modify-path since PATH is managed by tool_configs/lean.sh
    curl --proto '=https' --tlsv1.2 -sSf https://elan.lean-lang.org/elan-init.sh \
        | sh -s -- -y --no-modify-path --default-toolchain stable

    # Add to PATH for this session
    export PATH="$ELAN_HOME/bin:$PATH"
    log_success "elan installed"

    log_detail "Note: PATH is managed by ~/.tool_configs/lean.sh"
fi

# Verify installation (the first lean call downloads the default toolchain)
log_step 2 "Verifying toolchain (downloads it on first use)..."
if ! lean --version &> /dev/null; then
    die "Lean installation failed: 'lean --version' did not run"
fi
if ! lake --version &> /dev/null; then
    die "Lean installation failed: 'lake --version' did not run"
fi

log_success "lean $(lean --version | sed -E 's/.*version ([^,]+),.*/\1/') ready"
log_success "lake $(lake --version | awk '{print $3}') ready"

log_section "Setup Complete"
log_info "Quick reference:"
log_kv "elan show" "Show active and installed toolchains"
log_kv "elan update" "Update channel toolchains (e.g., stable)"
log_kv "lake new <name>" "Create a new package (add 'math' for a Mathlib project)"
log_kv "lake build" "Build the package"
log_kv "lake env lean <file>" "Check a file with the package's dependencies"
log_detail "Projects pin their Lean version in lean-toolchain; elan fetches it on demand."
