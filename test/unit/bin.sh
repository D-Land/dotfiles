# shellcheck shell=bash
#
# test/unit/bin.sh -- bin/e.

unit_e_splits_editor_setting () {
  local out rc=0
  out="$(VISUAL="printf visual:%s" EDITOR="printf editor:%s" "$DOTFILES_ROOT/bin/e" "some dir" 2>&1)" || rc=$?
  assert_exit "e with a multi-word VISUAL exits 0" 0 "$rc"
  assert_eq "VISUAL wins and its arguments survive" "visual:some dir" "$out"
  out="$(VISUAL="" EDITOR="printf editor:%s" "$DOTFILES_ROOT/bin/e" 2>&1)" || rc=$?
  assert_eq "EDITOR used when VISUAL is empty; default target is ." "editor:." "$out"
}
