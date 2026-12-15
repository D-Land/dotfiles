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

# Exercise the same sequence as main, with an isolated copy of the Git topic.
gitconfig_fixture_install () {
  DOTFILES_ROOT="$HOME/dot files"
  setup_gitconfig
  install_dotfiles "$DOTFILES_ROOT"
  install_gitconfig
}

unit_gitconfig_global_writes_and_migration () {
  local home root legacy rc mode
  for mode in fresh legacy dangling; do
    home="$(mk_tmphome)"
    root="$home/dot files"
    legacy="$root/git/gitconfig.symlink"
    mkdir -p "$root/git"
    cp "$DOTFILES_ROOT/git/gitconfig.shared.symlink" "$root/git/"
    if [ "$mode" != fresh ]; then
      ln -s "$legacy" "$home/.gitconfig"
    fi
    if [ "$mode" = legacy ]; then
      git config --file "$legacy" user.name "Legacy Name"
      git config --file "$legacy" user.email legacy@example.org
      git config --file "$legacy" credential.helper store
      cp "$legacy" "$home/original"
    fi
    rc=0
    NONINTERACTIVE=1 GIT_AUTHORNAME="New Name" GIT_AUTHOREMAIL=new@example.org \
      in_bootstrap "$home" gitconfig_fixture_install >/dev/null || rc=$?
    assert_exit "$mode: set up Git unattended" 0 "$rc"
    assert_not_symlink "$home/.gitconfig"
    assert_symlink "$home/.gitconfig.shared" "$root/git/gitconfig.shared.symlink"
    assert_eq "$mode: Git sees shared settings" nvim "$(HOME="$home" git config --global --includes core.editor)"
    if [ "$mode" = legacy ]; then
      assert_eq "legacy name migrated" "Legacy Name" "$(git config --file "$home/.gitconfig.local" user.name)"
      assert_eq "legacy email migrated" legacy@example.org "$(HOME="$home" git config --global --includes user.email)"
      assert_eq "legacy helper migrated" store "$(git config --file "$home/.gitconfig.local" credential.helper)"
      assert_runs "original Git config preserved" cmp "$legacy" "$home/original"
    fi
    HOME="$home" git config --global user.email changed@example.org
    NONINTERACTIVE=1 in_bootstrap "$home" gitconfig_fixture_install >/dev/null || rc=$?
    assert_exit "$mode: rerun succeeds" 0 "$rc"
    assert_eq "$mode: global edit survives" changed@example.org "$(HOME="$home" git config --global --includes user.email)"
    assert_runs "$mode: shared config untouched" cmp "$root/git/gitconfig.shared.symlink" "$DOTFILES_ROOT/git/gitconfig.shared.symlink"
    rm -rf "$home"
  done
}

unit_gitconfig_unmanaged_file_is_protected () {
  local home rc=0
  home="$(mk_tmphome)"
  mkdir -p "$home/dot files/git"
  cp "$DOTFILES_ROOT/git/gitconfig.shared.symlink" "$home/dot files/git/"
  printf '# mine\n' > "$home/.gitconfig"
  NONINTERACTIVE=1 GIT_AUTHORNAME="New Name" GIT_AUTHOREMAIL=new@example.org \
    in_bootstrap "$home" gitconfig_fixture_install >/dev/null || rc=$?
  assert_exit "unmanaged global config stops unattended setup" 1 "$rc"
  assert_eq "global config preserved" "# mine" "$(cat "$home/.gitconfig")"
  rm -rf "$home"
}

# An existing ~/.gitconfig is the user's own. "Overwrite all", answered at
# the ~/.gitignore conflict, never reaches it; each scenario then leaves the
# next prompt unanswered or accepts it.
unit_gitconfig_existing_file_is_kept () {
  local home root out rc scenario answers
  for scenario in file-unanswered file-accepted link-unanswered; do
    home="$(mk_tmphome)"
    root="$home/dot files"
    mkdir -p "$root/git"
    cp "$DOTFILES_ROOT/git/gitconfig.shared.symlink" "$DOTFILES_ROOT/git/gitignore.symlink" "$root/git/"
    printf 'mine\n' > "$home/.gitignore"
    git config --file "$home/mine" core.editor vim
    git config --file "$home/mine" alias.mine status
    chmod 0640 "$home/mine"
    answers=$'O\n'
    case "$scenario" in
      file-accepted) answers=$'O\ny\n'; cp -p "$home/mine" "$home/.gitconfig" ;;
      file-unanswered) cp -p "$home/mine" "$home/.gitconfig" ;;
      link-unanswered) ln -s "$home/mine" "$home/.gitconfig" ;;
    esac
    rc=0
    out="$(printf '%s' "$answers" | NONINTERACTIVE=0 GIT_AUTHORNAME="New Name" GIT_AUTHOREMAIL=new@example.org \
      in_bootstrap "$home" gitconfig_fixture_install)" || rc=$?
    assert_exit "$scenario: interactive setup succeeds" 0 "$rc"
    assert_symlink "$home/.gitignore" "$root/git/gitignore.symlink"
    assert_contains "$scenario: asked about the global config itself" "$home/.gitconfig" "$(printf '%s\n' "$out" | grep -F ' ?  ' | tail -n 1)"
    case "$scenario" in
      file-unanswered)
        assert_not_symlink "$home/.gitconfig"
        assert_runs "$scenario: global config untouched" cmp "$home/.gitconfig" "$home/mine"
        ;;
      link-unanswered)
        assert_symlink "$home/.gitconfig" "$home/mine"
        ;;
      file-accepted)
        assert_not_symlink "$home/.gitconfig"
        # shellcheck disable=SC2088  # the literal tilde is what the file must say
        assert_eq "$scenario: the include comes first" "~/.gitconfig.shared" "$(sed -n '2s/^.*= //p' "$home/.gitconfig")"
        assert_eq "$scenario: existing settings follow unchanged" "$(cat "$home/mine")" "$(tail -n +3 "$home/.gitconfig")"
        assert_eq "$scenario: mode kept" 640 "$(file_mode "$home/.gitconfig")"
        assert_eq "$scenario: an existing setting beats the shared one" vim "$(HOME="$home" git config --global --includes core.editor)"
        assert_eq "$scenario: shared settings are read" simple "$(HOME="$home" git config --global --includes push.default)"
        assert_eq "$scenario: identity is read" new@example.org "$(HOME="$home" git config --global --includes user.email)"
        cp -p "$home/.gitconfig" "$home/after"
        rc=0
        NONINTERACTIVE=1 in_bootstrap "$home" gitconfig_fixture_install >/dev/null || rc=$?
        assert_exit "$scenario: unattended rerun succeeds" 0 "$rc"
        assert_runs "$scenario: rerun changes nothing" cmp "$home/.gitconfig" "$home/after"
        ;;
    esac
    assert_runs "$scenario: original settings file untouched" git config --file "$home/mine" alias.mine
    assert_eq "$scenario: nothing staged or backed up is left behind" "" \
      "$(find "$home" -maxdepth 1 -name '.gitconfig.*' ! -name .gitconfig.local ! -name .gitconfig.shared)"
    rm -rf "$home"
  done
}
