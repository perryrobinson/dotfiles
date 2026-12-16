#!/usr/bin/env bash
# Install Node.js ecosystem: nvm, Node.js, npm, pnpm, TypeScript

set -eo pipefail

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$DOTFILES_DIR/tools/common.sh"

# =============================================================================
# Helper Functions
# =============================================================================

load_nvm() {
    export NVM_DIR="$HOME/.nvm"
    [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
}

get_latest_nvm_version() {
    # Resolve the tag from the releases/latest redirect instead of the REST
    # API: the API is rate-limited for unauthenticated callers (CI runners
    # share IPs) and returns an error body that `jq -r .tag_name` turns into
    # the literal string "null".
    local version=""
    version=$(curl -fsSIL -o /dev/null -w '%{url_effective}' \
        --connect-timeout 5 --max-time 10 \
        https://github.com/nvm-sh/nvm/releases/latest 2>/dev/null) || version=""
    version="${version##*/}"

    if [[ "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "$version"
    else
        echo "v0.42.0"  # Fallback version
    fi
}

# pnpm 12+ is a native executable with its own installer and `packageManager`
# version switching, so it no longer goes through corepack (which Node 25+
# does not bundle). The installer accepts a bare major and resolves the latest
# release in that line. It links pnpm into $PNPM_HOME/bin, which
# bash/tool_configs/node.sh puts on PATH ahead of nvm's node bin.
PNPM_TARGET_MAJOR=12

# Global CLIs installed with npm, pinned to a major so a new major is an
# explicit change here rather than a surprise on the next install.
TYPESCRIPT_TARGET_MAJOR=7

ensure_pnpm() {
    export PNPM_HOME="${PNPM_HOME:-$HOME/.local/share/pnpm}"
    export PATH="$PNPM_HOME/bin:$PATH"

    local installer
    installer=$(mktemp)
    # Fall back to the installer's GitHub release if get.pnpm.io is down.
    if ! curl -fsSL --connect-timeout 10 https://get.pnpm.io/install.sh -o "$installer" \
        && ! curl -fsSL --connect-timeout 10 https://github.com/pnpm/get.pnpm.io/releases/latest/download/install.sh -o "$installer"; then
        rm -f "$installer"
        log_error "Could not download the pnpm installer"
        return 1
    fi

    log_step "Installing pnpm $PNPM_TARGET_MAJOR.x (standalone)..."
    # PATH and PNPM_HOME are managed by bash/tool_configs/node.sh.
    PNPM_VERSION="$PNPM_TARGET_MAJOR" PNPM_NO_MODIFY_PATH=1 sh "$installer"
    rm -f "$installer"
}

ensure_typescript() {
    local current_major=0
    if command -v tsc &> /dev/null; then
        current_major=$(tsc --version | grep -oE '[0-9]+' | head -1)
    fi
    if [ "${current_major:-0}" -lt "$TYPESCRIPT_TARGET_MAJOR" ]; then
        log_step "Installing TypeScript $TYPESCRIPT_TARGET_MAJOR.x..."
        npm install -g "typescript@^$TYPESCRIPT_TARGET_MAJOR"
    else
        log_info "TypeScript already installed: $(tsc --version)"
    fi
}

# =============================================================================
# NVM Installation
# =============================================================================

log_header "Node.js Setup"

if [ ! -d "$HOME/.nvm" ]; then
    NVM_VERSION=$(get_latest_nvm_version)
    log_step 1 "Installing nvm $NVM_VERSION..."
    curl -fsSL "https://raw.githubusercontent.com/nvm-sh/nvm/$NVM_VERSION/install.sh" | bash
else
    log_info "nvm is already installed"
fi

load_nvm

# =============================================================================
# Node.js Installation
# =============================================================================

# Active LTS line (Node 26 "Lithium" is LTS until 2027-10-20).
NODE_MAJOR=26

if ! nvm ls "$NODE_MAJOR" &> /dev/null; then
    log_step 2 "Installing Node.js $NODE_MAJOR..."
    nvm install "$NODE_MAJOR"
else
    log_info "Node.js $NODE_MAJOR already installed: $(node --version)"
fi

log_step 3 "Setting Node.js $NODE_MAJOR as default..."
nvm alias default "$NODE_MAJOR"
nvm use "$NODE_MAJOR"

log_detail "Updating npm to latest..."
npm install -g npm@latest

# =============================================================================
# pnpm Setup (standalone)
# =============================================================================

ensure_pnpm

# =============================================================================
# TypeScript
# =============================================================================

ensure_typescript

# =============================================================================
# Done
# =============================================================================

log_success "Node.js setup complete!"
log_info "Node: $(node --version)"
log_info "npm:  $(npm --version)"

PNPM_VER="not installed"
if command -v pnpm &>/dev/null; then
    PNPM_VER=$(pnpm --version 2>/dev/null || echo "installed (version check failed)")
fi

TSC_VER="not installed"
if command -v tsc &>/dev/null; then
    TSC_VER=$(tsc --version)
fi

log_info "pnpm: $PNPM_VER"
log_info "tsc:  $TSC_VER"

log_info "Run 'source ~/.bashrc' or start a new terminal to use nvm"
