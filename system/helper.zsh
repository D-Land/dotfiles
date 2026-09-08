rainbow() {
  local id
  for id in {000..255}; do
    print -P -- "$id: %F{$id}The Quick Brown Fox Jumps Over The Lazy Dog%f"
  done
}

# clip -- copy stdin to the clipboard with whatever tool this machine has
# (pbcopy, wl-copy, xclip, xsel); with none, print it instead. Returns 1 in
# that last case so callers can word their message.
clip() {
  if (( $+commands[pbcopy] )); then
    pbcopy
  elif (( $+commands[wl-copy] )); then
    wl-copy
  elif (( $+commands[xclip] )); then
    xclip -selection clipboard
  elif (( $+commands[xsel] )); then
    xsel --clipboard --input
  else
    cat
    return 1
  fi
}
