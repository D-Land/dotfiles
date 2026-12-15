# shellcheck shell=bash
#
# test/unit/orchestration.sh -- script/install and bin/dot: discovery
# boundary, order, exit statuses.
# shellcheck disable=SC2030,SC2031  # subshells reassign DOTFILES_ROOT to the same value

# make_orchestration_fixture HOME -> a fake checkout at a spaced path with the
# real script/install, bin/dot and helpers plus stub installers that append
# their name and arguments to HOME/log and exit with the status in
# HOME/rc.<name><args> (default 0), so rc.homebrew--apps fails only the apps
# pass. Each stub drains stdin first, as the Homebrew installer does, so a
# runner that feeds installers from its own listing loses the rest of the
# list. Prints the fake root.
make_orchestration_fixture () {
  local home="$1" root="$1/dot files" d
  mkdir -p "$root/script" "$root/bin" "$root/homebrew" "$root/osx" "$root/tmp/nested"
  cp "$DOTFILES_ROOT/script/install" "$DOTFILES_ROOT/script/log.sh" "$DOTFILES_ROOT/script/lib.sh" "$root/script/"
  cp "$DOTFILES_ROOT/bin/dot" "$root/bin/"
  # A uname stub so bin/dot takes the macOS branches on any platform.
  mkdir -p "$home/stubbin"
  # shellcheck disable=SC2016  # the stub's own $1 and $@
  printf '#!/bin/sh\n[ "$1" = -s ] && { echo Darwin; exit 0; }\nexec /usr/bin/uname "$@"\n' > "$home/stubbin/uname"
  chmod 0755 "$home/stubbin/uname"
  for d in "b topic" alpha linux homebrew "tmp/nested" "alpha/vendor" ".hidden"; do
    mkdir -p "$root/$d"
    cat > "$root/$d/install.sh" <<STUB
#!/usr/bin/env bash
cat >/dev/null
echo "$d\$*" >> "$home/log"
rc=0; [ -f "$home/rc.$d\$*" ] && rc=\$(cat "$home/rc.$d\$*")
exit "\$rc"
STUB
    chmod 0755 "$root/$d/install.sh"
  done
  cat > "$root/osx/set-defaults.sh" <<STUB
#!/usr/bin/env bash
echo "set-defaults" >> "$home/log"
rc=0; [ -f "$home/rc.defaults" ] && rc=\$(cat "$home/rc.defaults")
exit "\$rc"
STUB
  chmod 0755 "$root/osx/set-defaults.sh"
  printf '%s\n' "$root"
}

unit_install_order_and_skips () {
  local home root out rc=0 expected
  home="$(mk_tmphome)"
  root="$(make_orchestration_fixture "$home")"
  out="$("$root/script/install" </dev/null 2>&1)" || rc=$?
  assert_exit "script/install exits 0" 0 "$rc"
  if [ "$(uname -s)" = Darwin ]; then
    expected=$'alpha\nb topic\nhomebrew'
  else
    expected=$'alpha\nb topic'
    assert_contains "homebrew skipped on non-macOS" "skipped homebrew/install.sh" "$out"
  fi
  assert_eq "installers run in C-sorted order; linux, tmp, nested and hidden never" "$expected" "$(cat "$home/log")"
  rm -rf "$home"
}

unit_install_failure_stops () {
  local home root out rc=0
  home="$(mk_tmphome)"
  root="$(make_orchestration_fixture "$home")"
  echo 3 > "$home/rc.alpha"
  out="$("$root/script/install" </dev/null 2>&1)" || rc=$?
  assert_exit "failing installer makes script/install exit 1" 1 "$rc"
  assert_contains "failure names the installer" "alpha/install.sh failed with status 3" "$out"
  assert_eq "later installers did not run" "alpha" "$(cat "$home/log")"
  rm -rf "$home"
}

unit_install_requires_executable () {
  local home root rc=0
  home="$(mk_tmphome)"
  root="$(make_orchestration_fixture "$home")"
  chmod 0644 "$root/alpha/install.sh"
  "$root/script/install" </dev/null >/dev/null 2>&1 || rc=$?
  assert_exit "non-executable installer fails" 1 "$rc"
  rm -rf "$home"
}

# run_dot HOME ROOT ENV... -> runs the fixture's bin/dot as if on macOS,
# via the fixture's uname stub on PATH.
run_dot () {
  local home="$1" root="$2"
  shift 2
  env "$@" PATH="$home/stubbin:$PATH" "$root/bin/dot" </dev/null 2>&1
}

unit_dot_exit_contract () {
  local home root out rc
  # all good, apps on by default when interactive
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  rc=0; out="$(run_dot "$home" "$root" NONINTERACTIVE=0)" || rc=$?
  assert_exit "dot: success is 0" 0 "$rc"
  assert_contains "dot: apps ran by default when interactive" "homebrew--apps" "$(cat "$home/log")"
  assert_contains "dot: defaults ran" "set-defaults" "$(cat "$home/log")"
  rm -rf "$home"
  # NONINTERACTIVE defaults apps to 0
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  rc=0; out="$(run_dot "$home" "$root" NONINTERACTIVE=1)" || rc=$?
  assert_exit "dot: NONINTERACTIVE success is 0" 0 "$rc"
  assert_not_contains "dot: apps skipped under NONINTERACTIVE" "homebrew--apps" "$(cat "$home/log")"
  rm -rf "$home"
  # explicit DOTFILES_INSTALL_APPS=1 under NONINTERACTIVE
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  rc=0; out="$(run_dot "$home" "$root" NONINTERACTIVE=1 DOTFILES_INSTALL_APPS=1)" || rc=$?
  assert_exit "dot: explicit apps=1 is 0" 0 "$rc"
  assert_contains "dot: explicit apps=1 runs apps" "homebrew--apps" "$(cat "$home/log")"
  rm -rf "$home"
  # Explicit 0 also disables applications in an interactive run.
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  rc=0; out="$(run_dot "$home" "$root" NONINTERACTIVE=0 DOTFILES_INSTALL_APPS=0)" || rc=$?
  assert_exit "dot: explicit apps=0 is 0" 0 "$rc"
  assert_not_contains "dot: explicit apps=0 skips apps" "homebrew--apps" "$(cat "$home/log")"
  assert_contains "dot: explicit apps=0 still runs defaults" "set-defaults" "$(cat "$home/log")"
  rm -rf "$home"
  # invalid DOTFILES_INSTALL_APPS
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  rc=0; out="$(run_dot "$home" "$root" DOTFILES_INSTALL_APPS=yes)" || rc=$?
  assert_exit "dot: invalid DOTFILES_INSTALL_APPS is 1" 1 "$rc"
  assert_contains "dot: invalid apps flag names the setting" "DOTFILES_INSTALL_APPS must be 0 or 1" "$out"
  assert_no_file "$home/log"
  rm -rf "$home"
  # optional apps failure: 2, defaults still run, retry named and quoted
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  echo 1 > "$home/rc.homebrew--apps"
  rc=0; out="$(run_dot "$home" "$root" NONINTERACTIVE=0)" || rc=$?
  assert_exit "dot: apps failure is 2" 2 "$rc"
  assert_contains "dot: apps retry is quoted for the spaced root" "'$(CDPATH='' cd -- "$root" && /bin/pwd -P)/homebrew/install.sh' --apps" "$out"
  assert_contains "dot: defaults still ran after apps failure" "set-defaults" "$(cat "$home/log")"
  rm -rf "$home"
  # defaults partial failure: 2
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  echo 2 > "$home/rc.defaults"
  rc=0; out="$(run_dot "$home" "$root" NONINTERACTIVE=1)" || rc=$?
  assert_exit "dot: defaults status 2 is 2" 2 "$rc"
  assert_contains "dot: defaults retry is quoted for the spaced root" "'$(CDPATH='' cd -- "$root" && /bin/pwd -P)/osx/set-defaults.sh'" "$out"
  rm -rf "$home"
  # core failure: 1, nothing after
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  echo 1 > "$home/rc.alpha"
  rc=0; out="$(run_dot "$home" "$root" NONINTERACTIVE=0)" || rc=$?
  assert_exit "dot: core failure is 1" 1 "$rc"
  assert_not_contains "dot: nothing ran after the core failure" "set-defaults" "$(cat "$home/log")"
  rm -rf "$home"
  # defaults hard failure: 1
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  echo 1 > "$home/rc.defaults"
  rc=0; out="$(run_dot "$home" "$root" NONINTERACTIVE=1)" || rc=$?
  assert_exit "dot: defaults status 1 is 1" 1 "$rc"
  rm -rf "$home"
}

# unit_bootstrap_exit_status_propagates: the real script/bootstrap, run end
# to end against a temp HOME with a stub bin/dot, returns bin/dot's status
# and ends with the matching line, after the git config and linking steps
# actually ran. sudo is stubbed so the ticket drop touches nothing on the
# host; the case is skipped where the host's own state would send
# bootstrap into a login-shell change or a Command Line Tools install.
unit_bootstrap_exit_status_propagates () {
  local home root out rc code account
  home="$(mk_tmphome)"
  account="$(in_bootstrap "$home" account_shell)"
  if [ "$(basename "${account:-/}")" != zsh ]; then
    t_skip "login shell is not zsh; bootstrap would try to change it"
    rm -rf "$home"; return
  fi
  if [ "$(uname -s)" = Darwin ] && ! in_bootstrap "$home" clt_present >/dev/null; then
    t_skip "Command Line Tools absent; bootstrap would try to install them"
    rm -rf "$home"; return
  fi
  root="$home/dot files"
  mkdir -p "$root/script" "$root/bin" "$root/zsh" "$root/git" "$root/linux" "$home/stubbin"
  # bootstrap resolves its root with /bin/pwd -P, so links carry the physical path.
  root="$(CDPATH='' cd -- "$root" && /bin/pwd -P)"
  cp "$DOTFILES_ROOT/script/bootstrap" "$DOTFILES_ROOT/script/log.sh" "$DOTFILES_ROOT/script/lib.sh" "$root/script/"
  printf '# zshrc\n' > "$root/zsh/zshrc.symlink"
  printf '# gitconfig\n' > "$root/git/gitconfig.shared.symlink"
  printf '#!/bin/sh\nexit 0\n' > "$root/linux/install.sh"; chmod 0755 "$root/linux/install.sh"
  printf '#!/bin/sh\nexit 0\n' > "$home/stubbin/sudo"; chmod 0755 "$home/stubbin/sudo"
  for code in 0 2 1; do
    printf '#!/bin/sh\necho "stub dot"\nexit %s\n' "$code" > "$root/bin/dot"; chmod 0755 "$root/bin/dot"
    rm -rf "$home/.zshrc" "$home/.gitconfig" "$home/.gitconfig.local"
    rc=0; out="$(HOME="$home" PATH="$home/stubbin:$PATH" NONINTERACTIVE=1 GIT_AUTHORNAME="Ada Lovelace" GIT_AUTHOREMAIL="ada@example.org" /bin/bash "$root/script/bootstrap" </dev/null 2>&1)" || rc=$?
    assert_exit "bootstrap returns bin/dot's status $code" "$code" "$rc"
    assert_contains "bootstrap ran bin/dot" "stub dot" "$out"
    assert_not_contains "bootstrap's exit backstop stays quiet for status $code" "stopped unexpectedly" "$out"
    case "$code" in
      0) assert_contains "status 0 ends with the success line" "All installed" "$out" ;;
      2) assert_contains "status 2 ends with the warnings line" "completed with warnings" "$out" ;;
      1) assert_contains "status 1 ends with the failure line" "bin/dot failed with status 1" "$out" ;;
    esac
    assert_symlink "$home/.zshrc" "$root/zsh/zshrc.symlink"
    assert_eq "identity written before bin/dot ran" "Ada Lovelace" "$(git config --file "$home/.gitconfig.local" user.name)"
  done
  rm -rf "$home"
}
