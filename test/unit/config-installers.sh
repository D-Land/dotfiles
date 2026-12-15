# shellcheck shell=bash
#
# test/unit/config-installers.sh -- nvim/install.sh and ghostty/install.sh through link_config.

# make_config_fixture HOME -> a copy of the two config installers at a
# spaced path. The installers self-locate, so the fixture holds the helpers
# they source; the DOTFILES_ROOT the callers pass is ignored by design.
make_config_fixture () {
  local home="$1" root="$1/dot files"
  mkdir -p "$root/script" "$root/nvim" "$root/ghostty"
  cp "$DOTFILES_ROOT/script/log.sh" "$DOTFILES_ROOT/script/lib.sh" "$root/script/"
  cp "$DOTFILES_ROOT/nvim/install.sh" "$root/nvim/"
  cp "$DOTFILES_ROOT/ghostty/install.sh" "$root/ghostty/"
  printf 'return {}\n' > "$root/nvim/init.lua"
  printf 'font-size = 13\n' > "$root/ghostty/config"
  # The installers self-locate with /bin/pwd -P, so report the physical path.
  ( CDPATH='' cd -- "$root" && /bin/pwd -P )
}

unit_config_installers () {
  local home root out rc name link target
  for name in nvim ghostty; do
    home="$(mk_tmphome)"
    root="$(make_config_fixture "$home")"
    if [ "$name" = nvim ]; then
      link="$home/.config/nvim"
      target="$root/nvim"
    else
      link="$home/.config/ghostty/config"
      target="$root/ghostty/config"
    fi
    mkdir -p "$home/decoy/$name"
    rc=0
    out="$(
      cd "$root" || exit 1
      HOME="$home" CDPATH="$home/decoy" /bin/bash "$name/install.sh" 2>&1
    )" || rc=$?
    if [ "$rc" -ne 0 ]; then
      printf '%s\n' "$out" >&2
    fi
    assert_exit "$name: fresh link with CDPATH set exits 0" 0 "$rc"
    assert_symlink "$link" "$target"
    rm -rf "$home"
  done
}
