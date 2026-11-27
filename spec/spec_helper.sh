# shellcheck shell=zsh

# Initialize zoxide so that `zoxide query`, `zi`, etc. are available
eval "$(zoxide init zsh)"

# Load the enhanz functions
source "${SHELLSPEC_PROJECT_ROOT}/init.sh"
