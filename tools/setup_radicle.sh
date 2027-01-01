#!/usr/bin/env bash
# Install Radicle and the newer Git and OpenSSH versions it requires
# Git comes from the git-core PPA. OpenSSH has no backport for older Ubuntu
# releases, so a private copy is built; the system ssh and sshd are untouched.

set -euo pipefail

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
source "$DOTFILES_DIR/tools/common.sh"

MIN_GIT_VERSION="2.47.0"
MIN_OPENSSH_VERSION="9.5"

# Bump this and re-run the script to pick up OpenSSH security releases
OPENSSH_VERSION="10.7p2"
OPENSSH_PREFIX="$HOME/.local/opt/openssh"
OPENSSH_URL="https://cdn.openbsd.org/pub/OpenBSD/OpenSSH"
# Damien Miller's release signing key
OPENSSH_KEY_FINGERPRINT="7168B983815A5EEF59A4ADFD2A3F414E736060BA"

RADICLE_HOME="${RAD_HOME:-$HOME/.radicle}"

version_ge() {
    [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n1)" = "$2" ]
}

# Print the version of an ssh binary, e.g. 10.7p2
openssh_version() {
    "$1" -V 2>&1 | sed -nE 's/^OpenSSH_([0-9.]+(p[0-9]+)?).*/\1/p'
}

git_version() {
    git --version 2>/dev/null | awk '{print $3}'
}

install_openssh() {
    local package missing=() build_dir archive
    for package in build-essential gnupg libssl-dev zlib1g-dev; do
        dpkg -s "$package" &> /dev/null || missing+=("$package")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        log_detail "Installing build dependencies: ${missing[*]}"
        sudo apt-get update >/dev/null
        sudo apt-get install -y "${missing[@]}" >/dev/null
    fi

    build_dir="$(mktemp -d)"
    # shellcheck disable=SC2064
    trap "rm -rf '$build_dir'" EXIT
    archive="$build_dir/openssh.tar.gz"

    log_detail "Downloading OpenSSH $OPENSSH_VERSION..."
    curl -fsSL -o "$archive" "$OPENSSH_URL/portable/openssh-$OPENSSH_VERSION.tar.gz"
    curl -fsSL -o "$archive.asc" "$OPENSSH_URL/portable/openssh-$OPENSSH_VERSION.tar.gz.asc"
    curl -fsSL -o "$build_dir/release-key.asc" "$OPENSSH_URL/RELEASE_KEY.asc"

    log_detail "Verifying the release signature..."
    mkdir -m 700 "$build_dir/gnupg"
    gpg --homedir "$build_dir/gnupg" --batch --quiet --import "$build_dir/release-key.asc" 2>/dev/null || true
    # The key file also holds retired keys, so require the pinned one
    gpg --homedir "$build_dir/gnupg" --batch --status-fd 1 \
        --verify "$archive.asc" "$archive" > "$build_dir/verify.status" 2>/dev/null \
        || die "OpenSSH signature verification failed"
    grep -q "^\[GNUPG:\] VALIDSIG .*$OPENSSH_KEY_FINGERPRINT" "$build_dir/verify.status" \
        || die "OpenSSH release was not signed by the expected key"

    log_detail "Building (this takes a minute or two)..."
    mkdir "$build_dir/src"
    tar -xzf "$archive" --strip-components=1 -C "$build_dir/src"
    if ! (
        cd "$build_dir/src"
        ./configure --prefix="$OPENSSH_PREFIX" \
            --sysconfdir="$OPENSSH_PREFIX/etc" \
            --with-privsep-path="$OPENSSH_PREFIX/var/empty"
        make -j"$(nproc)"
        make install-nokeys
    ) > "$build_dir/build.log" 2>&1; then
        tail -n 30 "$build_dir/build.log" >&2
        die "OpenSSH build failed"
    fi

    # Only useful for host-based auth as root; don't leave a setuid binary behind
    chmod u-s "$OPENSSH_PREFIX/libexec/ssh-keysign"
}

log_header "Radicle Setup"

log_section "OpenSSH (>= $MIN_OPENSSH_VERSION)"
system_ssh_version="$(openssh_version /usr/bin/ssh 2>/dev/null || true)"
if [ -n "$system_ssh_version" ] && version_ge "$system_ssh_version" "$MIN_OPENSSH_VERSION"; then
    log_success "System OpenSSH $system_ssh_version is new enough"
elif [ -x "$OPENSSH_PREFIX/bin/ssh" ] && \
     [ "$(openssh_version "$OPENSSH_PREFIX/bin/ssh")" = "$OPENSSH_VERSION" ]; then
    log_success "OpenSSH $OPENSSH_VERSION is already installed"
else
    log_step 1 "Building OpenSSH $OPENSSH_VERSION into $OPENSSH_PREFIX..."
    install_openssh
    log_success "OpenSSH $(openssh_version "$OPENSSH_PREFIX/bin/ssh") installed"
    log_detail "Note: PATH is managed by ~/.tool_configs/radicle.sh"
fi
[ -d "$OPENSSH_PREFIX/bin" ] && export PATH="$OPENSSH_PREFIX/bin:$PATH"

log_section "Git (>= $MIN_GIT_VERSION)"
if version_ge "$(git_version)" "$MIN_GIT_VERSION"; then
    log_success "Git $(git_version) is new enough"
else
    log_step 2 "Upgrading Git $(git_version) from the git-core PPA (needs sudo)..."
    if ! command -v add-apt-repository &> /dev/null; then
        sudo apt-get update >/dev/null
        sudo apt-get install -y software-properties-common >/dev/null
    fi
    sudo add-apt-repository -y ppa:git-core/ppa >/dev/null
    sudo apt-get update >/dev/null
    sudo apt-get install -y git >/dev/null
    hash -r
    version_ge "$(git_version)" "$MIN_GIT_VERSION" \
        || die "Git is still $(git_version) after the upgrade"
    log_success "Git $(git_version) installed"
fi

log_section "Radicle"
if [ -x "$RADICLE_HOME/bin/rad" ]; then
    log_info "Radicle is already installed"
else
    log_step 3 "Installing Radicle..."
    if ! command -v xz &> /dev/null; then
        sudo apt-get update >/dev/null
        sudo apt-get install -y xz-utils >/dev/null
    fi
    # PATH is managed by tool_configs/radicle.sh
    curl --proto '=https' --tlsv1.2 -sSf https://radicle.dev/install \
        | sh -s -- --no-modify-path
fi
export PATH="$RADICLE_HOME/bin:$PATH"
rad --version &> /dev/null || die "Radicle installation failed: 'rad --version' did not run"
log_success "$(rad --version) ready"

log_section "Setup Complete"
log_info "Run 'source ~/.bashrc', then:"
log_kv "rad auth" "Create your Radicle identity"
log_kv "rad node start" "Start your node"
log_kv "rad init" "Publish the current Git repository"
