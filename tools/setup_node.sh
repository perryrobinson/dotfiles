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

# Target pnpm major version. Corepack's bundled `@latest` lags behind npm
# (it ships a hardcoded "known good" version map per Node release), so we
# resolve the actual latest in this major line from the npm registry.
# Bare-major fallback (`pnpm@11`) is intentional: corepack resolves bare
# majors against npm and bypasses the KGV map, so it stays current even if
# the dist-tag fetch fails. Do not "simplify" the fallback back to
# `pnpm@latest` — that re-introduces the stale-KGV bug.
PNPM_TARGET_MAJOR=11

get_latest_pnpm_version() {
    local major="$1"
    local version=""
    if command -v jq &> /dev/null; then
        version=$(curl -s --connect-timeout 5 --max-time 10 "https://registry.npmjs.org/-/package/pnpm/dist-tags" | jq -r ".\"latest-$major\"")
    else
        version=$(curl -s --connect-timeout 5 --max-time 10 "https://registry.npmjs.org/-/package/pnpm/dist-tags" | grep -Po "\"latest-$major\"\s*:\s*\"\K[^\"]+")
    fi
    if [ -z "$version" ] || [ "$version" = "null" ]; then
        echo ""
    else
        echo "$version"
    fi
}

ensure_pnpm() {
    if ! command -v corepack &> /dev/null; then
        log_error "corepack not found — it ships with Node 16.9+. Check your node installation."
        return 1
    fi
    log_step "Enabling corepack for pnpm..."
    corepack enable

    local pnpm_version
    pnpm_version=$(get_latest_pnpm_version "$PNPM_TARGET_MAJOR")
    if [ -z "$pnpm_version" ]; then
        log_detail "Could not resolve latest pnpm $PNPM_TARGET_MAJOR.x from npm; falling back to pnpm@$PNPM_TARGET_MAJOR"
        pnpm_version="$PNPM_TARGET_MAJOR"
    fi
    log_detail "Preparing pnpm@$pnpm_version via corepack..."
    corepack prepare "pnpm@$pnpm_version" --activate

    # Pre-create PNPM_HOME so global installs (`pnpm add -g`) work without
    # needing the user to run `pnpm setup` interactively. The PATH entry is
    # set in bash/tool_configs/node.sh.
    local pnpm_home="${PNPM_HOME:-$HOME/.local/share/pnpm}"
    mkdir -p "$pnpm_home"
}

ensure_typescript() {
    if ! command -v tsc &> /dev/null; then
        log_step "Installing TypeScript..."
        npm install -g typescript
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

NODE_MAJOR=24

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
# pnpm Setup (via corepack)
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
set -u
