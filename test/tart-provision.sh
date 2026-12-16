#!/usr/bin/env bash
#
# test/tart-provision.sh -- create the reusable dotfiles-base VM for
# `script/test vm --from-base`: the vanilla image plus Command Line Tools
# and Homebrew, so iterating on bootstrap skips those two long installs.

set -euo pipefail

DOTFILES_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)"; export DOTFILES_ROOT

# The VM constants and ssh helpers; the Command Line Tools label lookup and
# the Homebrew installer URL. Each file runs nothing when sourced.
# shellcheck source=test/tart-vm.sh
. "$DOTFILES_ROOT/test/tart-vm.sh"
# shellcheck source=script/bootstrap
. "$DOTFILES_ROOT/script/bootstrap"
# shellcheck source=homebrew/install.sh
. "$DOTFILES_ROOT/homebrew/install.sh"

command -v tart >/dev/null 2>&1 || fail "tart is not installed; it is in homebrew/Brewfile.apps: run homebrew/install.sh --apps (or brew install openai/tools/tart)"
if grep -q "$VM_BASE" < <(tart list 2>/dev/null); then
  fail "$VM_BASE already exists; delete it first with: tart delete $VM_BASE"
fi

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-vm-base.XXXXXX")"
cleanup () {
  tart stop "$VM_BASE" >/dev/null 2>&1 || true
  rm -rf "$WORKDIR"
}
trap cleanup EXIT

info "cloning $VM_IMAGE to $VM_BASE"
tart clone "$VM_IMAGE" "$VM_BASE"
tart run --no-graphics "$VM_BASE" >/dev/null 2>&1 &
wait_for_ip "$VM_BASE"
write_askpass
deadline=$((SECONDS + SSH_READY_TIMEOUT))
until vm_ssh_password true 2>/dev/null; do
  ssh_retry_pause "$deadline" || fail "ssh to the VM did not come up within ${SSH_READY_TIMEOUT}s"
done

info "installing Command Line Tools and Homebrew in $VM_BASE"
{
  printf 'CLT_SENTINEL=%q\nHOMEBREW_INSTALLER_URL=%q\n' "$CLT_SENTINEL" "$HOMEBREW_INSTALLER_URL"
  declare -f clt_label
  cat <<'REMOTE'
set -e
touch "$CLT_SENTINEL"
label="$(clt_label)"
[ -n "$label" ] || { echo "no Command Line Tools package listed" >&2; exit 1; }
sudo -n softwareupdate -i "$label" --verbose
rm -f "$CLT_SENTINEL"
xcode-select -p
installer="$(mktemp /tmp/homebrew-install.XXXXXX)"
curl -fsSL "$HOMEBREW_INSTALLER_URL" -o "$installer"
NONINTERACTIVE=1 /bin/bash "$installer"
rm -f "$installer"
/opt/homebrew/bin/brew --version
REMOTE
} | vm_ssh_password /bin/bash -s
success "$VM_BASE provisioned; stopping it"
