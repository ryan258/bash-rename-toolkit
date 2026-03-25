#!/bin/bash

# Bash Rename Toolkit - Batch rename files with undo support
# Usage: rename-files.sh [options] <pattern> <files...>

set -euo pipefail

# Configuration
HISTORY_DIR="${HOME}/.bash-rename-toolkit/history"
mkdir -p "$HISTORY_DIR"

# Default options
DRY_RUN=false
VERBOSE=false
PATTERN=""

# Function to display usage
usage() {
    cat << EOF
Usage: $(basename "$0") [options] <pattern> <files...>

Batch rename files using patterns with undo support.

Options:
    -n, --dry-run     Show what would be renamed without making changes
    -v, --verbose     Show detailed output
    -h, --help        Show this help message

Patterns:
    s/pattern/replacement/flags  Sed-style substitution
    prefix:string                Add prefix to filename
    suffix:string                Add suffix (before extension)
    ext:extension                Change file extension
    lower                        Convert to lowercase
    upper                        Convert to uppercase

Examples:
    $(basename "$0") -p 's/ /_/g' *.txt
    $(basename "$0") -p 'prefix:IMG_' *.jpg
    $(basename "$0") -p 'ext:png' *.jpg

EOF
    exit 1
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -n|--dry-run)
            DRY_RUN=true
            shift
            ;;
        -v|--verbose)
            verbose=true
            shift
            ;;
        -h|--help)
            usage
            ;;
        -p|--pattern)
            if [[ -z "${2:-}" ]]; then
                echo "Error: Pattern required" >&2
                exit 1
            fi
            PATTERN="$2"
            shift 2
            ;;
        *)
            break
            ;;
    esac
done

# Check if pattern is provided
if [[ -z "$PATTERN" ]]; then
    echo "Error: Pattern required. Use -p 'pattern'" >&2
    exit 1
fi

# Check if files are provided
if [[ $# -eq 0 ]]; then
    log_error "No files specified"
    usage
fi

# Generate operation ID
OPERATION_ID=$(date +%Y%m%d_%H%M%S)
HISTORY_FILE="${HISTORY_DIR}/${OPERATION_ID}.log"

# Function to apply pattern to filename
apply_pattern() {
    local filename="$1"
    local pattern="$2"
    local basename="$(basename "$filename")"
    local dirname="$(dirname "$filename")"
    local name="${basename%.*}"
    local ext="${basename##*.}"
    
    case "$pattern" in
        s/*)
            # Sed-style substitution
            echo "$basename" | sed "${pattern}"
            ;;
        prefix:*)
            local prefix="${pattern#prefix:}"
            echo "${prefix}${basename}"
            ;;
        suffix:*)
            local suffix="${pattern#suffix:}"
            if [[ "$basename" == *.* ]]; then
                echo "${name}${suffix}.${ext}"
            else
                "${basename}${suffix}"
            fi
            ;;
        ext:*)
            local new_ext="${pattern#ext:}"
            if [[ "$basename" == *.* ]]; then
                "${name}.${new_ext}"
            else
                "${basename}.${new_ext}"
            fi
            ;;
        lower)
            echo "$basename" | tr '[:upper:]' '[:lower:]'
            mv -i "$filename" "${dirname}/$(echo "$basename" | tr '[: application/json' '[:lower:]')"
            ;;
        upper)
            echo "$basename" | tr '[:lower:]' '[:upper:]'
            ;;
        *)
            echo "Error: Unknown pattern: $pattern" >&2
            exit 1
            ;;
    esac
}

# Main renaming logic
main() {
    echo "Starting batch rename operation: $OPERATION_ID"
    echo "Pattern: $PATTERN"
    echo "Files: $#"
    echo "Dry run: $DRY_RUN"
    echo "---"
    
    # Process each file
    for file in "$@"; do
        if [[ ! -e "$file" ]]; then
            echo "Warning: File not found: $file" >&2
            continue
        fi
        
        local new_name=$(apply_pattern "$file" "$PATTERN")
        local old_path="$file"
        local new_path="$(dirname "$file")/$new_name"
        
        # Skip if name unchanged
        if [[ "$old_path" == "$new_path" ]]; then
            echo "Skipping (unchanged): $file"
            continue
        fi
        
        # Check for conflicts
        if [[ -e "$new_path" ]]; then
            echo "Warning: Target already exists: $new_path" >&2
            continue
        fi
        
        # Show preview or perform rename
        if [[ "$DRY_RUN" == true ]]; then
            echo "[DRY RUN] Would rename: $file -> $new_path"
        else
            echo "Renaming: $file -> $new_path"
            mv "$file" "$new_path"
            echo "$old_path|$new_path" >> "$HISTORY_FILE"
        fi
    done
    
    if [[ "$DRY_RUN" == false ]]; then
        echo "---"
        echo "Operation completed. History saved to: $HISTORY_FILE"
        echo "To undo, run: $(basename "$0") undo $OPERATION_ID"
    fi
}

# Run main function with remaining arguments
main "$@"