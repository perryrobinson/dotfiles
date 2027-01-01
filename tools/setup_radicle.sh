#!/usr/bin/env bash
# Install Radicle (rad, radicle-node, git-remote-rad)
# Git and OpenSSH are machine prerequisites; this only checks their versions.

set -euo pipefail

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$DOTFILES_DIR/tools/common.sh"

MIN_GIT_VERSION="2.47.0"
MIN_OPENSSH_VERSION="9.5"
RADICLE_HOME="${RAD_HOME:-$HOME/.radicle}"

# Radicle still runs on older versions, but reports them as unsupported
check_version() {
    local name="$1" found="$2" minimum="$3"
    if [ "$(printf '%s\n%s\n' "$minimum" "$found" | sort -V | head -n1)" = "$minimum" ]; then
        log_success "$name $found found"
    else
        log_warn "Radicle supports $name $minimum+ (found: ${found:-none}); upgrade it separately"
    fi
}

log_header "Radicle Setup"

log_section "Checking Prerequisites"
check_version "Git" "$(git --version 2>/dev/null | awk '{print $3}' || true)" "$MIN_GIT_VERSION"
check_version "OpenSSH" "$(ssh -V 2>&1 | sed -nE 's/^OpenSSH_([0-9.]+).*/\1/p' || true)" "$MIN_OPENSSH_VERSION"

log_section "Installing Radicle"
if [ -x "$RADICLE_HOME/bin/rad" ]; then
    log_info "Radicle is already installed"
else
    for dep in curl xz ssh-keygen; do
        command -v "$dep" &> /dev/null || die "$dep is required. Install it and re-run this script."
    done
    log_step 1 "Installing Radicle..."
    # Install with --no-modify-path since PATH is managed by tool_configs/radicle.sh
    curl --proto '=https' --tlsv1.2 -sSf https://radicle.dev/install \
        | sh -s -- --no-modify-path
    log_detail "Note: PATH is managed by ~/.tool_configs/radicle.sh"
fi
export PATH="$RADICLE_HOME/bin:$PATH"
rad --version &> /dev/null || die "Radicle installation failed: 'rad --version' did not run"
log_success "$(rad --version) ready"

log_section "Setup Complete"
log_info "Run 'source ~/.bashrc', then:"
log_kv "rad auth" "Create your Radicle identity"
log_kv "rad node start" "Start your node"
log_kv "rad init" "Publish the current Git repository"
