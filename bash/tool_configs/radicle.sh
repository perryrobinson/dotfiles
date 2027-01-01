#!/usr/bin/env bash
# Radicle configuration (rad, radicle-node, git-remote-rad)

# Add Radicle bin to PATH
[ -d "${RAD_HOME:-$HOME/.radicle}/bin" ] && export PATH="${RAD_HOME:-$HOME/.radicle}/bin:$PATH"

# Prefer the newer OpenSSH built by tools/setup_radicle.sh, when there is one
[ -d "$HOME/.local/opt/openssh/bin" ] && export PATH="$HOME/.local/opt/openssh/bin:$PATH"
