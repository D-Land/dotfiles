#!/usr/bin/env bash
#
# linux/install.sh -- the platform packages, then the two things apt cannot
# provide: a Neovim new enough for LazyVim, and `fd` under its own name.
#
# Run by script/bootstrap first, because everything after it needs zsh, git
# or curl; script/install skips it. Sourcing this file defines the functions
# and runs nothing.

DOTFILES_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)"; export DOTFILES_ROOT

# shellcheck source=script/log.sh
. "$DOTFILES_ROOT/script/log.sh"
# shellcheck source=script/lib.sh
. "$DOTFILES_ROOT/script/lib.sh"

UBUNTU_PACKAGES=(zsh git curl build-essential ack fd-find grc jq python3-pygments ripgrep shellcheck tmux)
UBUNTU_APT_COMMAND="sudo apt-get install -y ${UBUNTU_PACKAGES[*]}"
# binary:package pairs the set must leave on PATH.
UBUNTU_BINARIES="zsh:zsh git:git curl:curl gcc:build-essential ack:ack fdfind:fd-find grc:grc jq:jq pygmentize:python3-pygments rg:ripgrep shellcheck:shellcheck tmux:tmux"

# distro_id -> the ID field of /etc/os-release, or nothing.
distro_id () {
  ( # shellcheck source=/dev/null
    . /etc/os-release 2>/dev/null && printf '%s\n' "${ID:-}" ) || true
}

install_packages () {
  local distro decision
  local -a sudo_cmd=()
  info "linux packages"
  distro="$(distro_id)"
  case "$distro" in
    ubuntu) ;;
    *) fail "unsupported Linux distribution '${distro:-unknown}'. Install zsh, git, curl, a C compiler, ack, fd, grc, jq, Pygments, ripgrep, shellcheck and tmux yourself, then rerun script/bootstrap." ;;
  esac
  decision="$(sudo_mode)" || fail "installing packages needs root or sudo, and a NONINTERACTIVE run cannot ask for a password. Run this yourself, then rerun script/bootstrap: $UBUNTU_APT_COMMAND"
  case "$decision" in
    root) ;;
    sudo) sudo_cmd=(sudo -n) ;;
    interactive)
      user "installing packages needs your password"
      sudo -v || fail "sudo authentication failed. Run this yourself, then rerun script/bootstrap: $UBUNTU_APT_COMMAND"
      sudo_cmd=(sudo)
      ;;
  esac
  ${sudo_cmd[@]+"${sudo_cmd[@]}"} env DEBIAN_FRONTEND=noninteractive apt-get update -q \
    || fail "apt-get update failed; fix the error above and rerun script/bootstrap"
  ${sudo_cmd[@]+"${sudo_cmd[@]}"} env DEBIAN_FRONTEND=noninteractive apt-get install -y -q "${UBUNTU_PACKAGES[@]}" \
    || fail "package installation failed; fix the error above and rerun: $UBUNTU_APT_COMMAND"
  success "linux packages installed"
  # Drop the sudo ticket before install_neovim runs a downloaded binary.
  if [ "$decision" != root ]; then
    sudo -k 2>/dev/null || true
  fi
}

# verify_packages -> every binary the set provides is on PATH.
verify_packages () {
  local pair binary package missing=""
  for pair in $UBUNTU_BINARIES; do
    binary="${pair%%:*}"
    package="${pair#*:}"
    if ! command -v "$binary" >/dev/null 2>&1; then
      missing="$missing $binary ($package)"
    fi
  done
  if [ -n "$missing" ]; then
    fail "installed packages left no usable binary for:$missing. Reinstall them and rerun script/bootstrap: $UBUNTU_APT_COMMAND"
  fi
  success "linux packages verified"
}

# Staging paths for the Neovim install, removed by nvim_cleanup on every
# exit path, and the previous install while it is moved aside, put back by
# the same cleanup if the swap did not complete.
NVIM_TMP=""
NVIM_STAGING=""
NVIM_OLD=""
NVIM_DEST=""

nvim_restore_old () {
  if [ -n "$NVIM_OLD" ] && [ -e "$NVIM_OLD" ] && [ ! -e "$NVIM_DEST" ] && [ ! -L "$NVIM_DEST" ]; then
    mv -- "$NVIM_OLD" "$NVIM_DEST" || warn "could not restore the previous Neovim from $NVIM_OLD to $NVIM_DEST; move it back by hand"
  fi
  NVIM_OLD=""
}

nvim_cleanup () {
  if [ -n "$NVIM_TMP" ]; then rm -rf -- "$NVIM_TMP"; fi
  if [ -n "$NVIM_STAGING" ]; then rm -rf -- "$NVIM_STAGING"; fi
  NVIM_TMP=""; NVIM_STAGING=""
  nvim_restore_old
}

# install_neovim -> the release tarball into ~/.local/nvim, linked from
# ~/.local/bin/nvim, unless an adequate nvim already exists on PATH or at
# that link. Inert on a second run.
install_neovim () {
  local existing="" candidate version arch asset url
  info "neovim"
  for candidate in "$(command -v nvim 2>/dev/null || true)" "$HOME/.local/bin/nvim"; do
    if [ -n "$candidate" ] && [ -x "$candidate" ]; then
      version="$(nvim_version "$candidate")"
      if [ -n "$version" ] && version_ge "$version" "$NVIM_MIN_VERSION"; then
        existing="$candidate ($version)"
        break
      fi
    fi
  done
  if [ -n "$existing" ]; then
    success "neovim present: $existing"
    return 0
  fi
  case "$(uname -m)" in
    x86_64) arch=x86_64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) fail "no Neovim release asset for architecture $(uname -m)" ;;
  esac
  asset="nvim-linux-$arch.tar.gz"
  url="https://github.com/neovim/neovim/releases/latest/download/$asset"
  # Download, unpack and verify in a staging directory next to the final
  # one, then swap, so a bad archive never removes a working editor.
  local dest="$HOME/.local/nvim" old
  mkdir -p "$HOME/.local" "$HOME/.local/bin" || fail "could not create $HOME/.local/bin"
  NVIM_TMP="$(mktemp -d "${TMPDIR:-/tmp}/nvim-install.XXXXXX")" || fail "could not create a temp dir under ${TMPDIR:-/tmp}"
  NVIM_STAGING="$(mktemp -d "$HOME/.local/nvim.staging.XXXXXX")" || fail "could not create a staging dir under $HOME/.local"
  arm_cleanup nvim_cleanup
  curl -fsSL "$url" -o "$NVIM_TMP/$asset" || fail "could not download $url; check the network and rerun script/bootstrap"
  tar -xzf "$NVIM_TMP/$asset" -C "$NVIM_STAGING" --strip-components=1 \
    || fail "could not unpack $asset; the existing Neovim (if any) was left alone"
  version="$(nvim_version "$NVIM_STAGING/bin/nvim")"
  if [ -z "$version" ] || ! version_ge "$version" "$NVIM_MIN_VERSION"; then
    fail "downloaded Neovim reports '${version:-nothing}', expected $NVIM_MIN_VERSION or later; the existing Neovim (if any) was left alone"
  fi
  old="$dest.old.$$"
  NVIM_DEST="$dest"
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    NVIM_OLD="$old"
    mv -- "$dest" "$old" || fail "could not move $dest aside"
  fi
  if ! mv -- "$NVIM_STAGING" "$dest"; then
    nvim_restore_old
    fail "could not move the verified Neovim into $dest; restored the previous one"
  fi
  NVIM_STAGING=""
  NVIM_OLD=""
  if [ -e "$old" ] || [ -L "$old" ]; then
    rm -rf -- "$old" || warn "could not remove the previous Neovim at $old; delete it by hand"
  fi
  nvim_cleanup
  disarm_cleanup
  link_config "$dest/bin/nvim" "$HOME/.local/bin/nvim" "nvim link"
  success "neovim $version installed to $dest"
}

# link_fd -> Ubuntu installs fd-find's binary as fdfind; link fd to it under
# ~/.local/bin unless an fd is already on PATH. Inert on a second run.
link_fd () {
  local fdfind link="$HOME/.local/bin/fd"
  if command -v fd >/dev/null 2>&1; then
    success "fd present: $(command -v fd)"
    return 0
  fi
  fdfind="$(command -v fdfind 2>/dev/null || true)"
  if [ -z "$fdfind" ]; then
    fail "fdfind is not on PATH; install fd-find and rerun script/bootstrap"
  fi
  link_config "$fdfind" "$link" "fd link"
}

main () {
  if [ "$(uname -s)" != Linux ]; then
    fail "linux/install.sh is Linux only"
  fi
  require_valid_noninteractive
  install_packages
  verify_packages
  install_neovim
  link_fd
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  set -euo pipefail
  arm_exit_backstop
  main "$@"
fi
