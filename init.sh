# enhanz - zoxide + fzf powered cd
# Source this file AFTER `eval "$(zoxide init zsh)"`

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------
# Preview command for fzf ({} is replaced with the candidate path).
# Use eza when available, otherwise fall back to ls.
if [[ -z "${ENHANZ_PREVIEW-}" ]]; then
  if (( $+commands[eza] )); then
    ENHANZ_PREVIEW='eza -alF --tree --level 1 --group-directories-first --git-ignore --git --no-user --no-time --no-filesize --no-permissions --color=always {}'
  elif command ls --color=always / >/dev/null 2>&1; then
    ENHANZ_PREVIEW='ls -alF --color=always {}'  # GNU coreutils / busybox
  else
    ENHANZ_PREVIEW='ls -alFG {}'  # BSD (macOS)
  fi
fi
: "${ENHANZ_FILTER:="fzf-tmux --preview ${(qq)ENHANZ_PREVIEW} --preview-window right,50% --height 35% --reverse --ansi"}"
: "${ENHANZ_FD_MAX_DEPTH:=1}"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

# Run the filter command defined in ENHANZ_FILTER.
# Reads candidates from stdin; outputs the selected line to stdout.
# Behaves like enhancd's __enhancd::filter::interactive:
#   - no candidates:   print "no entry" to stderr and return 1
#   - one candidate:   output it without running the filter
#   - empty selection: output nothing and return 0 (e.g. fzf cancelled)
enhanz::filter() {
  local input selected
  local -a lines
  input="$(command cat)"

  if [[ -z "$input" ]]; then
    echo "no entry" >&2
    return 1
  fi

  lines=("${(@f)input}")
  if (( ${#lines} == 1 )); then
    print -r -- "$input"
    return 0
  fi

  selected="$(print -r -- "$input" | eval "$ENHANZ_FILTER")"
  [[ -n "$selected" ]] && print -r -- "$selected"
  return 0
}

# Succeed if the command at the head of ENHANZ_FILTER can be run.
enhanz::filter::available() {
  local cmd="${(Q)${(z)ENHANZ_FILTER}[1]}"
  [[ -n "$cmd" ]] && whence -- "$cmd" >/dev/null
}

# Succeed if enhanz can interact with the user via the filter:
# an interactive shell whose stdin/stdout are terminals, with the filter
# command available. Otherwise enhanz::cd behaves as plain builtin cd.
enhanz::cd::ready() {
  [[ -o interactive ]] && [[ -t 0 && -t 1 ]] && enhanz::filter::available
}

# List the given path itself, followed by its subdirectories using fd.
# Usage: enhanz::list::subdirs /some/path
enhanz::list::subdirs() {
  local base="${1:-.}"
  # Resolve to absolute path so fzf preview works correctly
  base="${base:A}"
  # Match fd's trailing-slash format for directories (avoid "//" for root)
  echo "${base%/}/"
  fd --type d --max-depth "${ENHANZ_FD_MAX_DEPTH}" . "$base"
}

# List ancestors of the current directory, nearest first (like zsh-bd).
# Each entry carries a trailing slash, matching enhanz::list::subdirs.
# Outputs nothing at the root directory.
enhanz::list::parents() {
  local dir="$PWD"
  while [[ "$dir" != / ]]; do
    dir="${dir:h}"
    echo "${dir%/}/"
  done
}

# List zoxide entries with $HOME prepended.
# The current directory is excluded, as enhancd does for its history.
enhanz::list::zoxide() {
  echo "$HOME"
  zoxide query --list --exclude "$PWD"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

enhanz::cd() {
  local dest

  # cd options (-P, -L, -q, -s, --, -<n>), dir stack entries (+<n>) and the
  # two-argument form (cd old new) are for builtin cd (as enhancd)
  if (( $# > 1 )) || [[ "${1-}" == -?* || "${1-}" == +<-> ]]; then
    builtin cd "$@"
    return
  fi

  # Not interactive (scripts, $(...), pipes) or no filter: act as plain cd
  if ! enhanz::cd::ready; then
    builtin cd "$@"
    return
  fi

  case "${1-}" in
    "")
      # No args: zoxide list (with ~ at top) -> fzf -> cd
      dest="$(enhanz::list::zoxide | enhanz::filter)" || return
      ;;
    -)
      # Dash: delegate to zoxide interactive
      zi
      return
      ;;
    .)
      # Dot: current directory itself + its subdirectories
      dest="$(enhanz::list::subdirs . | enhanz::filter)" || return
      ;;
    ..)
      # Double dot: ancestors of the current directory (nearest first)
      dest="$(enhanz::list::parents | enhanz::filter)" || return
      ;;
    ~|"$HOME")
      # Home: home itself + its subdirectories
      dest="$(enhanz::list::subdirs "$HOME" | enhanz::filter)" || return
      ;;
    *)
      if [[ -d "$1" ]]; then
        # Existing directory: go directly
        builtin cd "$1"
      else
        # Anything else: let zoxide handle it
        zi "$1"
      fi
      return
      ;;
  esac

  # Cancelled or empty selection: silent no-op that still succeeds (as enhancd)
  [[ -z "$dest" ]] && return 0
  builtin cd "$dest"
}
