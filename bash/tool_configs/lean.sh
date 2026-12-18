#!/usr/bin/env bash
# Lean 4 configuration (elan + lean + lake)

export ELAN_HOME="${ELAN_HOME:-$HOME/.elan}"

# Add elan bin to PATH
[ -d "$ELAN_HOME/bin" ] && export PATH="$ELAN_HOME/bin:$PATH"

# Enable shell completions for elan
if command -v elan &> /dev/null; then
    eval "$(elan completions bash 2>/dev/null || true)"
fi
