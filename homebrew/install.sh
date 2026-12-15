#!/usr/bin/env bash
# Install Homebrew and core packages, or applications with --apps.
# The apps pass preserves installed versions and installs Rosetta when needed.

DOTFILES_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)"; export DOTFILES_ROOT

# shellcheck source=script/log.sh
. "$DOTFILES_ROOT/script/log.sh"
# shellcheck source=script/lib.sh
. "$DOTFILES_ROOT/script/lib.sh"

HOMEBREW_INSTALLER_URL="https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh"

# find_brew -> prints the brew binary at the Apple Silicon or Intel prefix,
# or on PATH; returns 1 when there is none.
find_brew () {
  local candidate
  for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  command -v brew 2>/dev/null
}

# xcode_license_decision DEVELOPER_DIR XCODEBUILD_AVAILABLE STATUS OUTPUT
# -> prints "skip" or "ok", or fails. STATUS is the exit status of
# `xcodebuild -license check` and OUTPUT its combined output.
#
# The check needs full Xcode; on a CLT-only machine xcodebuild is a stub
# that fails for that reason alone. So: skip when the developer dir is empty
# or is the CommandLineTools one, when xcodebuild is absent, or when its
# output says it requires full Xcode. Status 0 is ok. Recognised refusal
# output names the accept command. Any other failure fails closed with the
# output, rather than being reported as an accepted license.
xcode_license_decision () {
  local developer_dir="$1" available="$2" status="$3" output="$4"
  case "$developer_dir" in
    ""|*CommandLineTools*)
      printf 'skip\n'
      return 0
      ;;
  esac
  if [ "$available" != 1 ]; then
    printf 'skip\n'
    return 0
  fi
  case "$output" in
    *"requires Xcode"*|*"command line tools instance"*)
      printf 'skip\n'
      return 0
      ;;
    *[Ll]icense*agree*|*agree*[Ll]icense*|*"license"*"not been accepted"*)
      fail "the Xcode license has not been accepted. Run 'sudo xcodebuild -license accept' and rerun homebrew/install.sh."
      ;;
  esac
  if [ "$status" != 0 ]; then
    fail "xcodebuild -license check failed with status $status and unrecognised output: ${output:-(none)}. Run 'xcodebuild -license check' yourself, fix the cause, and rerun homebrew/install.sh."
  fi
  printf 'ok\n'
}

check_xcode_license () {
  local developer_dir available=0 status=0 output="" decision
  developer_dir="$(xcode-select -p 2>/dev/null || true)"
  if command -v xcodebuild >/dev/null 2>&1; then
    available=1
    output="$(xcodebuild -license check 2>&1)" || status=$?
  fi
  decision="$(xcode_license_decision "$developer_dir" "$available" "$status" "$output")" || return 1
  case "$decision" in
    ok) success "xcode license accepted" ;;
    skip) success "xcode license check not needed (Command Line Tools only)" ;;
  esac
}

# The downloaded installer, removed by installer_cleanup on every exit path.
HOMEBREW_INSTALLER_TMP=""

installer_cleanup () {
  if [ -n "$HOMEBREW_INSTALLER_TMP" ]; then
    rm -f -- "$HOMEBREW_INSTALLER_TMP"
    HOMEBREW_INSTALLER_TMP=""
  fi
}

# require_passwordless_sudo WHAT COMMAND -> under NONINTERACTIVE, fails
# unless sudo exists and needs no password, with a message that
# distinguishes the two and names COMMAND as the interactive way to do WHAT.
# Interactive runs pass through: the prompt is Homebrew's own.
require_passwordless_sudo () {
  local what="$1" command="$2"
  if is_interactive; then
    return 0
  fi
  if ! command -v sudo >/dev/null 2>&1; then
    fail "sudo is not available and a NONINTERACTIVE run cannot $what without it. Run this yourself, interactively: $command"
  fi
  if ! sudo -n true 2>/dev/null; then
    fail "sudo needs a password and a NONINTERACTIVE run cannot supply one to $what. Run this yourself, interactively: $command (or grant passwordless sudo and rerun)"
  fi
}

# trust_brewfile_taps FILE -> trusts every tap FILE names. Trusting a tap
# lets Homebrew run that tap's Ruby on install and upgrade; the trust is
# recorded in ~/.homebrew/trust.json and is idempotent.
trust_brewfile_taps () {
  local file="$1" tap
  while IFS= read -r tap; do
    [ -n "$tap" ] || continue
    "$BREW" trust --tap "$tap" >/dev/null \
      || fail "brew trust --tap $tap failed; run it yourself and rerun $(shell_quote "$DOTFILES_ROOT/homebrew/install.sh")"
    success "trusted tap $tap (named in $(basename "$file"))"
  done < <(brewfile_taps "$file")
}

# install_homebrew -> downloads the official installer to a temp file and
# runs it. The installer treats any non-empty NONINTERACTIVE as unattended,
# so it gets exactly 1 or nothing.
install_homebrew () {
  require_passwordless_sudo "install Homebrew" "$(shell_quote "$DOTFILES_ROOT/homebrew/install.sh")"
  HOMEBREW_INSTALLER_TMP="$(mktemp "${TMPDIR:-/tmp}/homebrew-install.XXXXXX")" || fail "could not create a temp file under ${TMPDIR:-/tmp}"
  arm_cleanup installer_cleanup
  info "downloading the Homebrew installer"
  if ! curl -fsSL "$HOMEBREW_INSTALLER_URL" -o "$HOMEBREW_INSTALLER_TMP"; then
    fail "could not download the Homebrew installer from $HOMEBREW_INSTALLER_URL. Check the network and rerun."
  fi
  info "running the Homebrew installer"
  if is_interactive; then
    env -u NONINTERACTIVE /bin/bash "$HOMEBREW_INSTALLER_TMP" || fail "the Homebrew installer failed; see its output above."
  else
    NONINTERACTIVE=1 /bin/bash "$HOMEBREW_INSTALLER_TMP" || fail "the Homebrew installer failed; see its output above."
  fi
  installer_cleanup
  disarm_cleanup
}

# brewfile_taps FILE -> prints one tap per line from FILE's `tap "..."`
# lines.
brewfile_taps () {
  sed -nE 's/^[[:space:]]*tap[[:space:]]+"([^"]+)".*$/\1/p' "$1"
}

# rosetta_wanted BREWFILE ARM64 -> 0 when BREWFILE installs a cask that asks
# for Rosetta 2 on first launch (docker-desktop) and the machine is Apple
# Silicon (ARM64 is 1).
rosetta_wanted () {
  local brewfile="$1" arm64="$2"
  [ "$arm64" = 1 ] && grep -qE '^[[:space:]]*cask[[:space:]]+"docker-desktop"' "$brewfile"
}

rosetta_installed () {
  /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null
}

# install_rosetta -> installs Rosetta 2 unless present. Try softwareupdate as
# the current user first, then fall back to sudo if it fails. Inert once
# installed. Returns 1 (not fail) so the apps pass can name the retry.
install_rosetta () {
  local retry="softwareupdate --install-rosetta --agree-to-license"
  if rosetta_installed; then
    success "Rosetta 2 present"
    return 0
  fi
  info "installing Rosetta 2 (Docker Desktop asks for it on first launch)"
  if ! softwareupdate --install-rosetta --agree-to-license; then
    if is_interactive; then
      sudo softwareupdate --install-rosetta --agree-to-license || { warn "Rosetta 2 install failed. Retry with: sudo $retry"; return 1; }
    elif sudo -n true 2>/dev/null; then
      sudo -n softwareupdate --install-rosetta --agree-to-license || { warn "Rosetta 2 install failed. Retry with: sudo $retry"; return 1; }
    else
      warn "Rosetta 2 install needs a password and this is a NONINTERACTIVE run. Retry with: sudo $retry"
      return 1
    fi
  fi
  if ! rosetta_installed; then
    warn "softwareupdate finished but Rosetta 2 is still not usable. Retry with: $retry"
    return 1
  fi
  success "Rosetta 2 installed"
}

BREW=""

main () {
  local mode=core arm64=0 self retry_apps
  case "${1:-}" in
    "") ;;
    --apps) mode=apps ;;
    *) fail "usage: homebrew/install.sh [--apps]" ;;
  esac
  require_valid_noninteractive
  if [ "$(id -u)" = 0 ]; then
    fail "refusing to run as root: Homebrew must be installed and used as a regular user"
  fi
  if [ "$(uname -s)" != Darwin ]; then
    fail "homebrew/install.sh is macOS only; Ubuntu packages come from linux/install.sh"
  fi
  self="$(shell_quote "$DOTFILES_ROOT/homebrew/install.sh")"
  retry_apps="$self --apps"

  # Before any download: a refused license fails without fetching anything.
  check_xcode_license || abort

  BREW="$(find_brew || true)"
  if [ -z "$BREW" ]; then
    if [ "$mode" = apps ]; then
      fail "Homebrew is not installed; run the core pass first: $self"
    fi
    install_homebrew
    BREW="$(find_brew || true)"
    if [ -z "$BREW" ]; then
      fail "the Homebrew installer finished but brew was not found at /opt/homebrew or /usr/local"
    fi
  fi
  success "brew: $BREW"

  if [ "$mode" = core ]; then
    info "brew update"
    "$BREW" update || fail "brew update failed; see the output above and rerun $self"
    trust_brewfile_taps "$DOTFILES_ROOT/homebrew/Brewfile"
    info "brew bundle (core)"
    "$BREW" bundle --file "$DOTFILES_ROOT/homebrew/Brewfile" \
      || fail "brew bundle failed for homebrew/Brewfile; fix the error above and rerun $self"
    success "core packages installed"
  else
    if [ ! -f "$DOTFILES_ROOT/homebrew/Brewfile.apps" ]; then
      fail "$DOTFILES_ROOT/homebrew/Brewfile.apps is missing"
    fi
    # Unattended, SUDO_ASKPASS points at a program that always fails so an
    # expired ticket becomes a failure instead of a prompt.
    require_passwordless_sudo "install the applications (they may need root for /usr/local links)" "$retry_apps"
    trust_brewfile_taps "$DOTFILES_ROOT/homebrew/Brewfile.apps"
    info "brew bundle (apps, no upgrade)"
    if is_interactive; then
      HOMEBREW_NO_AUTO_UPDATE=1 "$BREW" bundle --no-upgrade --file "$DOTFILES_ROOT/homebrew/Brewfile.apps" \
        || fail "brew bundle failed for homebrew/Brewfile.apps; retry with: $retry_apps"
    else
      HOMEBREW_NO_AUTO_UPDATE=1 SUDO_ASKPASS=/usr/bin/false "$BREW" bundle --no-upgrade --file "$DOTFILES_ROOT/homebrew/Brewfile.apps" \
        || fail "brew bundle failed for homebrew/Brewfile.apps; retry with: $retry_apps"
    fi
    success "applications installed"
    if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ]; then
      arm64=1
    fi
    if rosetta_wanted "$DOTFILES_ROOT/homebrew/Brewfile.apps" "$arm64"; then
      install_rosetta || fail "Rosetta 2 is missing; see the warning above, then retry with: $retry_apps"
    fi
  fi
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  set -euo pipefail
  arm_exit_backstop
  main "$@"
fi
