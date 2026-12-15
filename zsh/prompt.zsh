autoload colors && colors
# cheers, @ehrenmurdick
# http://github.com/ehrenmurdick/config/blob/master/zsh/prompt.zsh

if (( $+commands[git] )); then
  git="$commands[git]"
else
  git="/usr/bin/git"
fi

# in_git_repo -> 0 inside a git work tree. Gates the dirty and unpushed
# checks so `git status` and `git cherry` never run outside a repository.
in_git_repo() {
  "$git" rev-parse --is-inside-work-tree &>/dev/null
}

git_prompt_info() {
  local ref
  ref="$("$git" symbolic-ref HEAD 2>/dev/null)" || return
  echo "${ref#refs/heads/}"
}

git_dirty() {
  in_git_repo || return 0
  if [[ -z "$("$git" status --porcelain 2>/dev/null)" ]]; then
    echo "on %{$fg_bold[green]%}$(git_prompt_info)%{$reset_color%}"
  else
    echo "on %{$fg_bold[red]%}$(git_prompt_info)%{$reset_color%}"
  fi
}

unpushed() {
  in_git_repo || return 0
  "$git" cherry -v '@{upstream}' 2>/dev/null
}

need_push() {
  if [[ -z "$(unpushed)" ]]; then
    echo " "
  else
    echo " with %{$fg_bold[magenta]%}unpushed%{$reset_color%} "
  fi
}

directory_name() {
  echo "%{$fg_bold[cyan]%}%5~%{$reset_color%}"
}

# Show the hostname when the shell was reached over SSH.
host_name() {
  if [[ -n "$SSH_CONNECTION" ]]; then
    echo "%{$fg_bold[yellow]%}%m%{$reset_color%} "
  fi
}

the_time() {
  echo "%{$fg_bold[magenta]%}%D{%a %b%e %L:%M%p}%{$reset_color%}"
}

export PROMPT=$'\n$(the_time) $(host_name)$(directory_name) $(git_dirty)$(need_push)\n› '

precmd() {
  title "zsh" "%m" "%55<...<%~"
}
