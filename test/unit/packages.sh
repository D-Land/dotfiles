# shellcheck shell=bash
#
# test/unit/packages.sh -- homebrew/install.sh and linux/install.sh: license
# gate, taps, sudo preflight, Neovim install, ~/.local links.
# shellcheck disable=SC2030,SC2031  # subshells reassign DOTFILES_ROOT to the same value

unit_xcode_license_decision () {
  local out rc
  local clt_msg="xcode-select: error: tool 'xcodebuild' requires Xcode, but active developer directory '/Library/Developer/CommandLineTools' is a command line tools instance"
  local refusal="You have not agreed to the Xcode license agreements. Please run 'sudo xcodebuild -license' from within a Terminal window to review and agree to the Xcode and Apple SDKs license."
  local xcode=/Applications/Xcode.app/Contents/Developer
  rc=0; out="$(in_script homebrew/install.sh xcode_license_decision "" 1 69 "$refusal")" || rc=$?
  assert_eq "empty developer dir: skip" "skip" "$out"
  rc=0; out="$(in_script homebrew/install.sh xcode_license_decision /Library/Developer/CommandLineTools 1 1 "$clt_msg")" || rc=$?
  assert_eq "CommandLineTools dir: skip" "skip" "$out"
  rc=0; out="$(in_script homebrew/install.sh xcode_license_decision "$xcode" 0 0 "")" || rc=$?
  assert_eq "xcodebuild absent: skip" "skip" "$out"
  rc=0; out="$(in_script homebrew/install.sh xcode_license_decision "$xcode" 1 1 "$clt_msg")" || rc=$?
  assert_eq "xcodebuild says it requires Xcode: skip" "skip" "$out"
  rc=0; out="$(in_script homebrew/install.sh xcode_license_decision "$xcode" 1 0 "")" || rc=$?
  assert_exit "license accepted: exit 0" 0 "$rc"; assert_eq "license accepted: ok" "ok" "$out"
  rc=0; out="$(in_script homebrew/install.sh xcode_license_decision "$xcode" 1 69 "$refusal")" || rc=$?
  assert_exit "license refusal: fails" 1 "$rc"
  assert_contains "license refusal names the fix" "sudo xcodebuild -license accept" "$out"
  # Any other failure is not an accepted license: fail closed with the output.
  rc=0; out="$(in_script homebrew/install.sh xcode_license_decision "$xcode" 1 70 "xcodebuild: error: SDK cannot be located")" || rc=$?
  assert_exit "unknown xcodebuild failure: fails" 1 "$rc"
  assert_contains "unknown failure shows the output" "SDK cannot be located" "$out"
}

unit_brewfile_taps () {
  local home out
  home="$(mk_tmphome)"
  printf '# tap "commented/out"\ntap "one/tap"\n  tap "two/tap" # trailing\nbrew "ack"\ntap "one/tap"\n' > "$home/Brewfile"
  out="$(in_script homebrew/install.sh brewfile_taps "$home/Brewfile")"
  assert_eq "taps read from tap lines only, in order, comments ignored" $'one/tap\ntwo/tap\none/tap' "$out"
  rm -rf "$home"
}

# unit_apps_pass_sudo_preflight: unattended, the apps pass checks for
# passwordless sudo before anything is downloaded, telling "no sudo" from
# "sudo needs a password".
unit_apps_pass_sudo_preflight () {
  local out rc
  rc=0; out="$(NONINTERACTIVE=0 in_script homebrew/install.sh require_passwordless_sudo "install the applications" "'/x y/install.sh' --apps")" || rc=$?
  assert_exit "interactive: no preflight" 0 "$rc"
  # PATH is emptied for the call only, so the script can still source its helpers.
  rc=0; out="$(
    NONINTERACTIVE=1
    set -euo pipefail
    # shellcheck source=homebrew/install.sh
    . "$DOTFILES_ROOT/homebrew/install.sh"
    PATH=/nonexistent require_passwordless_sudo "install the applications" "'/x y/install.sh' --apps" 2>&1
  )" || rc=$?
  assert_exit "unattended without sudo: fails" 1 "$rc"
  assert_contains "names the missing sudo" "sudo is not available" "$out"
  rc=0; out="$(
    NONINTERACTIVE=1
    set -euo pipefail
    # shellcheck source=homebrew/install.sh
    . "$DOTFILES_ROOT/homebrew/install.sh"
    # shellcheck disable=SC2317,SC2329  # invoked by require_passwordless_sudo
    sudo () { return 1; }
    require_passwordless_sudo "install the applications" "'/x y/install.sh' --apps" 2>&1
  )" || rc=$?
  assert_exit "unattended, sudo needs a password: fails" 1 "$rc"
  assert_contains "names the password requirement" "sudo needs a password" "$out"
}

unit_rosetta_wanted () {
  local home rc
  home="$(mk_tmphome)"
  printf 'if OS.mac?\n  cask "docker-desktop"\nend\n' > "$home/with"
  printf 'cask "ghostty"\n' > "$home/without"
  rc=0; in_script homebrew/install.sh rosetta_wanted "$home/with" 1 >/dev/null || rc=$?
  assert_exit "docker-desktop on Apple Silicon wants Rosetta" 0 "$rc"
  rc=0; in_script homebrew/install.sh rosetta_wanted "$home/with" 0 >/dev/null || rc=$?
  assert_exit "docker-desktop on Intel does not" 1 "$rc"
  rc=0; in_script homebrew/install.sh rosetta_wanted "$home/without" 1 >/dev/null || rc=$?
  assert_exit "no docker-desktop, no Rosetta" 1 "$rc"
  rm -rf "$home"
}

# run_install_packages HOME DISTRO NONINTERACTIVE PASSWORDLESS -> runs
# install_packages with apt-get stubbed to log into HOME/log, distro_id
# stubbed to DISTRO and sudo a logging function that grants -n only when
# PASSWORDLESS is 1. Prints combined output; returns the exit status.
run_install_packages () {
  local home="$1" stub_distro="$2" unattended="$3" passwordless="$4"
  (
    set -euo pipefail
    HOME="$home"; export HOME
    PATH="$home/stubbin:$PATH"; export PATH
    NONINTERACTIVE="$unattended"
    # shellcheck source=linux/install.sh
    . "$DOTFILES_ROOT/linux/install.sh"
    # shellcheck disable=SC2317,SC2329  # invoked by install_packages
    distro_id () { echo "$stub_distro"; }
    # shellcheck disable=SC2317,SC2329  # invoked by install_packages
    sudo () {
      echo "sudo $*" >> "$home/log"
      if [ "$1" = -n ] && [ "$2" = true ]; then [ "$passwordless" = 1 ]; return; fi
      if [ "$1" = -v ] || [ "$1" = -k ]; then return 0; fi
      if [ "$1" = -n ]; then shift; fi
      "$@"
    }
    install_packages 2>&1
  )
}

make_apt_stub () {
  mkdir -p "$1/stubbin"
  printf '#!/bin/sh\necho "apt-get $*" >> "%s/log"\n' "$1" > "$1/stubbin/apt-get"
  chmod 0755 "$1/stubbin/apt-get"
}

unit_linux_package_preconditions () {
  local home out rc
  home="$(mk_tmphome)"
  make_apt_stub "$home"
  rc=0; out="$(run_install_packages "$home" arch 0 1)" || rc=$?
  assert_exit "other distro: fails" 1 "$rc"
  assert_contains "other distro is named" "unsupported Linux distribution" "$out"
  assert_no_file "$home/log"
  rc=0; out="$(run_install_packages "$home" ubuntu 1 0)" || rc=$?
  assert_exit "ubuntu NONINTERACTIVE without passwordless sudo: fails" 1 "$rc"
  assert_contains "failure names the exact apt command" "sudo apt-get install -y zsh git curl build-essential" "$out"
  assert_not_contains "nothing was installed" "apt-get install" "$(cat "$home/log" 2>/dev/null || true)"
  rm -rf "$home"
}

# unit_linux_packages_drop_the_sudo_ticket: install_packages ends by
# dropping the sudo ticket, in both the interactive and the passwordless
# branch, so the Neovim binary downloaded afterwards never runs with a
# cached credential.
unit_linux_packages_drop_the_sudo_ticket () {
  local home out rc passwordless last install_line drop_line
  home="$(mk_tmphome)"
  make_apt_stub "$home"
  for passwordless in 0 1; do
    : > "$home/log"
    rc=0; out="$(run_install_packages "$home" ubuntu 0 "$passwordless")" || rc=$?
    assert_exit "passwordless=$passwordless: install_packages exits 0" 0 "$rc"
    assert_contains "passwordless=$passwordless: packages were installed" "apt-get install" "$(cat "$home/log")"
    last="$(grep '^sudo ' "$home/log" | tail -n 1 || true)"
    assert_eq "passwordless=$passwordless: the last sudo call drops the ticket" "sudo -k" "$last"
    install_line="$(grep -n 'apt-get install' "$home/log" | head -n 1 | cut -d: -f1)"
    drop_line="$(grep -n '^sudo -k$' "$home/log" | head -n 1 | cut -d: -f1)"
    assert_runs "passwordless=$passwordless: the ticket drop (line ${drop_line:-none}) follows the install (line ${install_line:-none})" \
      test "${drop_line:-0}" -gt "${install_line:-0}"
  done
  rm -rf "$home"
}

unit_version_ge () {
  local rc
  rc=0; in_script linux/install.sh version_ge 0.11.2 0.11.2 >/dev/null || rc=$?
  assert_exit "0.11.2 >= 0.11.2" 0 "$rc"
  rc=0; in_script linux/install.sh version_ge 0.12.0 0.11.2 >/dev/null || rc=$?
  assert_exit "0.12.0 >= 0.11.2" 0 "$rc"
  rc=0; in_script linux/install.sh version_ge 0.9.5 0.11.2 >/dev/null || rc=$?
  assert_exit "0.9.5 < 0.11.2" 1 "$rc"
}

# make_nvim_stub DIR VERSION -> DIR/bin/nvim that reports VERSION.
make_nvim_stub () {
  mkdir -p "$1/bin"
  printf '#!/bin/sh\necho "NVIM v%s"\n' "$2" > "$1/bin/nvim"
  chmod 0755 "$1/bin/nvim"
}

# run_install_neovim HOME ARCHIVE -> runs install_neovim with curl stubbed
# to copy ARCHIVE into place and PATH holding no real nvim.
run_install_neovim () {
  local home="$1" archive="$2"
  (
    set -euo pipefail
    HOME="$home"; export HOME
    PATH="/usr/bin:/bin"; export PATH
    # shellcheck source=linux/install.sh
    . "$DOTFILES_ROOT/linux/install.sh"
    # shellcheck disable=SC2317  # invoked by install_neovim
    curl () { local last; for last in "$@"; do :; done; cp "$archive" "$last"; }
    install_neovim 2>&1
  )
}

unit_neovim_corrupt_archive_keeps_old () {
  local home rc=0
  home="$(mk_tmphome)"
  make_nvim_stub "$home/.local/nvim" 0.9.5
  mkdir -p "$home/.local/bin"; ln -s "$home/.local/nvim/bin/nvim" "$home/.local/bin/nvim"
  printf 'not a tarball\n' > "$home/bad.tgz"
  run_install_neovim "$home" "$home/bad.tgz" >/dev/null || rc=$?
  assert_exit "corrupt archive fails" 1 "$rc"
  assert_eq "old nvim still in place" "NVIM v0.9.5" "$("$home/.local/nvim/bin/nvim")"
  assert_eq "no staging leftovers" "" "$(find "$home/.local" -maxdepth 1 -name 'nvim.*')"
  rm -rf "$home"
}

unit_neovim_version_parse_fails_closed () {
  local home rc=0
  home="$(mk_tmphome)"
  mkdir -p "$home/bin"
  printf '#!/bin/sh\necho "garbage output"\n' > "$home/bin/garbage"; chmod 0755 "$home/bin/garbage"
  printf '#!/bin/sh\necho "NVIM v0.11.2-dev-123+gabc"\n' > "$home/bin/dev"; chmod 0755 "$home/bin/dev"
  printf '#!/bin/sh\necho "nvim 0.12.0"\n' > "$home/bin/other"; chmod 0755 "$home/bin/other"
  assert_eq "garbage output yields no version" "" "$(in_script linux/install.sh nvim_version "$home/bin/garbage")"
  assert_eq "a dev build parses its dotted version" "0.11.2" "$(in_script linux/install.sh nvim_version "$home/bin/dev")"
  assert_eq "a non-NVIM banner yields no version" "" "$(in_script linux/install.sh nvim_version "$home/bin/other")"
  # An existing binary that prints garbage is not adequate: the download runs.
  make_nvim_stub "$home/.local/nvim" 0.9.5
  printf '#!/bin/sh\necho "garbage output"\n' > "$home/.local/nvim/bin/nvim"
  make_nvim_stub "$home/build/nvim-linux-x" 0.12.0
  tar -czf "$home/good.tgz" -C "$home/build" nvim-linux-x
  run_install_neovim "$home" "$home/good.tgz" >/dev/null || rc=$?
  assert_exit "garbage existing nvim is replaced" 0 "$rc"
  assert_eq "new nvim in place after garbage" "NVIM v0.12.0" "$("$home/.local/nvim/bin/nvim")"
  # A downloaded binary that prints garbage fails verification.
  mkdir -p "$home/build2/nvim-linux-x/bin"
  printf '#!/bin/sh\necho "garbage output"\n' > "$home/build2/nvim-linux-x/bin/nvim"; chmod 0755 "$home/build2/nvim-linux-x/bin/nvim"
  tar -czf "$home/bad.tgz" -C "$home/build2" nvim-linux-x
  rm -rf "$home/.local/nvim"; make_nvim_stub "$home/.local/nvim" 0.9.5
  rc=0; run_install_neovim "$home" "$home/bad.tgz" >/dev/null || rc=$?
  assert_exit "garbage download fails" 1 "$rc"
  assert_eq "old nvim kept after garbage download" "NVIM v0.9.5" "$("$home/.local/nvim/bin/nvim")"
  rm -rf "$home"
}

# unit_neovim_failed_swap_restores_old: when the verified staging copy
# cannot be moved into place, the install that was moved aside comes back.
unit_neovim_failed_swap_restores_old () {
  local home rc=0
  home="$(mk_tmphome)"
  make_nvim_stub "$home/.local/nvim" 0.9.5
  make_nvim_stub "$home/build/nvim-linux-x" 0.12.0
  tar -czf "$home/good.tgz" -C "$home/build" nvim-linux-x
  (
    set -euo pipefail
    HOME="$home"; export HOME
    PATH="/usr/bin:/bin"; export PATH
    # shellcheck source=linux/install.sh
    . "$DOTFILES_ROOT/linux/install.sh"
    # shellcheck disable=SC2317  # invoked by install_neovim
    curl () { local last; for last in "$@"; do :; done; cp "$home/good.tgz" "$last"; }
    # Refuse only the rename of the staging directory into place. [[ ]] for
    # the glob match; a case statement is misparsed inside $(...) by bash 3.2.
    # shellcheck disable=SC2317  # invoked by install_neovim
    mv () {
      if [[ "${2:-}" == *nvim.staging.* && "${3:-}" == "$home/.local/nvim" ]]; then return 1; fi
      command mv "$@"
    }
    install_neovim
  ) >/dev/null 2>&1 || rc=$?
  assert_exit "failed swap fails" 1 "$rc"
  assert_eq "previous nvim back in place" "NVIM v0.9.5" "$("$home/.local/nvim/bin/nvim")"
  assert_eq "no old or staging leftovers after a failed swap" "" "$(find "$home/.local" -maxdepth 1 -name 'nvim.*')"
  rm -rf "$home"
}

# unit_neovim_cleanup_restores_after_interrupt: the exit trap's cleanup
# puts the previous install back when the swap was cut off between the two
# renames. A retry must preserve backups left by a run whose trap never ran.
unit_neovim_cleanup_restores_after_interrupt () {
  local home out rc=0
  home="$(mk_tmphome)"
  make_nvim_stub "$home/.local/nvim.old.4242" 0.9.5
  rc=0; out="$(
    set -euo pipefail
    HOME="$home"; export HOME
    # shellcheck source=linux/install.sh
    . "$DOTFILES_ROOT/linux/install.sh"
    NVIM_OLD="$home/.local/nvim.old.4242"
    NVIM_DEST="$home/.local/nvim"
    nvim_cleanup 2>&1
  )" || rc=$?
  assert_exit "cleanup with the previous install moved aside exits 0" 0 "$rc"
  assert_eq "cleanup restored the previous install" "NVIM v0.9.5" "$("$home/.local/nvim/bin/nvim")"
  assert_no_file "$home/.local/nvim.old.4242"
  # Simulate a hard kill between renames, then a failed download on retry.
  mv "$home/.local/nvim" "$home/.local/nvim.old.99"
  printf 'not a tarball\n' > "$home/bad.tgz"
  rc=0; out="$(run_install_neovim "$home" "$home/bad.tgz")" || rc=$?
  assert_exit "retry with a corrupt archive fails" 1 "$rc"
  assert_eq "retry preserves the only surviving editor" "NVIM v0.9.5" "$("$home/.local/nvim.old.99/bin/nvim")"
  assert_no_file "$home/.local/nvim"
  rm -rf "$home"
}

unit_neovim_good_archive_swaps () {
  local home out rc=0
  home="$(mk_tmphome)"
  make_nvim_stub "$home/.local/nvim" 0.9.5
  make_nvim_stub "$home/build/nvim-linux-x" 0.12.0
  tar -czf "$home/good.tgz" -C "$home/build" nvim-linux-x
  run_install_neovim "$home" "$home/good.tgz" >/dev/null || rc=$?
  assert_exit "good archive installs" 0 "$rc"
  assert_eq "new nvim in place" "NVIM v0.12.0" "$("$home/.local/nvim/bin/nvim")"
  assert_symlink "$home/.local/bin/nvim" "$home/.local/nvim/bin/nvim"
  assert_eq "no old or staging leftovers" "" "$(find "$home/.local" -maxdepth 1 -name 'nvim.*')"
  rc=0; out="$(run_install_neovim "$home" "$home/good.tgz")" || rc=$?
  assert_exit "second run exits 0" 0 "$rc"
  assert_contains "second run is inert" "neovim present" "$out"
  rm -rf "$home"
}

# unit_local_bin_links_back_up_obstacles: the fd and nvim links under
# ~/.local/bin go through link_config, so a directory or file already there
# is moved to a backup instead of being linked into or replaced.
unit_local_bin_links_back_up_obstacles () {
  local home out rc
  home="$(mk_tmphome)"
  mkdir -p "$home/stubbin" "$home/.local/bin/fd"
  printf '#!/bin/sh\necho fdfind\n' > "$home/stubbin/fdfind"; chmod 0755 "$home/stubbin/fdfind"
  rc=0; out="$(
    set -euo pipefail
    HOME="$home"; export HOME
    PATH="$home/stubbin:/usr/bin:/bin"; export PATH
    # shellcheck source=linux/install.sh
    . "$DOTFILES_ROOT/linux/install.sh"
    link_fd 2>&1
  )" || rc=$?
  assert_exit "link_fd with a directory in the way exits 0" 0 "$rc"
  assert_symlink "$home/.local/bin/fd" "$home/stubbin/fdfind"
  assert_eq "the directory was backed up, not linked into" "1" "$(find "$home/.local/bin" -maxdepth 1 -name 'fd.backup.*' -type d | wc -l | tr -d ' ')"
  rc=0; out="$(
    set -euo pipefail
    HOME="$home"; export HOME
    PATH="$home/stubbin:/usr/bin:/bin"; export PATH
    # shellcheck source=linux/install.sh
    . "$DOTFILES_ROOT/linux/install.sh"
    link_fd 2>&1
  )" || rc=$?
  assert_contains "second link_fd is inert" "already linked" "$out"
  rm -rf "$home"
  home="$(mk_tmphome)"
  mkdir -p "$home/.local/bin"; printf 'a script\n' > "$home/.local/bin/nvim"
  make_nvim_stub "$home/build/nvim-linux-x" 0.12.0
  tar -czf "$home/good.tgz" -C "$home/build" nvim-linux-x
  rc=0; run_install_neovim "$home" "$home/good.tgz" >/dev/null || rc=$?
  assert_exit "neovim install with a file at ~/.local/bin/nvim exits 0" 0 "$rc"
  assert_symlink "$home/.local/bin/nvim" "$home/.local/nvim/bin/nvim"
  assert_eq "the file was backed up" "a script" "$(cat "$home"/.local/bin/nvim.backup.*)"
  rm -rf "$home"
}

# unit_homebrew_license_gate_before_download: a refused license stops the
# run before the installer is fetched. Host facts are stubbed as functions.
unit_homebrew_license_gate_before_download () {
  local home rc=0
  home="$(mk_tmphome)"
  (
    set -euo pipefail
    NONINTERACTIVE=1
    # shellcheck source=homebrew/install.sh
    . "$DOTFILES_ROOT/homebrew/install.sh"
    # shellcheck disable=SC2317,SC2329  # invoked by main
    uname () { echo Darwin; }
    # shellcheck disable=SC2317,SC2329  # invoked by main
    xcode-select () { echo /Applications/Xcode.app/Contents/Developer; }
    # shellcheck disable=SC2317,SC2329  # invoked by main
    xcodebuild () { echo "You have not agreed to the Xcode license agreements."; return 69; }
    # shellcheck disable=SC2317,SC2329  # invoked by main
    find_brew () { return 1; }
    # shellcheck disable=SC2317,SC2329  # invoked by main
    install_homebrew () { echo downloaded >> "$home/log"; }
    main
  ) >/dev/null 2>&1 || rc=$?
  assert_exit "refused license fails the core pass" 1 "$rc"
  assert_no_file "$home/log"
  rm -rf "$home"
}

unit_brew_login_path () {
  local home prefix out
  if ! command -v zsh >/dev/null 2>&1; then
    t_skip "zsh not installed; skipping Homebrew login PATH check"
    return
  fi
  home="$(mk_tmphome)"
  prefix="$home/brew"
  mkdir -p "$prefix/bin" "$prefix/share/zsh/site-functions" "$home/system"
  touch "$prefix/bin/git" "$home/system/git"
  cat > "$prefix/bin/brew" <<'STUB'
#!/bin/sh
[ "$*" = "shellenv zsh" ] || exit 1
echo called >> "$HOME/calls"
echo 'export HOMEBREW_PREFIX="$HOME/brew"'
STUB
  chmod 0755 "$prefix/bin/"* "$home/system/git"
  # shellcheck disable=SC2016  # expanded by the zsh process
  out="$(env -i HOME="$home" PATH="$home/system:/usr/bin:/bin:$prefix/bin" \
    "$(command -v zsh)" -f -c '
      source "$1"
      print -r -- "$HOMEBREW_PREFIX $commands[git] $fpath[1]"
      path=("$HOME/system" $path)
      source "$1"
      print -r -- "$commands[git]"
    ' zsh "$DOTFILES_ROOT/homebrew/path.zsh")"
  assert_eq "login and inherited shells prefer Homebrew Git" \
    "$prefix $prefix/bin/git $prefix/share/zsh/site-functions"$'\n'"$prefix/bin/git" "$out"
  assert_eq "an initialized shell skips shellenv" called "$(cat "$home/calls")"
  rm -rf "$home"
}
