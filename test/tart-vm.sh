#!/usr/bin/env bash
#
# test/tart-vm.sh -- run bootstrap inside a disposable macOS VM.
#
#   test/tart-vm.sh                   pristine mode: vanilla image, bootstrap
#                                     installs CLT and Homebrew itself
#   test/tart-vm.sh --from-base       clone the dotfiles-base VM instead
#   test/tart-vm.sh --interactive     pause for inspection before teardown
#   test/tart-vm.sh --gui             show the VM's display in a window
#   test/tart-vm.sh --apps            also run the apps pass unattended
#                                     (DOTFILES_INSTALL_APPS=1; long, large)
#
# Host prerequisites are checked up front: Darwin, Apple Silicon, macOS 13
# or later, tart. Access uses stock ssh only: a throwaway ed25519 key is
# installed through SSH_ASKPASS, the repo is streamed in as a tar into a
# directory containing a space, and every remote command quotes the path.
# A watchdog of VM_TIMEOUT seconds (default 5400, because the pristine run
# includes the CLT download) kills the ssh session and then this script,
# whose EXIT trap always runs: it kills the watchdog, and deletes the VM
# unless --interactive asked to keep it.

set -euo pipefail

DOTFILES_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && /bin/pwd -P)"; export DOTFILES_ROOT

# shellcheck source=script/log.sh
. "$DOTFILES_ROOT/script/log.sh"
# shellcheck source=script/lib.sh
. "$DOTFILES_ROOT/script/lib.sh"

# Internal constants, deliberately not knobs.
VM_IMAGE="ghcr.io/cirruslabs/macos-golden-gate-vanilla:latest"
VM_BASE="dotfiles-base"
VM_USER="admin"
VM_PASSWORD="admin"
VM_NAME="dotfiles-test-$$"
VM_TIMEOUT="${VM_TIMEOUT:-5400}"
SSH_READY_TIMEOUT=300
REMOTE_ROOT="Dotfiles Checkout/dotfiles"

# What the VM must not see: the same list the container build uses.
TAR_EXCLUDES=()
while IFS= read -r pattern; do
  case "$pattern" in ''|'#'*) continue ;; esac
  TAR_EXCLUDES+=("--exclude=$pattern")
done < "$DOTFILES_ROOT/.dockerignore"
unset pattern

FROM_BASE=0
INTERACTIVE=0
INSTALL_APPS=0
GUI=0

parse_args () {
  local arg
  for arg in "$@"; do
    case "$arg" in
      --from-base) FROM_BASE=1 ;;
      --interactive) INTERACTIVE=1 ;;
      --apps) INSTALL_APPS=1 ;;
      --gui) GUI=1 ;;
      *) fail "usage: test/tart-vm.sh [--from-base] [--interactive] [--gui] [--apps]" ;;
    esac
  done
}

check_host () {
  [ "$(uname -s)" = Darwin ] || fail "the VM suite runs on macOS only"
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ] || fail "the VM suite needs Apple Silicon"
  local major
  major="$(sw_vers -productVersion | cut -d. -f1)"
  [ "$major" -ge 13 ] || fail "the VM suite needs macOS 13 or later (this is $(sw_vers -productVersion))"
  command -v tart >/dev/null 2>&1 || fail "tart is not installed; it is in homebrew/Brewfile.apps: run $(shell_quote "$DOTFILES_ROOT/homebrew/install.sh") --apps (or brew install openai/tools/tart)"
  if [ "$FROM_BASE" = 1 ] && ! grep -q "$VM_BASE" < <(tart list 2>/dev/null); then
    fail "base VM $VM_BASE does not exist; create it with: script/test vm-base"
  fi
}

WORKDIR=""
VM_IP=""
VM_STARTED=0
DELETE_VM=1
WATCHDOG_PID=""

# teardown -> the EXIT trap, always armed. Kills the watchdog so it can
# never outlive this script and signal a reused PID; deletes the VM and the
# work directory when DELETE_VM is 1, and otherwise says how to reach and
# remove the VM that was kept.
teardown () {
  trap - EXIT
  if [ -n "$WATCHDOG_PID" ]; then
    kill "$WATCHDOG_PID" >/dev/null 2>&1 || true
    WATCHDOG_PID=""
  fi
  if [ "$VM_STARTED" = 1 ] && [ "$DELETE_VM" != 1 ]; then
    warn "VM $VM_NAME kept running at ${VM_IP:-?}. ssh: ssh -i $(shell_quote "$WORKDIR/id_ed25519") $VM_USER@${VM_IP:-?}  Window: tart stop $VM_NAME && tart run $VM_NAME (login $VM_USER / $VM_PASSWORD)  Delete: tart stop $VM_NAME; tart delete $VM_NAME"
    return 0
  fi
  if [ "$VM_STARTED" = 1 ]; then
    info "tearing down $VM_NAME"
    tart stop "$VM_NAME" >/dev/null 2>&1 || true
    tart delete "$VM_NAME" >/dev/null 2>&1 || true
  fi
  if [ -n "$WORKDIR" ]; then
    rm -rf "$WORKDIR"
  fi
}

# Shared ssh options. Server keepalives make a dead VM surface as an ssh
# failure within two minutes instead of a session that never returns.
SSH_OPTS=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
          -o LogLevel=ERROR -o ConnectTimeout=15
          -o ServerAliveInterval=30 -o ServerAliveCountMax=4)

# vm_ssh CMD... -> runs CMD on the VM with the throwaway key. Callers quote
# any path themselves, because the remote shell word-splits again.
vm_ssh () {
  ssh -i "$WORKDIR/id_ed25519" "${SSH_OPTS[@]}" "$VM_USER@$VM_IP" "$@"
}

# write_askpass -> the SSH_ASKPASS program vm_ssh_password uses, under WORKDIR.
write_askpass () {
  printf '#!/bin/sh\nprintf %%s "%s"\n' "$VM_PASSWORD" > "$WORKDIR/askpass.sh"
  chmod 0700 "$WORKDIR/askpass.sh"
}

# vm_ssh_password CMD... -> like vm_ssh, authenticating with the image's
# password through write_askpass's program; stdin still reaches CMD.
vm_ssh_password () {
  SSH_ASKPASS="$WORKDIR/askpass.sh" SSH_ASKPASS_REQUIRE=force DISPLAY=none \
    ssh "${SSH_OPTS[@]}" -o PreferredAuthentications=password "$VM_USER@$VM_IP" "$@"
}

# wait_for_ip NAME -> sets VM_IP once tart reports one, or fails after 300s.
wait_for_ip () {
  local waited=0
  until VM_IP="$(tart ip "$1" 2>/dev/null)" && [ -n "$VM_IP" ]; do
    sleep 5
    waited=$((waited + 5))
    [ "$waited" -lt 300 ] || fail "the VM did not get an IP within 300s"
  done
}

start_vm () {
  if [ "$FROM_BASE" = 1 ]; then
    info "cloning $VM_BASE to $VM_NAME"
    tart clone "$VM_BASE" "$VM_NAME"
  else
    info "cloning $VM_IMAGE to $VM_NAME (about 25 GB on first use)"
    tart clone "$VM_IMAGE" "$VM_NAME"
  fi
  VM_STARTED=1
  # With --gui tart opens a window showing the VM's display; closing that
  # window stops the VM.
  if [ "$GUI" = 1 ]; then
    tart run "$VM_NAME" >/dev/null 2>&1 &
  else
    tart run --no-graphics "$VM_NAME" >/dev/null 2>&1 &
  fi
  info "waiting for the VM's IP"
  wait_for_ip "$VM_NAME"
  success "VM at $VM_IP"
}

# ssh_retry_pause DEADLINE -> sleeps for at most five seconds without going
# past DEADLINE. SECONDS is available in macOS's Bash 3.2 and, unlike a retry
# counter, includes time spent inside ssh's ConnectTimeout.
ssh_retry_pause () {
  local deadline="$1" remaining
  remaining=$((deadline - SECONDS))
  [ "$remaining" -gt 0 ] || return 1
  if [ "$remaining" -lt 5 ]; then
    sleep "$remaining"
  else
    sleep 5
  fi
}

# ssh_readiness_failed PHASE ERROR_FILE -> reports the final ssh stderr before
# exiting. Earlier transient errors are deliberately replaced on each attempt.
ssh_readiness_failed () {
  local phase="$1" error_file="$2"
  if [ -s "$error_file" ]; then
    printf '  last ssh error:\n' >&2
    sed 's/^/    /' "$error_file" >&2
  fi
  fail "$phase within ${SSH_READY_TIMEOUT}s"
}

# wait_for_key_ssh DEADLINE ERROR_FILE -> retries the key-authenticated probe
# until it succeeds or the same deadline used for key installation expires.
wait_for_key_ssh () {
  local deadline="$1" error_file="$2"
  until vm_ssh true 2> "$error_file"; do
    ssh_retry_pause "$deadline" \
      || ssh_readiness_failed "key-based ssh to the VM did not become ready" "$error_file"
  done
}

install_ssh_key () {
  local error_file="$WORKDIR/last-ssh-error"
  local deadline=$((SECONDS + SSH_READY_TIMEOUT))
  ssh-keygen -q -t ed25519 -N '' -f "$WORKDIR/id_ed25519"
  write_askpass
  info "installing the throwaway ssh key"
  until vm_ssh_password 'mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys' \
          < "$WORKDIR/id_ed25519.pub" 2> "$error_file"; do
    ssh_retry_pause "$deadline" \
      || ssh_readiness_failed "could not install the ssh key" "$error_file"
  done
  wait_for_key_ssh "$deadline" "$error_file"
  rm -f "$error_file"
  success "ssh ready"
}

transfer_repo () {
  info "transferring the checkout to '$REMOTE_ROOT'"
  vm_ssh "mkdir -p \"\$HOME/$REMOTE_ROOT\""
  tar -C "$DOTFILES_ROOT" "${TAR_EXCLUDES[@]}" -cf - . \
    | vm_ssh "tar -C \"\$HOME/$REMOTE_ROOT\" -xf -"
  success "checkout transferred"
}

run_bootstrap () {
  info "running bootstrap in the VM (this can take a long time)"
  vm_ssh "cd \"\$HOME/$REMOTE_ROOT\" && NONINTERACTIVE=1 DOTFILES_INSTALL_APPS=$INSTALL_APPS GIT_AUTHORNAME='VM Tester' GIT_AUTHOREMAIL='vm@dotfiles.invalid' /bin/bash script/bootstrap </dev/null" \
    || fail "bootstrap failed in the VM"
  success "bootstrap finished"
}

run_assertions () {
  info "running test/tart-assert.sh in the VM"
  vm_ssh "cd \"\$HOME/$REMOTE_ROOT\" && DOTFILES_INSTALL_APPS=$INSTALL_APPS GIT_AUTHORNAME='VM Tester' GIT_AUTHOREMAIL='vm@dotfiles.invalid' /bin/bash test/tart-assert.sh" \
    || fail "assertions failed in the VM"
  success "assertions passed"
}

main () {
  parse_args "$@"
  # Signals end the script through the EXIT trap so teardown always runs.
  #
  # The INT trap only fires for a run started from a terminal. A command a
  # non-interactive shell starts in the background inherits SIGINT as
  # ignored, and bash will not install a trap over an inherited SIG_IGN, so
  # the trap is silently a no-op there and the interactive pause below stays
  # blocked. TERM is not treated that way: to end a scripted run and keep
  # the VM, send this process TERM, which takes the same path as Ctrl-C.
  trap teardown EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  check_host
  WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles-vm.XXXXXX")"
  if [ "$INTERACTIVE" = 1 ]; then
    DELETE_VM=0
  fi
  # The watchdog first kills every ssh session using this run's key (their
  # command lines carry the key path), so the foreground command returns
  # and the TERM to this script is acted on, then signals the script; the
  # EXIT trap does the rest. teardown kills the watchdog on every exit.
  ( sleep "$VM_TIMEOUT"
    echo "watchdog: VM_TIMEOUT=${VM_TIMEOUT}s elapsed; stopping the run" >&2
    pkill -f -- "$WORKDIR/id_ed25519" >/dev/null 2>&1 || true
    kill -TERM $$ >/dev/null 2>&1 || true ) &
  WATCHDOG_PID=$!
  start_vm
  install_ssh_key
  transfer_repo
  run_bootstrap
  run_assertions
  if [ "$INTERACTIVE" = 1 ]; then
    # Driving this from a script: hold stdin open, because EOF here reads as
    # "tear it down", and send TERM rather than INT to keep the VM (see the
    # traps in this function).
    user "VM $VM_NAME is at $VM_IP (ssh -i $(shell_quote "$WORKDIR/id_ed25519") $VM_USER@$VM_IP; login $VM_USER / $VM_PASSWORD in the window). Press Enter to tear it down, Ctrl-C to keep it."
    IFS= read -r _ || true
    DELETE_VM=1
  fi
  success "VM suite passed"
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
