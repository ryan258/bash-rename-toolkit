#!/bin/bash

# Test suite for bash-rename-toolkit

# Use strict mode in tests too.
# Good tests should fail loudly when something strange happens.
set -euo pipefail

# Resolve script directory so tests work regardless of invocation path
# This lets the test file find the real scripts even if we run tests from somewhere else.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="$SCRIPT_DIR/../bin"

# Colors for output
# These color codes make PASS and FAIL easier to spot.
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test counters
# We keep score so the final summary can say how many checks passed.
TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0

# Create temporary test directory and isolate from user's real history
# mktemp -d makes a brand-new throwaway folder for this test run.
# A separate history root keeps every fixture away from the user's undo history.
TEST_DIR=$(mktemp -d)
HISTORY_ROOT=$(mktemp -d)
export BASH_RENAME_HISTORY_DIR="$HISTORY_ROOT/history"
# trap means "when this script exits, run this cleanup command."
trap 'rm -rf "$TEST_DIR" "$HISTORY_ROOT"' EXIT

echo "Running tests in: $TEST_DIR"
echo "---"

# Helper function to run tests
# A helper is a tiny reusable tool.
# This helper runs one command, checks its exit code, and records PASS or FAIL.
run_test() {
    local test_name="$1"
    local command="$2"
    local expected_exit_code="${3:-0}"

    TESTS_RUN=$((TESTS_RUN + 1))
    echo -n "Testing $test_name... "

    # Change to test directory
    # Each test starts from the same place so tests do not confuse each other.
    cd "$TEST_DIR"

    # Run the command (eval is required for glob expansion in test commands;
    # inputs are hardcoded test strings, not user-supplied)
    # set +e temporarily turns off "stop on error" so we can inspect the exit code ourselves.
    set +e
    output=$(eval "$command" 2>&1)
    exit_code=$?
    set -e

    if [[ $exit_code -eq $expected_exit_code ]]; then
        echo -e "${GREEN}PASS${NC}"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}FAIL${NC}"
        echo "  Expected exit code: $expected_exit_code"
        echo "  Actual exit code: $exit_code"
        echo "  Output: $output"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
}

# Helper to create test files
# Many tests need the same starter files, so we build them here.
create_test_files() {
    # Clean up leftover files from the last test case.
    rm -f "$TEST_DIR"/*
    touch "$TEST_DIR/file one.txt"
    touch "$TEST_DIR/file two.txt"
    touch "$TEST_DIR/image.jpg"
    touch "$TEST_DIR/document with spaces.pdf"
}

# Helper to assert a file exists
# Some tests care about more than exit codes.
# This helper checks whether a file is really there.
assert_file_exists() {
    local test_name="$1"
    local file_path="$2"
    TESTS_RUN=$((TESTS_RUN + 1))
    echo -n "Testing $test_name... "
    if [[ -e "$file_path" ]]; then
        echo -e "${GREEN}PASS${NC}"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}FAIL${NC}"
        echo "  Expected file to exist: $file_path"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
}

# Helper to assert a file does not exist
# This is the opposite check: it passes only when the file is gone.
assert_file_not_exists() {
    local test_name="$1"
    local file_path="$2"
    TESTS_RUN=$((TESTS_RUN + 1))
    echo -n "Testing $test_name... "
    if [[ ! -e "$file_path" ]]; then
        echo -e "${GREEN}PASS${NC}"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}FAIL${NC}"
        echo "  Expected file to be absent: $file_path"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
}

# Helper to assert a file contains expected content
# This checks that a file still holds the important text we expect.
assert_file_contains() {
    local test_name="$1"
    local file_path="$2"
    local expected="$3"
    TESTS_RUN=$((TESTS_RUN + 1))
    echo -n "Testing $test_name... "
    if [[ -f "$file_path" ]] && grep -qF "$expected" "$file_path"; then
        echo -e "${GREEN}PASS${NC}"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        echo -e "${RED}FAIL${NC}"
        echo "  Expected '$file_path' to contain: $expected"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
}

# Test 1: Dry run mode
# A dry run should describe the rename without changing files.
echo "Test Group: Dry Run Mode"
create_test_files
run_test "dry-run shows changes" "$BIN_DIR/rename-files.sh -n -p 's/ /_/g' *.txt" 0

# Test 2: Pattern application
# These tests make sure each rename rule works.
echo -e "\nTest Group: Pattern Application"
create_test_files
run_test "replace spaces with underscores" "$BIN_DIR/rename-files.sh -p 's/ /_/g' *.txt" 0

# Test 3: Prefix pattern
create_test_files
run_test "add prefix" "$BIN_DIR/rename-files.sh -p 'prefix:IMG_' *.jpg" 0

# Test 4: Suffix pattern
create_test_files
run_test "add suffix" "$BIN_DIR/rename-files.sh -p 'suffix:_backup' *.pdf" 0

# Test 5: Extension change
create_test_files
run_test "change extension" "$BIN_DIR/rename-files.sh -p 'ext:png' *.jpg" 0

# Test 6: Case conversion
create_test_files
run_test "lowercase conversion" "$BIN_DIR/rename-files.sh -p 'lower' *.txt" 0

# Test 7: Undo functionality
# First rename files, then make sure undo can put them back.
echo -e "\nTest Group: Undo Functionality"
create_test_files
$BIN_DIR/rename-files.sh -p 's/ /_/g' *.txt > /dev/null 2>&1
run_test "undo last operation" "$BIN_DIR/undo-rename.sh" 0

# Test 8: Help message
# Good tools explain themselves when asked.
echo -e "\nTest Group: Help and Usage"
run_test "help message" "$BIN_DIR/rename-files.sh --help" 0
run_test "undo help message" "$BIN_DIR/undo-rename.sh --help" 0

# Test 9: Error handling
# These commands are supposed to fail, and that is okay.
# We are checking that the tool says "no" when the input is wrong.
echo -e "\nTest Group: Error Handling"
run_test "no pattern provided" "$BIN_DIR/rename-files.sh *.txt" 1
run_test "no files provided" "$BIN_DIR/rename-files.sh -p 's/ /_/g'" 1
run_test "invalid pattern" "$BIN_DIR/rename-files.sh -p 'invalid' *.txt" 1

# Test 10: Pipe in filename survives history round-trip
# Weird-but-valid file names are a great way to catch bugs.
echo -e "\nTest Group: Special Characters"
cd "$TEST_DIR"
rm -f "$TEST_DIR"/*
touch "$TEST_DIR/a|b.txt"
set +e
$BIN_DIR/rename-files.sh -p 'prefix:new_' "a|b.txt" > /dev/null 2>&1
exit_code=$?
set -e
TESTS_RUN=$((TESTS_RUN + 1))
echo -n "Testing rename file with pipe in name... "
if [[ $exit_code -eq 0 ]]; then
    echo -e "${GREEN}PASS${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}FAIL${NC}"
    echo "  Exit code: $exit_code"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
assert_file_exists "pipe filename was renamed" "$TEST_DIR/new_a|b.txt"
set +e
$BIN_DIR/undo-rename.sh > /dev/null 2>&1
exit_code=$?
set -e
TESTS_RUN=$((TESTS_RUN + 1))
echo -n "Testing undo rename with pipe in name... "
if [[ $exit_code -eq 0 ]]; then
    echo -e "${GREEN}PASS${NC}"
    TESTS_PASSED=$((TESTS_PASSED + 1))
else
    echo -e "${RED}FAIL${NC}"
    echo "  Exit code: $exit_code"
    TESTS_FAILED=$((TESTS_FAILED + 1))
fi
assert_file_exists "pipe filename was restored" "$TEST_DIR/a|b.txt"

# Test 11: Undo refuses to clobber recreated files
# "Clobber" means "overwrite and destroy by accident."
# This test checks that undo protects new work the user made later.
echo -e "\nTest Group: Undo Safety"
cd "$TEST_DIR"
rm -f "$TEST_DIR"/*
echo "original" > "$TEST_DIR/myfile.txt"
$BIN_DIR/rename-files.sh -p 'prefix:renamed_' myfile.txt > /dev/null 2>&1
# Recreate the original file with different content
echo "important new data" > "$TEST_DIR/myfile.txt"
run_test "undo refuses to clobber recreated file" "$BIN_DIR/undo-rename.sh" 1
assert_file_contains "recreated file preserved after undo" "$TEST_DIR/myfile.txt" "important new data"

# Test 12: Undo with no history directory shows error
# With a brand-new HOME, there should be nothing to undo.
echo -e "\nTest Group: Undo Edge Cases"
SAVED_HISTORY_DIR="$BASH_RENAME_HISTORY_DIR"
EMPTY_HISTORY_ROOT=$(mktemp -d)
export BASH_RENAME_HISTORY_DIR="$EMPTY_HISTORY_ROOT/history"
run_test "undo with no history directory" "$BIN_DIR/undo-rename.sh" 1
rm -rf "$EMPTY_HISTORY_ROOT"
export BASH_RENAME_HISTORY_DIR="$SAVED_HISTORY_DIR"

# Test 13: Partial undo can be retried cleanly after resolving conflicts
# This checks a two-step story:
# 1. One file cannot be restored right away.
# 2. After the conflict is fixed, a second undo should finish the job.
echo -e "\nTest Group: Undo Retry"
SAVED_HISTORY_DIR="$BASH_RENAME_HISTORY_DIR"
RETRY_HOME=$(mktemp -d)
export BASH_RENAME_HISTORY_DIR="$RETRY_HOME/history"
cd "$TEST_DIR"
rm -f "$TEST_DIR"/*
echo "one" > "$TEST_DIR/one.txt"
echo "two" > "$TEST_DIR/two.txt"
"$BIN_DIR"/rename-files.sh -p 'prefix:x_' one.txt two.txt > /dev/null 2>&1
echo "replacement" > "$TEST_DIR/one.txt"
run_test "partial undo reports conflict" "$BIN_DIR/undo-rename.sh" 1
assert_file_exists "conflicting original remains after partial undo" "$TEST_DIR/one.txt"
assert_file_exists "second file restored during partial undo" "$TEST_DIR/two.txt"
assert_file_exists "conflicted renamed file remains pending" "$TEST_DIR/x_one.txt"
rm -f "$TEST_DIR/one.txt"
run_test "retry undo completes after conflict is cleared" "$BIN_DIR/undo-rename.sh" 0
assert_file_exists "first file restored after retry" "$TEST_DIR/one.txt"
assert_file_not_exists "pending renamed file removed after retry" "$TEST_DIR/x_one.txt"
rm -rf "$RETRY_HOME"
export BASH_RENAME_HISTORY_DIR="$SAVED_HISTORY_DIR"

# Test 14: Help and dry-run work with read-only HOME
# Even when the history folder cannot be created, read-only actions should still work.
echo -e "\nTest Group: Read-Only Home"
READONLY_HOME=$(mktemp -d)
chmod 555 "$READONLY_HOME"
export BASH_RENAME_HISTORY_DIR="$READONLY_HOME/history"
touch "$TEST_DIR/readonly.txt"
run_test "help works with read-only home" "$BIN_DIR/rename-files.sh --help" 0
run_test "dry-run works with read-only home" "$BIN_DIR/rename-files.sh -n -p 'prefix:x_' readonly.txt" 0
assert_file_exists "dry-run leaves file unchanged with read-only home" "$TEST_DIR/readonly.txt"
chmod 755 "$READONLY_HOME"
rm -rf "$READONLY_HOME"
export BASH_RENAME_HISTORY_DIR="$SAVED_HISTORY_DIR"

# Summary
# At the end, print the scoreboard.
echo -e "\n---"
echo "Tests run: $TESTS_RUN"
echo -e "${GREEN}Passed: $TESTS_PASSED${NC}"
if [[ $TESTS_FAILED -gt 0 ]]; then
    echo -e "${RED}Failed: $TESTS_FAILED${NC}"
    exit 1
else
    echo -e "${GREEN}All tests passed!${NC}"
    exit 0
fi
