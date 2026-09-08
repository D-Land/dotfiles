# shellcheck shell=bash
#
# test/unit/links.sh -- the symlink conflict resolver.
# shellcheck disable=SC2030,SC2031  # subshells reassign DOTFILES_ROOT to the same value

# make_link_fixture HOME -> a fake checkout with two symlink sources at a
# spaced path; prints its root.
make_link_fixture () {
  local home="$1" root="$1/dot files"
  mkdir -p "$root/zsh" "$root/git"
  printf '# zshrc\n' > "$root/zsh/zshrc.symlink"
  printf '# gitconfig\n' > "$root/git/gitconfig.symlink"
  printf '%s\n' "$root"
}

# link_with_input HOME SRC DST INPUT -> runs link_file with scripted stdin.
link_with_input () {
  local home="$1" src="$2" dst="$3" input="$4"
  printf '%s' "$input" | in_bootstrap "$home" link_file "$src" "$dst"
}

unit_link_conflict_noninteractive_fails () {
  local home root out rc=0
  home="$(mk_tmphome)"
  root="$(make_link_fixture "$home")"
  printf 'mine\n' > "$home/.zshrc"
  out="$(NONINTERACTIVE=1 in_bootstrap "$home" link_file "$root/zsh/zshrc.symlink" "$home/.zshrc" </dev/null)" || rc=$?
  assert_exit "NONINTERACTIVE conflict fails" 1 "$rc"
  assert_contains "conflict failure names the destination" "$home/.zshrc" "$out"
  assert_eq "conflicting file untouched" "mine" "$(cat "$home/.zshrc")"
  rm -rf "$home"
}

unit_link_conflict_actions () {
  local home root out rc input
  # skip: s, empty, and EOF
  for input in $'s\n' $'\n' ''; do
    home="$(mk_tmphome)"
    root="$(make_link_fixture "$home")"
    printf 'mine\n' > "$home/.zshrc"
    rc=0
    out="$(link_with_input "$home" "$root/zsh/zshrc.symlink" "$home/.zshrc" "$input")" || rc=$?
    assert_exit "skip via '$(printf '%s' "$input" | tr '\n' '$')' exits 0" 0 "$rc"
    assert_eq "skip leaves the file" "mine" "$(cat "$home/.zshrc")"
    rm -rf "$home"
  done
  # overwrite
  home="$(mk_tmphome)"; root="$(make_link_fixture "$home")"
  printf 'mine\n' > "$home/.zshrc"; rc=0
  out="$(link_with_input "$home" "$root/zsh/zshrc.symlink" "$home/.zshrc" $'o\n')" || rc=$?
  assert_exit "overwrite exits 0" 0 "$rc"
  assert_symlink "$home/.zshrc" "$root/zsh/zshrc.symlink"
  assert_eq "overwrite leaves no backup" "0" "$(find "$home" -maxdepth 1 -name '.zshrc.backup.*' | wc -l | tr -d ' ')"
  rm -rf "$home"
  # backup, twice in the same second must produce two distinct names
  home="$(mk_tmphome)"; root="$(make_link_fixture "$home")"
  printf 'mine\n' > "$home/.zshrc"; rc=0
  out="$(link_with_input "$home" "$root/zsh/zshrc.symlink" "$home/.zshrc" $'b\n')" || rc=$?
  assert_exit "backup exits 0" 0 "$rc"
  assert_symlink "$home/.zshrc" "$root/zsh/zshrc.symlink"
  rm "$home/.zshrc"; printf 'mine again\n' > "$home/.zshrc"; rc=0
  out="$(link_with_input "$home" "$root/zsh/zshrc.symlink" "$home/.zshrc" $'b\n')" || rc=$?
  assert_exit "second backup exits 0" 0 "$rc"
  assert_eq "two distinct backup names" "2" "$(find "$home" -maxdepth 1 -name '.zshrc.backup.*' | wc -l | tr -d ' ')"
  rm -rf "$home"
  # invalid input reprompts, then a valid answer is honoured
  home="$(mk_tmphome)"; root="$(make_link_fixture "$home")"
  printf 'mine\n' > "$home/.zshrc"; rc=0
  out="$(link_with_input "$home" "$root/zsh/zshrc.symlink" "$home/.zshrc" $'x\nq\no\n')" || rc=$?
  assert_exit "invalid then valid exits 0" 0 "$rc"
  assert_contains "invalid input warned" "not one of" "$out"
  assert_symlink "$home/.zshrc" "$root/zsh/zshrc.symlink"
  rm -rf "$home"
}

unit_link_all_actions_are_sticky () {
  local home root out rc=0 mode
  for mode in S O B; do
    home="$(mk_tmphome)"
    root="$(make_link_fixture "$home")"
    printf 'mine\n' > "$home/.zshrc"
    printf 'mine\n' > "$home/.gitconfig"
    rc=0
    out="$(printf '%s\n' "$mode" | in_bootstrap "$home" install_dotfiles "$root")" || rc=$?
    assert_exit "'$mode' all: install exits 0" 0 "$rc"
    assert_eq "'$mode' all: prompted once" "1" "$(printf '%s\n' "$out" | grep -c 'File already exists')"
    case "$mode" in
      S)
        assert_eq "skip all leaves .zshrc" "mine" "$(cat "$home/.zshrc")"
        assert_eq "skip all leaves .gitconfig" "mine" "$(cat "$home/.gitconfig")"
        ;;
      O)
        assert_symlink "$home/.zshrc" "$root/zsh/zshrc.symlink"
        assert_symlink "$home/.gitconfig" "$root/git/gitconfig.symlink"
        assert_eq "overwrite all leaves no backups" "0" "$(find "$home" -maxdepth 1 -name '.*.backup.*' | wc -l | tr -d ' ')"
        ;;
      B)
        assert_symlink "$home/.zshrc" "$root/zsh/zshrc.symlink"
        assert_symlink "$home/.gitconfig" "$root/git/gitconfig.symlink"
        assert_eq "backup all made two backups" "2" "$(find "$home" -maxdepth 1 -name '.*.backup.*' | wc -l | tr -d ' ')"
        ;;
    esac
    rm -rf "$home"
  done
}
