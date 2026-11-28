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

# Interactive filter. {preview} is replaced with ENHANZ_PREVIEW (quoted as a
# single argument, with ~ handling for ENHANZ_USE_ABBREV) each time it runs.
if [[ -z "${ENHANZ_FILTER-}" ]]; then
  ENHANZ_FILTER='fzf-tmux --preview {preview} --preview-window right,50% --height 35% --reverse --ansi'
fi

# Show $HOME as ~ in the candidates (as enhancd's ENHANCD_USE_ABBREV).
: "${ENHANZ_USE_ABBREV:=false}"

: "${ENHANZ_FD_MAX_DEPTH:=1}"

# What `cd .` and `cd ~` leave out of the list, separated by spaces or commas:
#   dot       - directories starting with "." (fd without --hidden)
#   gitignore - directories ignored by .gitignore (fd without --no-ignore-vcs)
#   git       - .git directories (fd --exclude .git)
# Set it to an empty string to list everything.
: "${ENHANZ_EXCLUDE=dot gitignore git}"

# Arguments that open the interactive selection (as enhancd's ENHANCD_ARG_*).
# Set one to an empty string to disable it; the plain argument (e.g. "..")
# then behaves as builtin cd. ENHANZ_ARG_HOME also matches its ~-expanded
# form, so `cd ~` (expanded to $HOME by the shell) triggers it.
: "${ENHANZ_ARG_HYPHEN=-}"
: "${ENHANZ_ARG_SINGLE_DOT=.}"
: "${ENHANZ_ARG_DOUBLE_DOT=..}"
: "${ENHANZ_ARG_HOME=~}"

# What ENHANZ_ARG_HYPHEN (cd -) opens:
#   dirstack - select from the directory stack, or builtin cd - if it is empty
#   zi       - delegate to zoxide's interactive selection
#   builtin  - always builtin cd - (back to OLDPWD)
: "${ENHANZ_HYPHEN_MODE:=dirstack}"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
# Each helper starts with `emulate -L zsh` so that user options such as
# KSH_ARRAYS do not change how it works.

# Run the filter command defined in ENHANZ_FILTER.
# Reads candidates from stdin; outputs the selected line to stdout.
# Behaves like enhancd's __enhancd::filter::interactive:
#   - no candidates:   print "no entry" to stderr and return 1
#   - one candidate:   output it without running the filter
#   - empty selection: output nothing and return 0 (e.g. fzf cancelled)
enhanz::filter() {
  emulate -L zsh
  local input selected REPLY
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

  if [[ "$ENHANZ_USE_ABBREV" == true ]]; then
    input="$(enhanz::abbrev "${lines[@]}")"
  fi

  enhanz::filter::command
  selected="$(print -r -- "$input" | eval "$REPLY")"
  [[ -z "$selected" ]] && return 0

  if [[ "$ENHANZ_USE_ABBREV" == true && ( "$selected" == "~" || "$selected" == "~/"* ) ]]; then
    selected="$HOME${selected#\~}"
  fi
  print -r -- "$selected"
}

# Print each path with a leading $HOME replaced by ~ (only on a path
# boundary: $HOME2 is left as is).
enhanz::abbrev() {
  emulate -L zsh
  local line
  for line in "$@"; do
    if [[ "$line" == "$HOME" || "$line" == "$HOME"/* ]]; then
      print -r -- "~${line#"$HOME"}"
    else
      print -r -- "$line"
    fi
  done
}

# Set REPLY to the preview command: ENHANZ_PREVIEW, plus expanding a leading
# ~ when ENHANZ_USE_ABBREV=true (fzf passes {} single-quoted, e.g. '~/src',
# so the shell would not expand it). Kept POSIX: fzf runs it with $SHELL.
enhanz::preview::command() {
  emulate -L zsh
  REPLY="$ENHANZ_PREVIEW"
  if [[ "$ENHANZ_USE_ABBREV" == true ]]; then
    local expand='p={}; case "$p" in "~"|"~/"*) p="$HOME${p#\~}";; esac; '
    local quoted_p='"$p"'
    REPLY="${expand}${REPLY//\{\}/$quoted_p}"
  fi
}

# Set REPLY to ENHANZ_FILTER with {preview} replaced by the quoted preview
# command, ready to be eval'd.
enhanz::filter::command() {
  emulate -L zsh
  local filter="$ENHANZ_FILTER"
  if [[ "$filter" == *'{preview}'* ]]; then
    enhanz::preview::command
    local preview="${(qq)REPLY}"
    filter="${filter//\{preview\}/$preview}"
  fi
  REPLY="$filter"
}

# Succeed if the command at the head of ENHANZ_FILTER can be run.
enhanz::filter::available() {
  emulate -L zsh
  local cmd="${(Q)${(z)ENHANZ_FILTER}[1]}"
  [[ -n "$cmd" ]] && whence -- "$cmd" >/dev/null
}

# Succeed if enhanz can interact with the user via the filter:
# an interactive shell whose stdin/stdout are terminals, with the filter
# command available. Otherwise enhanz::cd behaves as plain builtin cd.
enhanz::cd::ready() {
  emulate -L zsh
  [[ -o interactive ]] && [[ -t 0 && -t 1 ]] && enhanz::filter::available
}

# Like enhanz::cd::ready, but for candidates piped into stdin
# (e.g. `ghq list -p | cd`). The filter reads keys from /dev/tty.
enhanz::cd::ready::stdin() {
  emulate -L zsh
  [[ -o interactive ]] && [[ -p /dev/stdin && -t 1 ]] && enhanz::filter::available
}

# Succeed if the given command (e.g. zoxide, or zi defined by
# `zoxide init zsh`) can be run. Without it, enhanz::cd falls back to
# builtin cd for what needs zoxide.
enhanz::has() {
  emulate -L zsh
  whence -- "$1" >/dev/null
}

# List the given path itself, followed by its subdirectories using fd
# (fdfind on Debian/Ubuntu), or find when neither is installed.
# ENHANZ_EXCLUDE decides what is left out (find cannot read .gitignore).
# Usage: enhanz::list::subdirs /some/path
enhanz::list::subdirs() {
  emulate -L zsh
  local base="${1:-.}" dir item
  local -a fd_opts=(--type d --max-depth "${ENHANZ_FD_MAX_DEPTH}" --hidden --no-ignore-vcs)
  local -a prune=()
  for item in ${(s: :)ENHANZ_EXCLUDE//,/ }; do
    case "$item" in
      dot)
        fd_opts=("${(@)fd_opts:#--hidden}")
        prune+=(-o -name '.*')
        ;;
      gitignore)
        fd_opts=("${(@)fd_opts:#--no-ignore-vcs}")
        ;;
      git)
        fd_opts+=(--exclude .git)
        prune+=(-o -name .git)
        ;;
      *)
        echo "enhanz: unknown ENHANZ_EXCLUDE value '$item'" >&2
        ;;
    esac
  done
  # find: \( -name A -o -name B \) -prune -o ... (drop the leading -o)
  (( ${#prune} )) && prune=('(' "${(@)prune[2,-1]}" ')' -prune -o)

  # Resolve to absolute path so fzf preview works correctly
  base="${base:A}"
  # Match fd's trailing-slash format for directories (avoid "//" for root)
  echo "${base%/}/"
  if (( $+commands[fd] )); then
    fd "${fd_opts[@]}" . "$base"
  elif (( $+commands[fdfind] )); then
    fdfind "${fd_opts[@]}" . "$base"
  elif (( $+commands[find] )); then
    command find "$base" -mindepth 1 -maxdepth "${ENHANZ_FD_MAX_DEPTH}" \
      "${prune[@]}" -type d -print 2>/dev/null |
      while IFS= read -r dir; do
        print -r -- "${dir}/"
      done
  fi
  return 0
}

# List ancestors of the current directory, nearest first (like zsh-bd).
# Each entry carries a trailing slash, matching enhanz::list::subdirs.
# Outputs nothing at the root directory.
enhanz::list::parents() {
  emulate -L zsh
  local dir="$PWD"
  while [[ "$dir" != / ]]; do
    dir="${dir:h}"
    echo "${dir%/}/"
  done
}

# List the directory stack, most recent first, without $PWD and duplicates.
enhanz::list::dirstack() {
  emulate -L zsh
  local -aU dirs=("${dirstack[@]}")
  dirs=("${(@)dirs:#${(b)PWD}}")
  (( ${#dirs} )) && print -rl -- "${dirs[@]}"
  return 0
}

# List zoxide entries with $HOME prepended.
# The current directory is excluded, as enhancd does for its history.
enhanz::list::zoxide() {
  emulate -L zsh
  echo "$HOME"
  zoxide query --list --exclude "$PWD"
}

# Set REPLY to the interactive mode the argument triggers
# (hyphen / single_dot / double_dot / home), or to "" if none.
enhanz::cd::mode() {
  emulate -L zsh
  local arg="$1"
  REPLY=""
  [[ -z "$arg" ]] && return

  if [[ -n "$ENHANZ_ARG_HYPHEN" && "$arg" == "$ENHANZ_ARG_HYPHEN" ]]; then
    REPLY=hyphen
  elif [[ -n "$ENHANZ_ARG_SINGLE_DOT" && "$arg" == "$ENHANZ_ARG_SINGLE_DOT" ]]; then
    REPLY=single_dot
  elif [[ -n "$ENHANZ_ARG_DOUBLE_DOT" && "$arg" == "$ENHANZ_ARG_DOUBLE_DOT" ]]; then
    REPLY=double_dot
  elif [[ -n "$ENHANZ_ARG_HOME" ]] &&
       [[ "$arg" == "$ENHANZ_ARG_HOME" || "$arg" == "${ENHANZ_ARG_HOME/#\~/$HOME}" ]]; then
    REPLY=home
  fi
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

enhanz::cd() {
  # Not `emulate -L zsh`: builtin cd must keep the user's options such as
  # AUTO_PUSHD, CHASE_LINKS or PUSHD_SILENT. Only reset what this code needs.
  setopt local_options no_ksh_arrays no_sh_glob
  local dest REPLY

  # Two-argument form (cd old new): builtin cd
  if (( $# > 1 )); then
    builtin cd "$@"
    return
  fi

  # Candidates piped in with no arguments (e.g. `ghq list -p | cd`, as
  # enhancd). Otherwise stdin is ignored, as builtin cd does.
  if (( $# == 0 )) && [[ -p /dev/stdin ]] && enhanz::cd::ready::stdin; then
    dest="$(enhanz::filter)" || return
    [[ -z "$dest" ]] && return 0
    builtin cd "$dest"
    return
  fi

  enhanz::cd::mode "${1-}"
  local mode="$REPLY"

  # cd options (-P, -L, -q, -s, --, -<n>) and dir stack entries (+<n>)
  # are for builtin cd (as enhancd)
  if [[ -z "$mode" ]] && [[ "${1-}" == -?* || "${1-}" == +<-> ]]; then
    builtin cd "$@"
    return
  fi

  # Not interactive (scripts, $(...), pipes) or no filter: act as plain cd,
  # reading a custom argument (e.g. ENHANZ_ARG_DOUBLE_DOT=...) as its meaning
  if ! enhanz::cd::ready; then
    case "$mode" in
      hyphen)     builtin cd - ;;
      single_dot) builtin cd . ;;
      double_dot) builtin cd .. ;;
      home)       builtin cd "$HOME" ;;
      *)          builtin cd "$@" ;;
    esac
    return
  fi

  case "$mode" in
    hyphen)
      case "$ENHANZ_HYPHEN_MODE" in
        zi)
          if enhanz::has zi; then
            zi
          else
            builtin cd -
          fi
          return
          ;;
        builtin)
          builtin cd -
          return
          ;;
        dirstack) ;;
        *)
          echo "enhanz: unknown ENHANZ_HYPHEN_MODE '$ENHANZ_HYPHEN_MODE', using dirstack" >&2
          ;;
      esac
      # Directory stack (pushd / AUTO_PUSHD) if any, otherwise back to OLDPWD
      local stack
      stack="$(enhanz::list::dirstack)"
      if [[ -z "$stack" ]]; then
        builtin cd -
        return
      fi
      dest="$(print -r -- "$stack" | enhanz::filter)" || return
      ;;
    single_dot)
      # Current directory itself + its subdirectories
      dest="$(enhanz::list::subdirs . | enhanz::filter)" || return
      ;;
    double_dot)
      # Ancestors of the current directory (nearest first)
      dest="$(enhanz::list::parents | enhanz::filter)" || return
      ;;
    home)
      # Home itself + its subdirectories
      dest="$(enhanz::list::subdirs "$HOME" | enhanz::filter)" || return
      ;;
    *)
      if (( $# == 0 )); then
        # No args: zoxide list (with ~ at top) -> fzf -> cd
        if ! enhanz::has zoxide; then
          builtin cd
          return
        fi
        dest="$(enhanz::list::zoxide | enhanz::filter)" || return
      elif [[ "$1" == - || -d "$1" ]]; then
        # "-" (when ENHANZ_ARG_HYPHEN is changed) or an existing directory
        builtin cd "$1"
        return
      elif builtin cd "$1" 2>/dev/null; then
        # A directory builtin cd can still reach (e.g. found via CDPATH)
        return
      elif enhanz::has zi; then
        # Anything else: let zoxide handle it
        zi "$1"
        return
      else
        # No zoxide: report the error as builtin cd does
        builtin cd "$1"
        return
      fi
      ;;
  esac

  # Cancelled or empty selection: silent no-op that still succeeds (as enhancd)
  [[ -z "$dest" ]] && return 0
  builtin cd "$dest"
}
