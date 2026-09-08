# shellcheck shell=bash
#
# test/unit/gitconfig.sh -- ~/.gitconfig.local repair and the placeholder gate.
# shellcheck disable=SC2030,SC2031  # subshells reassign DOTFILES_ROOT to the same value

unit_gitconfig_fresh_write_from_env () {
  local home rc=0
  home="$(mk_tmphome)"
  NONINTERACTIVE=1 GIT_AUTHORNAME='Ada & Charles / "Babbage"' GIT_AUTHOREMAIL="ada+b@example.org" GIT_CREDENTIAL_HELPER="" in_bootstrap "$home" setup_gitconfig >/dev/null || rc=$?
  assert_exit "gitconfig fresh write succeeds" 0 "$rc"
  assert_not_symlink "$home/.gitconfig.local"
  assert_eq "user.name written" 'Ada & Charles / "Babbage"' "$(git config --file "$home/.gitconfig.local" user.name)"
  assert_eq "user.email written" "ada+b@example.org" "$(git config --file "$home/.gitconfig.local" user.email)"
  local expected_helper=cache
  [ "$(uname -s)" = Darwin ] && expected_helper=osxkeychain
  assert_eq "credential.helper defaults per platform" "$expected_helper" "$(git config --file "$home/.gitconfig.local" credential.helper)"
  rm -rf "$home"
}

unit_gitconfig_helper_override () {
  local home rc=0
  home="$(mk_tmphome)"
  NONINTERACTIVE=1 GIT_AUTHORNAME="Ada Lovelace" GIT_AUTHOREMAIL="ada@example.org" GIT_CREDENTIAL_HELPER="store" in_bootstrap "$home" setup_gitconfig >/dev/null || rc=$?
  assert_exit "gitconfig with GIT_CREDENTIAL_HELPER succeeds" 0 "$rc"
  assert_eq "GIT_CREDENTIAL_HELPER honoured" "store" "$(git config --file "$home/.gitconfig.local" credential.helper)"
  rm -rf "$home"
}

unit_gitconfig_partial_repair_preserves_helper () {
  local home rc=0
  home="$(mk_tmphome)"
  git config --file "$home/.gitconfig.local" credential.helper store
  git config --file "$home/.gitconfig.local" user.email ada@example.org
  NONINTERACTIVE=1 GIT_AUTHORNAME="Ada Lovelace" GIT_AUTHOREMAIL="" in_bootstrap "$home" setup_gitconfig >/dev/null || rc=$?
  assert_exit "partial repair succeeds" 0 "$rc"
  assert_eq "missing name repaired" "Ada Lovelace" "$(git config --file "$home/.gitconfig.local" user.name)"
  assert_eq "existing email kept" "ada@example.org" "$(git config --file "$home/.gitconfig.local" user.email)"
  assert_eq "existing helper preserved" "store" "$(git config --file "$home/.gitconfig.local" credential.helper)"
  rm -rf "$home"
}

unit_gitconfig_valid_file_is_inert () {
  local home marker rc=0
  home="$(mk_tmphome)"
  NONINTERACTIVE=1 GIT_AUTHORNAME="Ada Lovelace" GIT_AUTHOREMAIL="ada@example.org" in_bootstrap "$home" setup_gitconfig >/dev/null || rc=$?
  assert_exit "first run succeeds" 0 "$rc"
  touch -t 200001010000 "$home/.gitconfig.local"
  marker="$home/.marker"; touch "$marker"
  rc=0
  # A different identity in the environment must not rewrite a valid file.
  NONINTERACTIVE=1 GIT_AUTHORNAME="Somebody Else" GIT_AUTHOREMAIL="else@example.org" in_bootstrap "$home" setup_gitconfig >/dev/null || rc=$?
  assert_exit "second run succeeds" 0 "$rc"
  assert_untouched "valid ~/.gitconfig.local left untouched on a second run" "$home/.gitconfig.local" "$marker"
  assert_eq "original identity kept" "Ada Lovelace" "$(git config --file "$home/.gitconfig.local" user.name)"
  rm -rf "$home"
}

unit_gitconfig_rejects_missing_or_placeholder_identity () {
  local home out rc name email field scenario
  for scenario in missing blank-name placeholder-name placeholder-email; do
    home="$(mk_tmphome)"
    name="Ada Lovelace"; email="ada@example.org"; field=user.name
    case "$scenario" in
      missing) name=""; email="" ;;
      blank-name) name="" ;;
      placeholder-name) name="Your Name" ;;
      placeholder-email) email="you@example.com"; field=user.email ;;
    esac
    git config --file "$home/.gitconfig.local" credential.helper store
    rc=0
    out="$(NONINTERACTIVE=1 GIT_AUTHORNAME="$name" GIT_AUTHOREMAIL="$email" in_bootstrap "$home" setup_gitconfig </dev/null)" || rc=$?
    assert_exit "$scenario identity fails the gate" 1 "$rc"
    assert_contains "$scenario failure names $field" "$field" "$out"
    assert_not_contains "$scenario never prompts" "What is your git author" "$out"
    assert_eq "$scenario preserves the helper" store "$(git config --file "$home/.gitconfig.local" credential.helper)"
    rm -rf "$home"
  done
}

unit_gitconfig_interactive_prompt () {
  local home out rc=0
  home="$(mk_tmphome)"
  out="$(printf 'Ada Lovelace\nada@example.org\n' | NONINTERACTIVE=0 GIT_AUTHORNAME="" GIT_AUTHOREMAIL="" in_bootstrap "$home" setup_gitconfig)" || rc=$?
  assert_exit "interactive prompt path succeeds" 0 "$rc"
  assert_contains "asked for the name" "author name" "$out"
  assert_eq "prompted name written" "Ada Lovelace" "$(git config --file "$home/.gitconfig.local" user.name)"
  assert_eq "prompted email written" "ada@example.org" "$(git config --file "$home/.gitconfig.local" user.email)"
  rm -rf "$home"
}
