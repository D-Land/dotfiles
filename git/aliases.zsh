alias gl='git pull --prune'
alias glog="git log --graph --pretty=format:'%Cred%h%Creset %an: %s - %Creset %C(yellow)%d%Creset %Cgreen(%cr)%Creset' --abbrev-commit --date=relative"
alias gp='git push origin HEAD'
alias gd='git diff'
alias gc='git commit'
alias gca='git commit -a'
alias gco='git checkout'
alias gb='git branch'
alias gs='git status -sb'
alias gg='gs'
alias gcm='git commit -m'
alias gsf='git show --pretty="format:" --name-only'

# gcb -- copy the current branch name to the clipboard (see clip in
# system/helper.zsh); prints it when there is no clipboard tool.
gcb() {
  local branch
  branch="$(git symbolic-ref --short HEAD 2>/dev/null)" || { echo "gcb: not on a branch" >&2; return 1; }
  if printf '%s' "$branch" | clip; then
    echo "=> $branch copied to the clipboard."
  else
    echo
  fi
}

# gmb -- list my branches: those matching GMB_PREFIX (default dl/).
gmb() {
  git branch -a | grep -- "${GMB_PREFIX:-dl/}"
}
