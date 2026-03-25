#!/bin/bash

# Bash Rename Toolkit - Undo rename operations
# Usage: undo-rename.sh [operation_id]

set -euo pipefail

# Configuration
HISTORY_DIR="${HOME}/.bash-rename-toolkit/history"

# Function to display usage
usage() {
    cat << EOF
Usage: $(basename "$0") [operation_id]

Undo a rename operation.

If no operation_id is provided, undoes the most recent operation.

Options:
    -h, --help   Show this help message

Examples:
    $(basename "$0")          # Undo last operation
    $(basename "$0") 20240315_143022  # Undo specific operation

EOF
    exit 1
}

# Parse arguments
if [[ $# -gt 0 ]]; then
    case $1 in
        -h|--help)
            usage
            ;;
        *)
            OPERATION_ID="$1"
            ;;
    esac
fi

# Get the operation to undo
if [[ -z "${OPERATION_ID:-}" ]]; then
    # Find most recent operation
    OPERATION_ID=$(ls -t "$HISTORY_DIR" 2>/dev/null | head -n1 | sed 's/\.log$//')
    if [[ -z "$OPERATION_ID" ]]; then
        echo "Error: No operations found to undo" >&2
        exit 1
    fi
fi

HISTORY_FILE="${HISTORY_DIR}/${OPERATION_ID}.log"

if [[ ! -f "$HISTORY_FILE" ]]; then
    echo "Error: Operation not found: $OPERATION_ID" >&2
    exit 1
fi

# Read and reverse the operations
echo "Undoing operation: $OPERATION_ID"
echo "---"

# Process in reverse order
tac "$HISTORY_FILE" | while IFS='|' read -r old_path new_path; do
    if [[ -e "$new_path" ]]; then
        echo "Restoring: $new_path -> $old_path"
        mv "$new_path" "$old_path"
    else
        echo "Warning: File not found: $new_path" >&2
    fi
done

# Remove history file after successful undo
rm "$HISTORY_FILE"
echo "---"
echo "Undo completed successfully"