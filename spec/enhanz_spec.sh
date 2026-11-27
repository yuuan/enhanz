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
  It "passes stdin through when ENHANZ_FILTER=cat"
    export ENHANZ_FILTER=cat
    Data
      #|/projects/foo
      #|/projects/bar
    End
    When call enhanz::filter
    The first line of output should equal "/projects/foo"
    The second line of output should equal "/projects/bar"
  End
End

Describe "enhanz::cd dispatch"
  # Stubs for zoxide & filter used in most specs
  setup() {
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
    zi() { builtin cd "$HOME"; }
    It "delegates to zi"
      When call enhanz::cd -
      The variable PWD should equal "$HOME"
    End
  End

  Describe "with '.'"
    It "lists subdirs of current dir via enhanz::list::subdirs"
      # Stub enhanz::list::subdirs to return a known dir
      enhanz::list::subdirs() { echo /tmp; }
      export ENHANZ_FILTER=cat
      # filter=cat returns all lines; cd takes last non-empty? No — cd gets the full output.
      # Actually enhanz::cd does: dest="$(... | enhanz::filter)" then cd "$dest"
      # With multiple lines, cd would fail. Use head -1 filter.
      export ENHANZ_FILTER="head -1"
      When call enhanz::cd .
      The variable PWD should equal "/tmp"
    End
  End

  Describe "with '..'"
    It "lists subdirs of parent dir via enhanz::list::subdirs"
      enhanz::list::subdirs() { echo /tmp; }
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

  Describe "with a non-existing path"
    zi() { : ; }  # no-op stub
    It "delegates to zi"
      When call enhanz::cd nonexistent_xyz_path
      The status should be success
    End
  End

  Describe "when filter returns empty"
    It "does nothing (no-op)"
      export ENHANZ_FILTER="true"  # produces no output
      original_pwd="$PWD"
      When call enhanz::cd
      The status should be failure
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
    mkdir -p "$TEST_DIR/aaa" "$TEST_DIR/bbb/ccc"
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

  It "respects ENHANZ_FD_MAX_DEPTH"
    export ENHANZ_FD_MAX_DEPTH=1
    When call enhanz::list::subdirs "$TEST_DIR"
    The output should include "${TEST_DIR}/aaa"
    The output should include "${TEST_DIR}/bbb"
    The output should not include "${TEST_DIR}/bbb/ccc"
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
