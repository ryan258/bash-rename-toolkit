#!/bin/bash

# Bash Rename Toolkit - Undo rename operations
# Usage: undo-rename.sh [operation_id]

# Use the same safety rules as the rename script so errors are not hidden.
set -euo pipefail

# Configuration
# The undo script reads the notebook of past renames from this folder.
HISTORY_DIR="${HOME}/.bash-rename-toolkit/history"

# Function to display usage
# This explains how to use the undo tool.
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
    exit 0
}

# Parse arguments
# If the user gives an operation ID, we will undo that exact rename job.
# If not, we will look for the newest one.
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
    # If the history folder does not exist, then there is nothing to undo.
    if [[ ! -d "$HISTORY_DIR" ]]; then
        echo "Error: No operations found to undo" >&2
        exit 1
    fi
    # ls -t sorts by time, so the newest history file comes first.
    OPERATION_ID=$(ls -t "$HISTORY_DIR" 2>/dev/null | head -n1 | sed 's/\.log$//')
    if [[ -z "$OPERATION_ID" ]]; then
        echo "Error: No operations found to undo" >&2
        exit 1
    fi
fi

# Build the full path to the history file for this rename job.
HISTORY_FILE="${HISTORY_DIR}/${OPERATION_ID}.log"

# If the chosen history file is missing, the ID is not valid.
if [[ ! -f "$HISTORY_FILE" ]]; then
    echo "Error: Operation not found: $OPERATION_ID" >&2
    exit 1
fi

# Read and reverse the operations
# Undo happens in reverse order, like stacking blocks:
# if we moved A then B, we should put B back before A.
echo "Undoing operation: $OPERATION_ID"
echo "---"

# Read lines into array (avoids pipeline subshell and tac portability issues)
# History format: alternating lines (old_path on odd, new_path on even)
# Each pair of lines means:
# line 1: where the file used to be
# line 2: where the file was renamed to
lines=()
while IFS= read -r line; do
    lines+=("$line")
done < "$HISTORY_FILE"
# Count problems so we can tell the user if something was only partly fixed.
undo_errors=0
# If some files cannot be restored yet, we save just those unfinished pairs here.
remaining_lines=()

# Process pairs in reverse order
for ((i=${#lines[@]}-2; i>=0; i-=2)); do
    # Pull one old/new pair out of the history notebook.
    old_path="${lines[$i]}"
    new_path="${lines[$((i+1))]}"
    if [[ -e "$new_path" ]]; then
        # Safety check: never overwrite a file that now lives at the old path.
        if [[ -e "$old_path" ]]; then
            echo "Warning: Original path already exists, skipping to avoid data loss: $old_path" >&2
            undo_errors=$((undo_errors + 1))
            # Keep this unfinished pair so the user can try again later.
            if [[ ${#remaining_lines[@]} -eq 0 ]]; then
                remaining_lines=("$old_path" "$new_path")
            else
                remaining_lines=("$old_path" "$new_path" "${remaining_lines[@]}")
            fi
        else
            # The usual success path: move the renamed file back home.
            echo "Restoring: $new_path -> $old_path"
            mv "$new_path" "$old_path"
        fi
    else
        # If the renamed file is gone already, we cannot restore it.
        echo "Warning: File not found: $new_path" >&2
        undo_errors=$((undo_errors + 1))
    fi
done

# Keep only unresolved entries so retries can complete cleanly.
# If there are no unfinished pairs, remove the history file completely.
if [[ ${#remaining_lines[@]} -eq 0 ]]; then
    rm "$HISTORY_FILE"
else
    # Otherwise, rewrite the history file so it only contains the still-broken parts.
    printf '%s\n' "${remaining_lines[@]}" > "$HISTORY_FILE"
fi

echo "---"
if [[ $undo_errors -eq 0 ]]; then
    # A perfect undo means every file made it back to its starting name.
    echo "Undo completed successfully"
else
    # These messages explain whether there is still anything left to retry.
    if [[ ${#remaining_lines[@]} -eq 0 ]]; then
        echo "Undo completed with $undo_errors error(s). No remaining undo entries." >&2
    else
        echo "Undo completed with $undo_errors error(s). History file updated with unresolved entries: $HISTORY_FILE" >&2
    fi
    exit 1
fi
