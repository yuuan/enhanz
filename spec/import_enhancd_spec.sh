# shellcheck shell=zsh

Describe "tools/import-enhancd.zsh"
  setup() {
    TEST_DIR="$(mktemp -d)"
    export _ZO_DATA_DIR="$TEST_DIR/zoxide"
    export _ZO_EXCLUDE_DIRS="$TEST_DIR/excluded"
    mkdir -p "$_ZO_DATA_DIR" "$TEST_DIR/old" "$TEST_DIR/new" "$TEST_DIR/excluded"
    LOG="$TEST_DIR/enhancd.log"
    # Oldest first, as enhancd writes it
    printf '%s\n' "$TEST_DIR/old" "$TEST_DIR/gone" "$TEST_DIR/excluded" "$TEST_DIR/new/" >"$LOG"
  }
  cleanup() {
    rm -rf "$TEST_DIR"
  }
  Before "setup"
  After "cleanup"

  import() {
    zsh "$SHELLSPEC_PROJECT_ROOT/tools/import-enhancd.zsh" "$@"
  }
  zoxide_list() {
    zoxide query --list
  }

  It "prints existing directories newest first in z's format with --dry-run"
    When call import --dry-run "$LOG"
    The first line of output should start with "$TEST_DIR/new|1.0000|"
    The second line of output should start with "$TEST_DIR/old|0.5000|"
    The lines of output should equal 2
  End

  It "keeps only the newest N directories with --limit"
    When call import --dry-run --limit 1 "$LOG"
    The output should start with "$TEST_DIR/new|"
    The lines of output should equal 1
  End

  It "imports the directories into zoxide's database, newest ranked higher"
    When call import "$LOG"
    The error should include "imported 2 directories"
    The error should include "skipped 1 missing, 1 excluded"
    The result of function zoxide_list should equal "$TEST_DIR/new
$TEST_DIR/old"
  End

  It "merges into existing entries instead of replacing them"
    zoxide add "$TEST_DIR/old" "$TEST_DIR/old"
    When call import "$LOG"
    The error should include "imported 2 directories"
    The result of function zoxide_list should equal "$TEST_DIR/old
$TEST_DIR/new"
  End

  It "fails when the log cannot be read"
    When call import "$TEST_DIR/missing.log"
    The error should include "cannot read"
    The status should equal 1
  End

  It "rejects a non-numeric --limit"
    When call import --limit x "$LOG"
    The error should include "positive number"
    The status should equal 2
  End
End
