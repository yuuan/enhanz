# shellcheck shell=zsh

# =========================================================================
# Unit tests (with mocks)
# =========================================================================

Describe "enhanz::list::zoxide"
  setup() {
    zoxide() {
      if [[ "$1" == "query" && "$2" == "--list" ]]; then
        printf '/projects/foo\n/projects/bar\n'
      fi
    }
  }
  Before "setup"

  It "outputs \$HOME as the first line"
    When call enhanz::list::zoxide
    The first line of output should equal "$HOME"
  End

  It "includes zoxide results after \$HOME"
    When call enhanz::list::zoxide
    The second line of output should equal "/projects/foo"
    The third line of output should equal "/projects/bar"
  End
End

Describe "enhanz::filter"
  It "runs ENHANZ_FILTER when there are multiple candidates"
    export ENHANZ_FILTER="tail -1"
    Data
      #|/projects/foo
      #|/projects/bar
    End
    When call enhanz::filter
    The output should equal "/projects/bar"
    The status should be success
  End

  It "returns a single candidate without running ENHANZ_FILTER"
    export ENHANZ_FILTER="echo filter-was-called"
    Data
      #|/projects/only
    End
    When call enhanz::filter
    The output should equal "/projects/only"
    The status should be success
  End

  It "reports 'no entry' and fails when there are no candidates"
    export ENHANZ_FILTER="echo filter-was-called"
    Data ""
    When call enhanz::filter
    The output should equal ""
    The error should equal "no entry"
    The status should be failure
  End

  It "outputs nothing and succeeds when the selection is empty"
    export ENHANZ_FILTER="false"  # no output, non-zero exit like fzf on Esc
    Data
      #|/projects/foo
      #|/projects/bar
    End
    When call enhanz::filter
    The output should equal ""
    The status should be success
  End
End

Describe "enhanz::cd dispatch"
  # Stubs for zoxide & filter used in most specs
  setup() {
    # Pretend to be an interactive terminal session with fzf available
    enhanz::cd::ready() { return 0; }
    zoxide() {
      if [[ "$1" == "query" && "$2" == "--list" ]]; then
        printf '/tmp/z1\n/tmp/z2\n'
      fi
    }
    export ENHANZ_FILTER=cat
  }
  Before "setup"

  Describe "with no arguments"
    It "calls enhanz::list::zoxide piped through enhanz::filter"
      # ENHANZ_FILTER="head -1" selects the first entry ($HOME)
      export ENHANZ_FILTER="head -1"
      When call enhanz::cd
      The variable PWD should equal "$HOME"
    End
  End

  Describe "with '-'"
    It "goes back to OLDPWD when the directory stack is empty"
      cd /usr; cd /tmp
      When call enhanz::cd -
      The variable PWD should equal "/usr"
    End

    It "selects from the directory stack when it is not empty"
      cd /usr; pushd -q /tmp; pushd -q /usr/local
      export ENHANZ_FILTER="sed -n 2p"  # stack: /tmp, /usr -> pick /usr
      When call enhanz::cd -
      The variable PWD should equal "/usr"
    End

    It "delegates to zi with ENHANZ_HYPHEN_MODE=zi"
      zi() { echo "zi-was-called"; }
      ENHANZ_HYPHEN_MODE=zi
      cd /usr; pushd -q /tmp
      When call enhanz::cd -
      The output should equal "zi-was-called"
      The variable PWD should equal "/tmp"
    End

    It "delegates to zi with ENHANZ_HYPHEN_MODE=zi even if the stack is empty"
      zi() { echo "zi-was-called"; }
      ENHANZ_HYPHEN_MODE=zi
      When call enhanz::cd -
      The output should equal "zi-was-called"
    End

    It "goes back to OLDPWD with ENHANZ_HYPHEN_MODE=builtin even if the stack is not empty"
      ENHANZ_HYPHEN_MODE=builtin
      cd /usr; pushd -q /tmp; pushd -q /usr/local  # stack: /tmp /usr
      cd /usr/local/bin                            # OLDPWD: /usr/local
      export ENHANZ_FILTER="false"  # cancel: stays if the selection is opened
      When call enhanz::cd -
      The variable PWD should equal "/usr/local"
    End

    It "warns about an unknown ENHANZ_HYPHEN_MODE and uses dirstack"
      ENHANZ_HYPHEN_MODE=typo
      cd /usr; pushd -q /tmp
      When call enhanz::cd -
      The error should include "unknown ENHANZ_HYPHEN_MODE 'typo'"
      The variable PWD should equal "/usr"
    End

    It "moves to a single stack entry without the filter"
      cd /usr; pushd -q /tmp
      export ENHANZ_FILTER="false"
      When call enhanz::cd -
      The variable PWD should equal "/usr"
    End
  End

  Describe "with '.'"
    It "lists subdirs of current dir via enhanz::list::subdirs"
      # Stub enhanz::list::subdirs to return a known dir
      enhanz::list::subdirs() { echo /tmp; }
      # Pick the first candidate, as if selected in fzf
      export ENHANZ_FILTER="head -1"
      When call enhanz::cd .
      The variable PWD should equal "/tmp"
    End
  End

  Describe "with '..'"
    It "lists ancestors via enhanz::list::parents"
      enhanz::list::parents() { echo /tmp/; }
      export ENHANZ_FILTER="head -1"
      When call enhanz::cd ..
      The variable PWD should equal "/tmp"
    End
  End

  Describe "with an existing directory"
    It "cds directly without filter"
      When call enhanz::cd /tmp
      The variable PWD should equal "/tmp"
    End
  End

  Describe "with builtin cd options or multiple arguments"
    zi() { echo "zi-was-called"; }

    It "passes -P to builtin cd"
      When call enhanz::cd -P /tmp
      The output should not include "zi-was-called"
      The variable PWD should equal "/tmp"
    End

    It "passes -- to builtin cd"
      When call enhanz::cd -- /usr
      The output should not include "zi-was-called"
      The variable PWD should equal "/usr"
    End

    It "passes a dir stack entry (+N) to builtin cd"
      cd /usr; pushd -q /tmp
      When call enhanz::cd +1
      The output should not include "zi-was-called"
      The variable PWD should equal "/usr"
    End

    It "supports zsh's two-argument form (cd old new)"
      mkdir -p /tmp/enhanz-a/x /tmp/enhanz-b/x
      cd /tmp/enhanz-a/x
      When call enhanz::cd enhanz-a enhanz-b
      The output should not include "zi-was-called"
      The variable PWD should equal "/tmp/enhanz-b/x"
    End

    It "still treats a lone '-' as enhanz's own argument"
      cd /usr; pushd -q /tmp; pushd -q /usr/local
      export ENHANZ_FILTER="false"  # cancel: stays if the selection is opened
      When call enhanz::cd -
      The variable PWD should equal "/usr/local"
    End
  End

  Describe "with a directory found via CDPATH"
    zi() { echo "zi-was-called"; }
    setup_cdpath() {
      CDPATH_DIR="$(mktemp -d)"
      mkdir -p "$CDPATH_DIR/enhanz-proj"
    }
    cleanup_cdpath() { rm -rf "$CDPATH_DIR"; }
    Before "setup_cdpath"
    After "cleanup_cdpath"

    It "moves there as builtin cd does, without calling zi"
      cd /usr
      CDPATH="$CDPATH_DIR"
      When call enhanz::cd enhanz-proj
      The output should not include "zi-was-called"
      The variable PWD should equal "$CDPATH_DIR/enhanz-proj"
    End
  End

  Describe "with a non-existing path"
    zi() { : ; }  # no-op stub
    It "delegates to zi"
      When call enhanz::cd nonexistent_xyz_path
      The status should be success
    End
  End

  Describe "without zoxide"
    # Hide the zoxide stub, what `zoxide init` defined (zi and the chpwd
    # hook) and any zoxide binary
    without_zoxide() {
      unfunction zoxide zi 2>/dev/null
      chpwd_functions=("${(@)chpwd_functions:#__zoxide_hook}")
      local PATH=/nonexistent-enhanz-bin
      "$@"
    }

    It "moves to \$HOME with no arguments, as builtin cd"
      export ENHANZ_FILTER="false"  # would cancel if it were called
      cd /tmp
      When call without_zoxide enhanz::cd
      The variable PWD should equal "$HOME"
      The error should equal ""
    End

    It "fails like builtin cd for a non-existing path"
      When call without_zoxide enhanz::cd nonexistent_xyz_path
      The error should include "nonexistent_xyz_path"
      The error should not include "command not found"
      The status should be failure
    End

    It "goes back to OLDPWD with '-' when ENHANZ_HYPHEN_MODE=zi"
      export ENHANZ_HYPHEN_MODE=zi
      cd /usr; cd /tmp
      When call without_zoxide enhanz::cd -
      The variable PWD should equal "/usr"
      The error should equal ""
    End
  End

  Describe "when filter returns empty"
    original_pwd="$PWD"

    It "does nothing and succeeds (as enhancd)"
      export ENHANZ_FILTER="true"  # produces no output
      When call enhanz::cd
      The status should be success
      The variable PWD should equal "$original_pwd"
    End

    It "succeeds even when the filter itself fails (e.g. fzf cancelled)"
      export ENHANZ_FILTER="false"  # no output, non-zero exit like fzf on Esc
      When call enhanz::cd
      The status should be success
      The variable PWD should equal "$original_pwd"
    End
  End
End

# =========================================================================
# Integration tests (real tools)
# =========================================================================

Describe "enhanz::list::subdirs (integration)"
  setup() {
    TEST_DIR="$(mktemp -d)"
    mkdir -p "$TEST_DIR/aaa" "$TEST_DIR/bbb/ccc" "$TEST_DIR/.hidden" "$TEST_DIR/ignored"
    git -C "$TEST_DIR" init -q
    echo "ignored/" > "$TEST_DIR/.gitignore"
  }
  cleanup() {
    rm -rf "$TEST_DIR"
  }
  Before "setup"
  After "cleanup"

  It "outputs the base directory itself as the first line"
    When call enhanz::list::subdirs "$TEST_DIR"
    The first line of output should equal "${TEST_DIR}/"
  End

  It "formats every candidate with a trailing slash"
    lines_without_slash() { enhanz::list::subdirs "$TEST_DIR" | grep -v '/$'; }
    When call lines_without_slash
    The output should equal ""
    The status should be failure  # grep finds no such line
  End

  It "does not double the slash for the root directory"
    export ENHANZ_FD_MAX_DEPTH=0
    When call enhanz::list::subdirs /
    The first line of output should equal "/"
  End

  It "resolves a relative base to its absolute path"
    cd "$TEST_DIR/bbb/ccc"
    When call enhanz::list::subdirs ..
    The first line of output should equal "${TEST_DIR}/bbb/"
    The output should include "${TEST_DIR}/bbb/ccc"
  End

  It "lists subdirectories using fd"
    When call enhanz::list::subdirs "$TEST_DIR"
    The output should include "${TEST_DIR}/aaa"
    The output should include "${TEST_DIR}/bbb"
  End

  It "outputs absolute paths"
    When call enhanz::list::subdirs "$TEST_DIR"
    The first line of output should start with "/"
  End

  It "skips dot, .gitignore'd and .git directories by default"
    When call enhanz::list::subdirs "$TEST_DIR"
    The output should not include "${TEST_DIR}/.hidden/"
    The output should not include "${TEST_DIR}/ignored/"
    The output should not include "${TEST_DIR}/.git/"
  End

  It "lists dot directories when ENHANZ_EXCLUDE has no 'dot'"
    export ENHANZ_EXCLUDE="gitignore git"
    When call enhanz::list::subdirs "$TEST_DIR"
    The output should include "${TEST_DIR}/.hidden/"
    The output should not include "${TEST_DIR}/ignored/"
    The output should not include "${TEST_DIR}/.git/"
  End

  It "lists .gitignore'd directories when ENHANZ_EXCLUDE has no 'gitignore'"
    export ENHANZ_EXCLUDE="dot git"
    When call enhanz::list::subdirs "$TEST_DIR"
    The output should include "${TEST_DIR}/ignored/"
    The output should not include "${TEST_DIR}/.hidden/"
  End

  It "lists everything when ENHANZ_EXCLUDE is empty"
    export ENHANZ_EXCLUDE=""
    When call enhanz::list::subdirs "$TEST_DIR"
    The output should include "${TEST_DIR}/.hidden/"
    The output should include "${TEST_DIR}/ignored/"
    The output should include "${TEST_DIR}/.git/"
  End

  It "accepts commas as separators in ENHANZ_EXCLUDE"
    export ENHANZ_EXCLUDE="gitignore,git"
    When call enhanz::list::subdirs "$TEST_DIR"
    The output should include "${TEST_DIR}/.hidden/"
    The output should not include "${TEST_DIR}/.git/"
  End

  It "warns about an unknown value in ENHANZ_EXCLUDE"
    export ENHANZ_EXCLUDE="dot hiddn"
    When call enhanz::list::subdirs "$TEST_DIR"
    The output should include "${TEST_DIR}/aaa/"
    The error should include "unknown ENHANZ_EXCLUDE value 'hiddn'"
  End

  It "respects ENHANZ_FD_MAX_DEPTH"
    export ENHANZ_FD_MAX_DEPTH=1
    When call enhanz::list::subdirs "$TEST_DIR"
    The output should include "${TEST_DIR}/aaa"
    The output should include "${TEST_DIR}/bbb"
    The output should not include "${TEST_DIR}/bbb/ccc"
  End
End

Describe "enhanz::list::subdirs without fd (integration)"
  setup() {
    TEST_DIR="$(mktemp -d)"
    mkdir -p "$TEST_DIR/aaa" "$TEST_DIR/bbb/ccc" "$TEST_DIR/.hidden" "$TEST_DIR/.git"
    BIN_DIR="$(mktemp -d)"
  }
  cleanup() {
    rm -rf "$TEST_DIR" "$BIN_DIR"
  }
  Before "setup"
  After "cleanup"

  # Run enhanz::list::subdirs with only the commands in BIN_DIR on PATH
  list_with_bin() { local PATH="$BIN_DIR"; enhanz::list::subdirs "$TEST_DIR"; }

  It "uses fdfind (the Debian/Ubuntu name of fd)"
    ln -s "$(command -v fd)" "$BIN_DIR/fdfind"
    When call list_with_bin
    The first line of output should equal "${TEST_DIR}/"
    The output should include "${TEST_DIR}/aaa/"
    The output should include "${TEST_DIR}/bbb/"
    The output should not include "${TEST_DIR}/bbb/ccc"
  End

  It "falls back to find, skipping hidden directories as fd does"
    ln -s "$(command -v find)" "$BIN_DIR/find"
    When call list_with_bin
    The first line of output should equal "${TEST_DIR}/"
    The output should include "${TEST_DIR}/aaa/"
    The output should include "${TEST_DIR}/bbb/"
    The output should not include "${TEST_DIR}/bbb/ccc"
    The output should not include ".hidden"
  End

  It "lists dot directories but .git with find and ENHANZ_EXCLUDE='gitignore git'"
    ln -s "$(command -v find)" "$BIN_DIR/find"
    export ENHANZ_EXCLUDE="gitignore git"
    When call list_with_bin
    The output should include "${TEST_DIR}/.hidden/"
    The output should include "${TEST_DIR}/aaa/"
    The output should not include "${TEST_DIR}/.git/"
  End

  It "lists everything with find when ENHANZ_EXCLUDE is empty"
    ln -s "$(command -v find)" "$BIN_DIR/find"
    export ENHANZ_EXCLUDE=""
    When call list_with_bin
    The output should include "${TEST_DIR}/.hidden/"
    The output should include "${TEST_DIR}/.git/"
  End

  It "applies ENHANZ_EXCLUDE to fdfind as well"
    ln -s "$(command -v fd)" "$BIN_DIR/fdfind"
    export ENHANZ_EXCLUDE="gitignore git"
    When call list_with_bin
    The output should include "${TEST_DIR}/.hidden/"
    The output should not include "${TEST_DIR}/.git/"
  End

  It "respects ENHANZ_FD_MAX_DEPTH with find"
    ln -s "$(command -v find)" "$BIN_DIR/find"
    export ENHANZ_FD_MAX_DEPTH=2
    When call list_with_bin
    The output should include "${TEST_DIR}/bbb/ccc/"
  End

  It "lists only the base directory when no command is found"
    When call list_with_bin
    The output should equal "${TEST_DIR}/"
  End
End

Describe "enhanz::list::parents"
  It "lists ancestors nearest first, ending with /"
    cd /usr/local/bin
    When call enhanz::list::parents
    The line 1 of output should equal "/usr/local/"
    The line 2 of output should equal "/usr/"
    The line 3 of output should equal "/"
    The lines of output should equal 3
  End

  It "uses the logical PWD rather than the resolved symlink target"
    TEST_DIR="$(mktemp -d)"
    mkdir -p "$TEST_DIR/real/sub"
    ln -s "$TEST_DIR/real/sub" "$TEST_DIR/link"
    cd "$TEST_DIR/link"
    When call enhanz::list::parents
    The first line of output should equal "${TEST_DIR}/"
  End

  It "outputs nothing at the root directory"
    cd /
    When call enhanz::list::parents
    The output should equal ""
  End
End

Describe "enhanz::cd .. (integration)"
  ready() { enhanz::cd::ready() { return 0; }; }
  Before "ready"

  It "moves to the selected ancestor"
    cd /usr/local/bin
    export ENHANZ_FILTER="sed -n 2p"  # pick /usr/
    When call enhanz::cd ..
    The variable PWD should equal "/usr"
  End

  It "moves to the only ancestor without running the filter"
    cd /usr
    export ENHANZ_FILTER="false"  # would cancel if it were called
    When call enhanz::cd ..
    The variable PWD should equal "/"
  End

  It "reports 'no entry' and fails at the root directory"
    cd /
    When call enhanz::cd ..
    The error should equal "no entry"
    The status should be failure
    The variable PWD should equal "/"
  End
End

Describe "enhanz::list::dirstack"
  It "lists the stack most recent first, without \$PWD and duplicates"
    cd /usr; pushd -q /tmp; pushd -q /usr; pushd -q /usr/local; pushd -q /usr
    # PWD=/usr, dirstack=(/usr/local /usr /tmp /usr)
    When call enhanz::list::dirstack
    The line 1 of output should equal "/usr/local"
    The line 2 of output should equal "/tmp"
    The lines of output should equal 2
  End

  It "outputs nothing when the stack is empty"
    When call enhanz::list::dirstack
    The output should equal ""
    The status should be success
  End
End

Describe "enhanz::list::zoxide (integration)"
  setup() {
    TEST_DIR="$(mktemp -d)"
    export _ZO_DATA_DIR="$TEST_DIR/zoxide"
    mkdir -p "$_ZO_DATA_DIR" "$TEST_DIR/one" "$TEST_DIR/two"
    zoxide add "$TEST_DIR/one" "$TEST_DIR/two"
  }
  cleanup() {
    rm -rf "$TEST_DIR"
  }
  Before "setup"
  After "cleanup"

  It "lists zoxide entries"
    When call enhanz::list::zoxide
    The output should include "$TEST_DIR/one"
    The output should include "$TEST_DIR/two"
  End

  It "excludes the current directory"
    cd "$TEST_DIR/one"
    When call enhanz::list::zoxide
    The output should not include "$TEST_DIR/one"
    The output should include "$TEST_DIR/two"
  End
End

Describe "enhanz::cd + real directory (integration)"
  setup() {
    TEST_DIR="$(mktemp -d)"
  }
  cleanup() {
    rm -rf "$TEST_DIR"
  }
  Before "setup"
  After "cleanup"

  It "changes PWD to the specified directory"
    When call enhanz::cd "$TEST_DIR"
    The variable PWD should equal "$TEST_DIR"
  End
End

Describe "enhanz::filter::command"
  # Split the resolved filter into words, as eval would
  resolved_words() { enhanz::filter::command; eval "words=( $REPLY )"; print -rl -- "${words[@]}"; }

  It "replaces {preview} in a user-defined ENHANZ_FILTER"
    ENHANZ_FILTER="fzf --preview {preview} --height 40%"
    ENHANZ_PREVIEW="cat {}"
    When call resolved_words
    The line 1 of output should equal "fzf"
    The line 2 of output should equal "--preview"
    The line 3 of output should equal "cat {}"
    The line 4 of output should equal "--height"
  End

  It "keeps quotes and backslashes in ENHANZ_PREVIEW intact"
    ENHANZ_FILTER="fzf --preview {preview}"
    ENHANZ_PREVIEW=$'echo "it\'s" \\t {}'
    When call resolved_words
    The line 3 of output should equal "$ENHANZ_PREVIEW"
  End

  It "uses ENHANZ_PREVIEW changed after sourcing"
    ENHANZ_PREVIEW="tree {}"
    When call resolved_words
    The line 3 of output should equal "tree {}"
  End

  It "adds ~ expansion for ENHANZ_USE_ABBREV=true in a user-defined ENHANZ_FILTER"
    ENHANZ_FILTER="fzf --preview {preview}"
    ENHANZ_PREVIEW="ls {}"
    ENHANZ_USE_ABBREV=true
    When call resolved_words
    The line 3 of output should start with "p={}; "
    The line 3 of output should end with 'ls "$p"'
  End

  It "leaves ENHANZ_FILTER without {preview} as is"
    ENHANZ_FILTER="fzf --height 40%"
    When call enhanz::filter::command
    The variable REPLY should equal "fzf --height 40%"
  End

  It "is what enhanz::filter runs"
    ENHANZ_FILTER='print -r -- {preview} >&2; head -1'
    ENHANZ_PREVIEW="cat {}"
    When call eval 'printf "%s\n" /usr /tmp | enhanz::filter'
    The output should equal "/usr"
    The error should equal "cat {}"
  End
End

Describe "default preview (integration)"
  setup() {
    TEST_DIR="$(mktemp -d)"
    # A PATH that has ls but no eza
    NO_EZA_PATH="$TEST_DIR/bin"
    mkdir -p "$NO_EZA_PATH" "$TEST_DIR/target"
    touch "$TEST_DIR/target/hello.txt"
    ln -s "$(command -v ls)" "$NO_EZA_PATH/ls"
  }
  cleanup() {
    rm -rf "$TEST_DIR"
  }
  Before "setup"
  After "cleanup"

  # Source init.sh in a clean zsh with the given PATH, then run a snippet.
  # Usage: load_and_run <PATH> <snippet> [ENHANZ_PREVIEW]
  load_and_run() {
    env -u ENHANZ_FILTER -u ENHANZ_PREVIEW \
      ${3:+ENHANZ_PREVIEW="$3"} PATH="$1" TARGET="$TEST_DIR/target" \
      "$(command -v zsh)" -fc 'source "$0"; eval "$1"' \
      "$SHELLSPEC_PROJECT_ROOT/init.sh" "$2"
  }

  It "uses eza when it is available"
    When call load_and_run "$PATH" 'print -r -- $ENHANZ_PREVIEW'
    The output should start with "eza "
  End

  It "falls back to ls when eza is not available"
    When call load_and_run "$NO_EZA_PATH" 'print -r -- $ENHANZ_PREVIEW'
    The output should start with "ls -alF"
  End

  It "produces a preview command that actually runs without eza"
    When call load_and_run "$NO_EZA_PATH" 'eval "${ENHANZ_PREVIEW//\{\}/${(q)TARGET}}"'
    The output should include "hello.txt"
    The status should be success
  End

  It "puts {preview} in the default ENHANZ_FILTER"
    When call load_and_run "$NO_EZA_PATH" 'print -r -- $ENHANZ_FILTER'
    The output should start with "fzf-tmux --preview {preview} "
  End

  It "passes the preview to fzf as a single --preview argument"
    When call load_and_run "$NO_EZA_PATH" 'enhanz::filter::command; eval "args=( $REPLY )"; [[ $args[2] == --preview && $args[3] == $ENHANZ_PREVIEW ]]'
    The status should be success
  End

  # Like fzf: replace {} with the single-quoted candidate, run with sh
  run_preview() {  # $1: preview command, $2: candidate
    local quoted="'$2'"
    sh -c "${1//\{\}/$quoted}"
  }

  It "expands ~ in the default preview when ENHANZ_USE_ABBREV=true (set after sourcing)"
    export HOME="$TEST_DIR"
    preview="$(load_and_run "$NO_EZA_PATH" 'ENHANZ_USE_ABBREV=true; enhanz::filter::command; eval "args=( $REPLY )"; print -r -- $args[3]')"
    When call run_preview "$preview" '~/target'
    The output should include "hello.txt"
    The status should be success
  End

  It "keeps the default preview unchanged when ENHANZ_USE_ABBREV is not set"
    When call load_and_run "$NO_EZA_PATH" 'enhanz::filter::command; eval "args=( $REPLY )"; [[ $args[3] == $ENHANZ_PREVIEW ]]'
    The status should be success
  End

  It "respects a user-defined ENHANZ_PREVIEW"
    When call load_and_run "$PATH" 'print -r -- $ENHANZ_PREVIEW' 'cat {}'
    The output should equal "cat {}"
  End
End

# =========================================================================
# Custom arguments (ENHANZ_ARG_*)
# =========================================================================

Describe "enhanz::cd::mode"
  Parameters
    "-"         hyphen
    "."         single_dot
    ".."        double_dot
    "~"         home
    "$HOME"     home
    "..."       ""
    "/tmp"      ""
    ""          ""
  End

  It "maps '$1' to mode '$2' with the default arguments"
    When call enhanz::cd::mode "$1"
    The variable REPLY should equal "$2"
  End
End

Describe "enhanz::cd with custom arguments"
  setup() {
    enhanz::cd::ready() { return 0; }
    zi() { echo "zi-was-called"; }
    cd /usr/local/bin
  }
  Before "setup"

  It "opens the ancestor selection with ENHANZ_ARG_DOUBLE_DOT"
    ENHANZ_ARG_DOUBLE_DOT="..."
    export ENHANZ_FILTER="sed -n 2p"  # pick /usr/
    When call enhanz::cd ...
    The variable PWD should equal "/usr"
  End

  It "lets '..' act as plain cd when ENHANZ_ARG_DOUBLE_DOT is changed"
    ENHANZ_ARG_DOUBLE_DOT="..."
    export ENHANZ_FILTER="false"  # would cancel if it were called
    When call enhanz::cd ..
    The variable PWD should equal "/usr/local"
  End

  It "lets '..' act as plain cd when ENHANZ_ARG_DOUBLE_DOT is empty"
    ENHANZ_ARG_DOUBLE_DOT=""
    export ENHANZ_FILTER="false"
    When call enhanz::cd ..
    The variable PWD should equal "/usr/local"
  End

  It "lets '.' act as plain cd when ENHANZ_ARG_SINGLE_DOT is empty"
    ENHANZ_ARG_SINGLE_DOT=""
    export ENHANZ_FILTER="head -1"  # would pick the first subdir... if called
    When call enhanz::cd .
    The variable PWD should equal "/usr/local/bin"
  End

  It "selects from the directory stack with ENHANZ_ARG_HYPHEN"
    ENHANZ_ARG_HYPHEN=","
    pushd -q /tmp
    When call enhanz::cd ,
    The variable PWD should equal "/usr/local/bin"
  End

  It "lets '-' go back to OLDPWD when ENHANZ_ARG_HYPHEN is changed"
    ENHANZ_ARG_HYPHEN=","
    pushd -q /usr  # stack: /usr/local/bin
    cd /tmp        # OLDPWD: /usr
    When call enhanz::cd -
    The variable PWD should equal "/usr"
  End

  It "opens the home selection with ENHANZ_ARG_HOME"
    ENHANZ_ARG_HOME="@"
    export ENHANZ_FILTER="head -1"  # pick $HOME itself
    When call enhanz::cd @
    The variable PWD should equal "$HOME"
  End

  It "matches the ~-expanded form of ENHANZ_ARG_HOME"
    HOME="$(mktemp -d)"
    mkdir -p "$HOME/only"
    ENHANZ_ARG_HOME="~"
    export ENHANZ_FILTER="sed -n 2p"  # pick $HOME/only/ from the selection
    When call enhanz::cd "$HOME"
    The variable PWD should equal "$HOME/only"
  End

  It "lets \$HOME act as plain cd when ENHANZ_ARG_HOME is empty"
    ENHANZ_ARG_HOME=""
    export ENHANZ_FILTER="false"
    When call enhanz::cd "$HOME"
    The variable PWD should equal "$HOME"
  End
End

Describe "enhanz::cd with custom arguments (non-interactive)"
  It "reads ENHANZ_ARG_DOUBLE_DOT as '..'"
    ENHANZ_ARG_DOUBLE_DOT="..."
    cd /usr/local/bin
    When call enhanz::cd ...
    The variable PWD should equal "/usr/local"
  End

  It "goes back to OLDPWD with ENHANZ_HYPHEN_MODE=zi"
    zi() { echo "zi-was-called"; }
    ENHANZ_HYPHEN_MODE=zi
    cd /usr; cd /tmp
    When call enhanz::cd -
    The output should not include "zi-was-called"
    The variable PWD should equal "/usr"
  End

  It "reads ENHANZ_ARG_HOME as \$HOME"
    ENHANZ_ARG_HOME="@"
    cd /tmp
    When call enhanz::cd @
    The variable PWD should equal "$HOME"
  End
End

# =========================================================================
# ENHANZ_USE_ABBREV
# =========================================================================

Describe "enhanz::abbrev"
  It "replaces a leading \$HOME with ~ only on a path boundary"
    When call enhanz::abbrev "$HOME" "$HOME/src" "${HOME}2/src" "/usr$HOME"
    The line 1 of output should equal "~"
    The line 2 of output should equal "~/src"
    The line 3 of output should equal "${HOME}2/src"
    The line 4 of output should equal "/usr$HOME"
  End
End

Describe "enhanz::filter with ENHANZ_USE_ABBREV"
  candidates() { printf '%s\n' "$HOME" "$HOME/src" "/usr"; }

  It "shows \$HOME as ~ to the filter"
    ENHANZ_USE_ABBREV=true
    export ENHANZ_FILTER="cat >&2"  # show what the filter received
    When call eval 'candidates | enhanz::filter'
    The line 1 of error should equal "~"
    The line 2 of error should equal "~/src"
    The line 3 of error should equal "/usr"
  End

  It "returns the selected path with ~ expanded back"
    ENHANZ_USE_ABBREV=true
    export ENHANZ_FILTER="sed -n 2p"
    When call eval 'candidates | enhanz::filter'
    The output should equal "$HOME/src"
  End

  It "returns ~ itself expanded back"
    ENHANZ_USE_ABBREV=true
    export ENHANZ_FILTER="head -1"
    When call eval 'candidates | enhanz::filter'
    The output should equal "$HOME"
  End

  It "keeps full paths when disabled (default)"
    export ENHANZ_FILTER="cat >&2"
    When call eval 'candidates | enhanz::filter'
    The line 2 of error should equal "$HOME/src"
  End
End

# =========================================================================
# Candidates from stdin (e.g. ghq list -p | cd)
# =========================================================================

Describe "enhanz::cd with candidates piped into stdin"
  setup() {
    enhanz::cd::ready() { return 0; }
    enhanz::cd::ready::stdin() { return 0; }
    cd /usr/local/bin
  }
  Before "setup"

  # zsh runs the last element of a pipeline in the current shell,
  # so the cd is visible in $PWD afterwards
  pipe_into_cd() {
    printf '%s\n' "$@" | enhanz::cd
    print -r -- "PWD=$PWD"
  }

  It "selects from the piped candidates"
    export ENHANZ_FILTER="sed -n 2p"
    When call pipe_into_cd /usr /tmp
    The output should equal "PWD=/tmp"
  End

  It "moves to a single piped candidate without the filter"
    export ENHANZ_FILTER="false"
    When call pipe_into_cd /usr
    The output should equal "PWD=/usr"
  End

  It "does nothing and succeeds when the selection is cancelled"
    export ENHANZ_FILTER="false"
    When call pipe_into_cd /usr /tmp
    The output should equal "PWD=/usr/local/bin"
    The status should be success
  End

  It "ignores stdin when an argument is given"
    export ENHANZ_FILTER="false"
    pipe_with_arg() { echo /tmp | enhanz::cd /usr; print -r -- "PWD=$PWD"; }
    When call pipe_with_arg
    The output should equal "PWD=/usr"
  End

  It "acts as plain cd (to \$HOME) when it cannot interact"
    enhanz::cd::ready() { return 1; }
    enhanz::cd::ready::stdin() { return 1; }
    When call pipe_into_cd /usr /tmp
    The output should equal "PWD=$HOME"
  End
End

# =========================================================================
# Plain cd fallback (non-interactive / no filter)
# =========================================================================

Describe "enhanz::filter::available"
  It "succeeds when the filter command exists"
    export ENHANZ_FILTER="cat -n"
    When call enhanz::filter::available
    The status should be success
  End

  It "fails when the filter command does not exist"
    export ENHANZ_FILTER="no-such-filter-xyz --height 35%"
    When call enhanz::filter::available
    The status should be failure
  End

  It "fails when ENHANZ_FILTER is empty"
    export ENHANZ_FILTER=""
    When call enhanz::filter::available
    The status should be failure
  End
End

Describe "enhanz with non-default zsh options"
  setup() {
    enhanz::cd::ready() { return 0; }
    zi() { echo "zi-was-called"; }
  }
  Before "setup"

  It "finds the filter command under KSH_ARRAYS"
    export ENHANZ_FILTER="cat -n"
    check() { setopt ksh_arrays; enhanz::filter::available; }
    When call check
    The status should be success
  End

  It "selects with the filter under KSH_ARRAYS"
    export ENHANZ_FILTER="sed -n 2p"
    check() { setopt ksh_arrays; cd /usr/local/bin; enhanz::cd ..; }
    When call check
    The variable PWD should equal "/usr"
  End

  It "picks a single candidate without the filter under KSH_ARRAYS"
    export ENHANZ_FILTER="false"  # would cancel if it were called
    check() { setopt ksh_arrays; cd /usr; pushd -q /tmp; enhanz::cd -; }
    When call check
    The variable PWD should equal "/usr"
  End

  It "passes a dir stack entry (+N) to builtin cd under SH_GLOB"
    check() { setopt sh_glob; cd /usr; pushd -q /tmp; enhanz::cd +1; }
    When call check
    The output should not include "zi-was-called"
    The variable PWD should equal "/usr"
  End

  It "keeps the user's cd options such as AUTO_PUSHD"
    check() {
      setopt auto_pushd ksh_arrays
      dirs -c; cd /usr; enhanz::cd /tmp
      print -r -- "stack=${(j: :)dirstack};"
    }
    When call check
    The output should include "stack=/usr;"
  End
End

Describe "enhanz::cd::ready"
  It "fails in a non-interactive shell (like this test runner)"
    export ENHANZ_FILTER=cat
    When call enhanz::cd::ready
    The status should be failure
  End
End

Describe "enhanz::cd as plain cd (non-interactive)"
  setup() {
    export ENHANZ_FILTER="false"  # would cancel if it were called
    zi() { echo "zi-was-called"; }
  }
  Before "setup"

  It "moves to \$HOME with no arguments"
    cd /tmp
    When call enhanz::cd
    The variable PWD should equal "$HOME"
  End

  It "moves to the parent with '..'"
    cd /usr/local/bin
    When call enhanz::cd ..
    The variable PWD should equal "/usr/local"
  End

  It "stays with '.'"
    cd /usr/local
    When call enhanz::cd .
    The variable PWD should equal "/usr/local"
  End

  It "goes back to OLDPWD with '-'"
    cd /usr/local
    cd /tmp
    When call enhanz::cd -
    The variable PWD should equal "/usr/local"
  End

  It "fails like cd for a non-existing path instead of calling zi"
    When call enhanz::cd nonexistent_xyz_path
    The output should not include "zi-was-called"
    The error should include "nonexistent_xyz_path"
    The status should be failure
  End
End

Describe "enhanz::cd in a terminal (integration, via script(1))"
  # Run a snippet in an interactive zsh attached to a pseudo terminal
  run_in_tty() {
    script -qec "zsh -fic ${(qq)1}" /dev/null
  }
  init="source ${(qq)SHELLSPEC_PROJECT_ROOT}/init.sh; ENHANZ_FILTER='sed -n 2p'; cd /usr/local/bin"

  It "uses the filter in an interactive terminal session"
    When call run_in_tty "$init; enhanz::cd ..; print -r -- \"PWD=\$PWD;\""
    The output should include "PWD=/usr;"
  End

  It "acts as plain cd when stdout is captured"
    When call run_in_tty "$init; print -r -- \"PWD=\$(enhanz::cd ..; pwd);\""
    The output should include "PWD=/usr/local;"
  End

  It "selects from piped candidates in an interactive terminal session"
    When call run_in_tty "$init; printf '%s\\n' /usr /tmp | enhanz::cd; print -r -- \"PWD=\$PWD;\""
    The output should include "PWD=/tmp;"
  End

  It "selects a recent directory with '-' under AUTO_PUSHD"
    When call run_in_tty "$init; setopt auto_pushd; cd /usr; cd /tmp; cd /usr/local; enhanz::cd -; print -r -- \"PWD=\$PWD;\""
    # stack (most recent first): /tmp, /usr, /usr/local/bin -> 2nd is /usr
    The output should include "PWD=/usr;"
  End

  It "acts as plain cd when the filter command is missing"
    When call run_in_tty "$init; ENHANZ_FILTER=no-such-filter-xyz; enhanz::cd ..; print -r -- \"PWD=\$PWD;\""
    The output should include "PWD=/usr/local;"
  End
End
