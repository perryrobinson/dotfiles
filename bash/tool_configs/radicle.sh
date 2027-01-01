#!/usr/bin/env bash
# Radicle configuration (rad, radicle-node, git-remote-rad)

# Add Radicle bin to PATH
[ -d "${RAD_HOME:-$HOME/.radicle}/bin" ] && export PATH="${RAD_HOME:-$HOME/.radicle}/bin:$PATH"
