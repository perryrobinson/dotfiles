#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
IMAGE_NAME="dotfiles-test"

cleanup() { docker rmi -f "$IMAGE_NAME" 2>/dev/null || true; }
trap cleanup EXIT

echo "==> Building test image..."
docker build -t "$IMAGE_NAME" -f "$SCRIPT_DIR/Dockerfile" "$REPO_DIR"

echo "==> Running install..."
docker run --name "${IMAGE_NAME}-run" \
    -e DOTFILES_CI=1 \
    "$IMAGE_NAME" \
    bash -c '
        cd ~/dotfiles
        chmod +x install.sh tools/*.sh
        ./install.sh
    '

# Commit the installed state so smoke tests run against it
docker commit "${IMAGE_NAME}-run" "${IMAGE_NAME}:installed" >/dev/null
docker rm "${IMAGE_NAME}-run" >/dev/null

echo "==> Running smoke tests..."
docker run --rm -e DOTFILES_CI=1 "${IMAGE_NAME}:installed" bash -c '
    set -euo pipefail
    FAIL=0

    check() {
        local desc="$1"; shift
        if "$@" >/dev/null 2>&1; then
            echo "  PASS: $desc"
        else
            echo "  FAIL: $desc"
            FAIL=1
        fi
    }

    # Source tool configs the same way bashrc does (without interactive guard)
    # Disable strict mode: third-party scripts (SDKMAN, nvm) use unbound
    # variables and have commands that return non-zero during init
    set +eu
    source ~/.bash_paths 2>/dev/null || true
    for f in ~/.tool_configs/*.sh; do
        [ -f "$f" ] && source "$f"
    done
    set -eu

    echo "--- Symlinks ---"
    check "~/.bashrc is a symlink"       test -L ~/.bashrc
    check "~/.bash_aliases is a symlink"  test -L ~/.bash_aliases
    check "~/.tmux.conf is a symlink"     test -L ~/.tmux.conf

    echo "--- Tools on PATH ---"
    check "node is on PATH"    command -v node
    check "npm is on PATH"     command -v npm
    check "npx is on PATH"     command -v npx
    check "java is on PATH"    command -v java
    check "python3 is on PATH" command -v python3
    check "go is on PATH"      command -v go
    check "rustc is on PATH"   command -v rustc
    check "elan is on PATH"    command -v elan
    check "lean is on PATH"    command -v lean
    check "lake is on PATH"    command -v lake
    check "bun is on PATH"     command -v bun
    check "nvim is on PATH"    command -v nvim
    check "pnpm is on PATH"    command -v pnpm
    check "rad is on PATH"     command -v rad

    echo "--- Tools actually work ---"
    check "node runs"    node --version
    check "npm runs"     npm --version
    check "python3 runs" python3 --version
    check "go runs"      go version
    check "rustc runs"   rustc --version
    check "elan runs"    elan --version
    check "lean runs"    lean --version
    check "lake runs"    lake --version
    check "elan default is stable" grep -q "^default_toolchain = \"stable\"" ~/.elan/settings.toml
    check "rad runs"     rad --version
    check "git is 2.47+" bash -c "printf \"2.47\n%s\n\" \"\$(git --version | cut -d\" \" -f3)\" | sort -VC"
    check "ssh is 9.5+"  bash -c "printf \"9.5\n%s\n\" \"\$(ssh -V 2>&1 | sed -E \"s/^OpenSSH_([0-9.]+).*/\1/\")\" | sort -VC"
    check "java runs"    java -version
    check "bun runs"     bun --version
    check "pnpm runs"    pnpm --version
    check "pnpm is 12+"  bash -c "[ \"\$(pnpm --version | cut -d. -f1)\" -ge 12 ]"
    check "pnpm is standalone" bash -c "[ \"\$(command -v pnpm)\" = \"\$PNPM_HOME/bin/pnpm\" ]"
    check "node is 26+"  bash -c "[ \"\$(node -p process.versions.node | cut -d. -f1)\" -ge 26 ]"
    check "tsc is 7+"    bash -c "tsc --version | grep -qE \"Version (7|[89]|[1-9][0-9])\\.\""

    echo "--- Android toolchain (offline checks only; SDK is not installed in CI) ---"
    check "setup_android.sh parses"        bash -n ~/dotfiles/tools/setup_android.sh
    check "android.sh sourced without SDK" bash -c "source ~/.tool_configs/android.sh"
    check "ANDROID_HOME unset without SDK" bash -c "source ~/.tool_configs/android.sh; [ -z \"\${ANDROID_HOME:-}\" ]"

    echo "--- Node visible to subprocesses ---"
    check "node found by env"  env which node
    check "node works in bash -c" bash -c "node --version"

    echo "--- AI guidance verification ---"
    cd ~/dotfiles
    uv run --no-project test/verify-ai-steering.py
    uv run --no-project test/verify-justfiles-skill.py
    uv run --no-project test/verify-ai-installer.py

    if [ "$FAIL" -ne 0 ]; then
        echo "SMOKE TESTS FAILED"
        exit 1
    fi
    echo "ALL SMOKE TESTS PASSED"
'

docker rmi -f "${IMAGE_NAME}:installed" 2>/dev/null || true
echo "==> Done."
