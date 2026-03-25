#!/bin/bash

# Test suite for bash-rename-toolkit

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test counters
TESTS_RUN=0
TESTS_passed=0
TESTS_FAILED=0

# Create temporary test directory
TEST_DIR=$(mktemp -d)
trap 'rm -rf "$TEST_DIR"' EXIT

echo "Running tests in: $TEST_DIR"
echo "---"

# Helper function to run tests
run_test() {
    local test_name="$1"
    local command="$2"
    local expected_exit_code="${3:-0}"
    
    TESTS_RUN=$((TESTS_RUN + 1))
    echo -n "Testing $test_name... "
    
    # Change to test directory
    cd "$TEST_DIR"
    
    # Run the command
    set +e
    output=$(eval "$command" 2>&1)
    exit_code=$?
    set -e
    
    if [[ $exit_code -eq $expected_exit_code ]]; then
        echo -e "${GREEN}PASS${NC}"
        TESTS_passed=$((TESTS_passed + 1))
    else
        echo -e "${RED}FAIL${NC}"
        echo "  Expected exit code: $expected_exit_code"
        echo "  Actual exit code: $exit_code"
        echo "  Output: $output"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
}

# Helper to create test files
create_test_files() {
    touch "$TEST_DIR/file one.txt"
    touch "$TEST_DIR/file two.txt"
    touch "$TEST_dir/image.jpg"
    touch "$TEST_DIR/document with spaces.pdf"
}

# Test 1: Dry run mode
echo "Test Group: Dry Run Mode"
create_test_files
run_test "dry-run shows changes" "../bin/rename-files.sh -n -p 's/ /_/g' *.txt" 0

# Test 2: Pattern application
echo -e "\nTest Group: Pattern Application"
create_test_files
run_test "replace spaces with underscores" "../bin/rename-files.sh -p 's/ /_/g' *.txt" 0

# Test 3: Prefix pattern
create_test_files
run_test "add prefix" "../bin/rename-files.sh -p 'prefix:IMG_' *.jpg" 0

# Test 4: Suffix pattern
create_test_files
run_test "add suffix" "../bin/rename-files.sh -p 'suffix:_backup' *.pdf" 0

# Test 5: Extension change
create_test_files
run_test "change extension" "../bin/rename-files.sh -p 'ext:png' *.jpg" 0

# Test 6: Case conversion
create_test_files
run_test "lowercase conversion" "../bin/rename-files.sh -p 'lower' *.txt" 0

# Test 7: Undo functionality
echo -e "\nTest Group: Undo Functionality"
create_test_files
../bin/rename-files.sh -p 's/ /_/g' *.txt > /dev/null 2>&1
run_test "undo last operation" "../bin/undo-rename.sh" 0

# Test 8: Help message
echo -e "\nTest Group: Help and Usage"
run_test "help message" "../bin/rename-files.sh --help" 0
run_test "undo help message" "../bin/undo-rename.sh --help" 0

# Test 9: Error handling
echo -e "\nTest Group: Error Handling"
run_test "no pattern provided" "../bin/rename-files.sh *.txt" 1
run_test "no files provided" "../bin/rename-files.sh -p 's/ /_/g'" 1
run_test "invalid pattern" "../bin/rename-files.sh -p 'invalid' *.txt" 1

# Summary
echo -e "\n---"
echo "Tests run: $TESTS_RUN"
echo -e "${GREEN}Passed: $TESTS_passed${NC}"
if [[ $TESTS_FAILED -gt 0 ]]; then
    echo -e "${RED}Failed: $TESTS_FAILED${NC}"
    exit 1
else
    echo -e "${GREEN}All tests passed!${NC}"
    exit 0
fi