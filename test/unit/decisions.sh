# shellcheck shell=bash
#
# test/unit/decisions.sh -- bootstrap: NONINTERACTIVE validation, ~/.localrc
# pinning, the login-shell and sudo decisions.
# shellcheck disable=SC2030,SC2031  # subshells reassign DOTFILES_ROOT to the same value

unit_shell_decision () {
  local home out rc
  home="$(mk_tmphome)"
  local shells=$'/bin/sh\n/bin/bash\n/bin/zsh\n/usr/bin/zsh'
  rc=0; out="$(in_bootstrap "$home" shell_decision /bin/zsh /bin/zsh "$shells" 0)" || rc=$?
  assert_exit "zsh already: exit 0" 0 "$rc"; assert_eq "zsh already: keep" "keep" "$out"
  rc=0; out="$(in_bootstrap "$home" shell_decision /usr/bin/zsh /usr/bin/zsh "$shells" 1)" || rc=$?
  assert_eq "zsh at /usr/bin: keep" "keep" "$out"
  rc=0; out="$(in_bootstrap "$home" shell_decision /bin/bash "" "$shells" 1)" || rc=$?
  assert_exit "zsh missing: fails" 1 "$rc"; assert_contains "zsh missing: names apt" "apt-get install -y zsh" "$out"
  rc=0; out="$(in_bootstrap "$home" shell_decision /bin/bash /opt/zsh $'/bin/sh\n/bin/bash' 1)" || rc=$?
  assert_exit "zsh not in /etc/shells: fails" 1 "$rc"; assert_contains "not in /etc/shells: names the file" "/etc/shells" "$out"
  rc=0; out="$(in_bootstrap "$home" shell_decision /bin/bash /bin/zsh "$shells" 0)" || rc=$?
  assert_exit "bash under NONINTERACTIVE: fails" 1 "$rc"; assert_contains "NONINTERACTIVE names chsh" "chsh -s /bin/zsh" "$out"
  rc=0; out="$(in_bootstrap "$home" shell_decision /bin/bash /bin/zsh "$shells" 1)" || rc=$?
  assert_exit "bash interactive: exit 0" 0 "$rc"; assert_eq "bash interactive: chsh" "chsh" "$out"
  rc=0; out="$(in_bootstrap "$home" shell_decision "" /bin/zsh "$shells" 0)" || rc=$?
  assert_exit "unknown account shell under NONINTERACTIVE: fails" 1 "$rc"
  # Unattended, the login shell is checked before packages, so zsh may be
  # absent: the failure still names chsh, not apt.
  rc=0; out="$(in_bootstrap "$home" shell_decision /bin/bash "" "$shells" 0)" || rc=$?
  assert_exit "bash under NONINTERACTIVE without zsh: fails" 1 "$rc"
  assert_contains "NONINTERACTIVE without zsh names chsh" "chsh -s" "$out"
  rm -rf "$home"
}

unit_sudo_mode_root_never_probes_sudo () {
  local out
  out="$(
    # shellcheck disable=SC2317,SC2329  # invoked by sudo_mode
    id () { printf '0\n'; }
    # shellcheck disable=SC2317,SC2329  # must not be invoked by sudo_mode
    sudo () { printf 'unexpected sudo call\n'; return 1; }
    NONINTERACTIVE=1 sudo_mode
  )"
  assert_eq "root installs directly without probing sudo" root "$out"
}

unit_noninteractive_value_validation () {
  local home out rc v
  home="$(mk_tmphome)"
  for v in 0 1 ""; do
    rc=0; out="$(NONINTERACTIVE="$v" in_bootstrap "$home" require_valid_noninteractive)" || rc=$?
    assert_exit "NONINTERACTIVE='$v' accepted" 0 "$rc"
  done
  for v in true yes 2; do
    rc=0; out="$(NONINTERACTIVE="$v" in_bootstrap "$home" require_valid_noninteractive)" || rc=$?
    assert_exit "NONINTERACTIVE='$v' rejected" 1 "$rc"
    # Even before the check, an odd value never reads as interactive.
    rc=0; NONINTERACTIVE="$v" in_bootstrap "$home" is_interactive >/dev/null || rc=$?
    assert_exit "NONINTERACTIVE='$v' is not interactive" 1 "$rc"
  done
  rc=0; NONINTERACTIVE=0 in_bootstrap "$home" is_interactive >/dev/null || rc=$?
  assert_exit "NONINTERACTIVE=0 is interactive" 0 "$rc"
  rm -rf "$home"
  # bin/dot refuses the same values before doing anything.
  local root
  home="$(mk_tmphome)"; root="$(make_orchestration_fixture "$home")"
  rc=0; out="$(run_dot "$home" "$root" NONINTERACTIVE=yes)" || rc=$?
  assert_exit "dot: NONINTERACTIVE=yes is 1" 1 "$rc"
  assert_no_file "$home/log"
  rm -rf "$home"
}

# localrc_probe -> runs inside in_bootstrap: loads ~/.localrc, then prints
# what this shell and a child process see.
localrc_probe () {
  load_localrc
  printf '%s|%s|%s|' "$DOTFILES_ROOT" "${NONINTERACTIVE:-}" "${GIT_AUTHORNAME:-}"
  # shellcheck disable=SC2016  # expanded by the child shell on purpose
  sh -c 'printf "%s|%s|%s" "$GIT_AUTHORNAME" "$DOTFILES_INSTALL_APPS" "${GMB_PREFIX-unset}"'
}

localrc_flag () {
  load_localrc
  printf '%s' "${NONINTERACTIVE:-}"
}

localrc_then_check () {
  load_localrc
  require_valid_noninteractive
}

unit_localrc_cannot_override_root_or_unattended () {
  local home out rc
  home="$(mk_tmphome)"
  printf 'DOTFILES_ROOT=/nowhere/else\nNONINTERACTIVE=0\nGIT_AUTHORNAME="Ada Lovelace"\nDOTFILES_INSTALL_APPS=0\n' > "$home/.localrc"
  rc=0; out="$(unset GMB_PREFIX; NONINTERACTIVE=1 in_bootstrap "$home" localrc_probe 2>&1)" || rc=$?
  assert_exit "load_localrc succeeds" 0 "$rc"
  assert_contains "root and unattended pinned, set variables exported, unset ones left unset" "$DOTFILES_ROOT|1|Ada Lovelace|Ada Lovelace|0|unset" "$out"
  assert_contains "overrides are warned about" "ignored" "$out"
  # Without an unattended caller, the file may itself request an unattended run.
  printf 'NONINTERACTIVE=1\n' > "$home/.localrc"
  out="$(in_bootstrap "$home" localrc_flag)"
  assert_eq "localrc may turn an interactive run unattended" "1" "$out"
  printf 'NONINTERACTIVE=true\n' > "$home/.localrc"
  rc=0; out="$(in_bootstrap "$home" localrc_then_check)" || rc=$?
  assert_exit "localrc NONINTERACTIVE=true is refused" 1 "$rc"
  rm -rf "$home"
}
