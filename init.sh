# enhanz - zoxide + fzf powered cd
# Source this file AFTER `eval "$(zoxide init zsh)"`

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------
: "${ENHANZ_FILTER:="fzf-tmux --preview 'eza -alF --tree --level 1 --group-directories-first --git-ignore --git --no-user --no-time --no-filesize --no-permissions --color=always {}' --preview-window right,50% --height 35% --reverse --ansi"}"
: "${ENHANZ_FD_MAX_DEPTH:=1}"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

# Run the filter command defined in ENHANZ_FILTER.
# Reads candidates from stdin; outputs the selected line to stdout.
enhanz::filter() {
  eval "$ENHANZ_FILTER"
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

# List zoxide entries with $HOME prepended.
enhanz::list::zoxide() {
  echo "$HOME"
  zoxide query --list
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

enhanz::cd() {
  case "${1-}" in
    "")
      # No args: zoxide list (with ~ at top) -> fzf -> cd
      local dest
      dest="$(enhanz::list::zoxide | enhanz::filter)"
      [[ -n "$dest" ]] && builtin cd "$dest"
      ;;
    -)
      # Dash: delegate to zoxide interactive
      zi
      ;;
    .)
      # Dot: subdirectories of current directory
      local dest
      dest="$(enhanz::list::subdirs . | enhanz::filter)"
      [[ -n "$dest" ]] && builtin cd "$dest"
      ;;
    ..)
      # Double dot: subdirectories of parent directory
      local dest
      dest="$(enhanz::list::subdirs .. | enhanz::filter)"
      [[ -n "$dest" ]] && builtin cd "$dest"
      ;;
    ~|"$HOME")
      # Home: subdirectories of home
      local dest
      dest="$(enhanz::list::subdirs "$HOME" | enhanz::filter)"
      [[ -n "$dest" ]] && builtin cd "$dest"
      ;;
    *)
      if [[ -d "$1" ]]; then
        # Existing directory: go directly
        builtin cd "$1"
      else
        # Anything else: let zoxide handle it
        zi "$1"
      fi
      ;;
  esac
}
