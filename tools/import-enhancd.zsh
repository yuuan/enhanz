#!/usr/bin/env zsh
# Import enhancd's log into zoxide's database.
#
# Usage: zsh import-enhancd.zsh [-n|--dry-run] [-l|--limit N] [LOG]
#
#   LOG            enhancd's log (default: ${ENHANCD_DIR:-~/.enhancd}/enhancd.log)
#   -n, --dry-run  print the entries in z's format instead of importing them
#   -l, --limit N  import only the newest N directories
#
# enhancd's log records neither visit counts nor times. It is only a list of
# directories, newest at the bottom, and it also holds the subdirectories that
# enhancd scanned when it first entered a directory, which were never visited.
# So every entry gets a rank of at most 1, by position: the newest gets 1 and
# older ones get less. A single real visit (rank +1) then outranks any of
# them, and zoxide's aging removes the ones that are never visited again.
# All entries share the log's modification time as their last access.
#
# Directories that no longer exist, and those matching _ZO_EXCLUDE_DIRS
# (default: $HOME), are skipped. Entries already in zoxide's database are
# merged: their rank is added to.

emulate zsh
setopt extended_glob

local prog=${0:t}
local log= limit=0 dry_run=false

usage() {
  print -r -- "usage: $prog [-n|--dry-run] [-l|--limit N] [LOG]"
}

while (( $# )); do
  case $1 in
    -n|--dry-run) dry_run=true ;;
    -l|--limit)
      if [[ $2 != <1-> ]]; then
        print -ru2 -- "$prog: --limit needs a positive number"
        return 2
      fi
      limit=$2
      shift
      ;;
    --limit=*)
      limit=${1#*=}
      if [[ $limit != <1-> ]]; then
        print -ru2 -- "$prog: --limit needs a positive number"
        return 2
      fi
      ;;
    -h|--help) usage; return 0 ;;
    --) shift; break ;;
    -*) print -ru2 -- "$prog: unknown option: $1"; usage >&2; return 2 ;;
    *) break ;;
  esac
  shift
done

if (( $# > 1 )); then
  usage >&2
  return 2
fi
log=${1:-${ENHANCD_DIR:-$HOME/.enhancd}/enhancd.log}

if [[ ! -r $log ]]; then
  print -ru2 -- "$prog: cannot read $log"
  return 1
fi
if [[ $dry_run == false ]] && (( ! $+commands[zoxide] )); then
  print -ru2 -- "$prog: zoxide is not installed"
  return 1
fi

# Same default and separator as zoxide's _ZO_EXCLUDE_DIRS.
local -a excludes
excludes=("${(@s.:.)${_ZO_EXCLUDE_DIRS-$HOME}}")

# Walk the log from the newest line, keeping the first (newest) occurrence.
local -a lines dirs
local -A seen
local dir pattern missing=0 excluded=0
lines=("${(@f)$(<$log)}")
local -i i
for (( i = ${#lines}; i >= 1; i-- )); do
  dir=${lines[i]%/}
  [[ -z $dir ]] && dir=${lines[i]}  # "/" itself
  [[ $dir == /* ]] || continue
  (( ${+seen[$dir]} )) && continue
  seen[$dir]=1

  if [[ ! -d $dir ]]; then
    (( missing++ ))
    continue
  fi
  for pattern in $excludes; do
    if [[ -n $pattern && $dir == ${~pattern} ]]; then
      (( excluded++ ))
      continue 2
    fi
  done

  dirs+=("$dir")
  (( limit && ${#dirs} >= limit )) && break
done

if (( ! ${#dirs} )); then
  print -ru2 -- "$prog: nothing to import from $log"
  return 1
fi

zmodload -F zsh/stat b:zstat
local -a mtime
zstat -A mtime +mtime -- $log

# z's format: <path>|<rank>|<last access in epoch seconds>
local -i n=${#dirs}
local entries= rank
for (( i = 1; i <= n; i++ )); do
  printf -v rank '%.4f' $(( (n - i + 1.0) / n ))
  entries+="${dirs[i]}|$rank|${mtime[1]}"$'\n'
done

if [[ $dry_run == true ]]; then
  print -rn -- "$entries"
  return 0
fi

local tmp
tmp=$(mktemp "${TMPDIR:-/tmp}/enhanz-import.XXXXXX") || return 1
trap "command rm -f ${(q)tmp}" EXIT
print -rn -- "$entries" >| $tmp
# zoxide 0.10 replaced `import --from z <PATH>` with `import z`, which reads
# z's data file from _Z_DATA.
if [[ "$(zoxide import --help 2>&1)" == *--from* ]]; then
  zoxide import --from z --merge "$tmp" || return 1
else
  _Z_DATA=$tmp zoxide import z --merge || return 1
fi

print -ru2 -- "$prog: imported $n directories from $log" \
  "(skipped $missing missing, $excluded excluded)"
