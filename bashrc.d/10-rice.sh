# Shell glow-up: Git-aware prompt + modern CLI aliases (sourced automatically by ~/.bashrc)

# Modern ls via eza
if command -v eza >/dev/null 2>&1; then
  alias ls='eza --icons=auto --group-directories-first'
  alias ll='eza -lh --icons=auto --group-directories-first --git'
  alias la='eza -lha --icons=auto --group-directories-first --git'
  alias lt='eza --tree --level=2 --icons=auto --group-directories-first'
fi

if command -v fastfetch >/dev/null 2>&1; then
  alias ff='fastfetch'
fi

if command -v bat >/dev/null 2>&1; then
  alias batp='bat --style=plain'
fi

# Clean, fast, zero-dependency Git-aware prompt
__rice_prompt() {
  local exit_code=$?
  local branch="" dirty=""
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    branch="$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)"
    if [[ -n "$(git status --porcelain 2>/dev/null | head -n 1)" ]]; then
      dirty="*"
    fi
  fi

  local c_dir='\[\e[38;5;111m\]'
  local c_git='\[\e[38;5;176m\]'
  local c_dirty='\[\e[38;5;214m\]'
  local c_ok='\[\e[38;5;150m\]'
  local c_err='\[\e[38;5;203m\]'
  local c_reset='\[\e[0m\]'

  local arrow="${c_ok}❯${c_reset}"
  (( exit_code != 0 )) && arrow="${c_err}❯${c_reset}"

  local git_seg=""
  if [[ -n "$branch" ]]; then
    git_seg=" ${c_git}${branch}${c_dirty}${dirty}${c_reset}"
  fi

  PS1="${c_dir}\w${c_reset}${git_seg} ${arrow} "
}

if [[ $- == *i* ]]; then
  PROMPT_COMMAND="__rice_prompt${PROMPT_COMMAND:+;$PROMPT_COMMAND}"
fi
