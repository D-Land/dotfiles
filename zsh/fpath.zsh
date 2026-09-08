# Add each topic folder to fpath so topics can provide autoloadable functions
# and completion scripts. (/N): directories only, nothing when none match.
for topic_folder in "$DOTFILES_ROOT"/*(/N); do
  fpath=("$topic_folder" $fpath)
done
unset topic_folder
