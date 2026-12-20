#!/bin/bash

# Bash Rename Toolkit - Batch rename files with undo support
# Usage: rename-files.sh [options] <pattern> <files...>

# Turn on three safety rules:
# -e: stop if a command fails
# -u: stop if we use a variable that does not exist yet
# -o pipefail: if part of a pipeline fails, treat the whole pipeline as failed
# These rules help us notice mistakes early instead of quietly doing the wrong thing.
set -euo pipefail

# Configuration
# HOME is the user's personal folder.
# We keep our undo notes in a hidden folder inside HOME.
HISTORY_DIR="${BASH_RENAME_HISTORY_DIR:-${HOME}/.bash-rename-toolkit/history}"

# Default options
# Start with simple default settings, then change them if the user asks.
DRY_RUN=false
VERBOSE=false
PATTERN=""

# Function to display usage
# This prints a friendly help screen and then exits.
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
    exit 0
}

# We only create the history folder when we are about to make a real change.
# That way, --help and --dry-run still work even if HOME is read-only.
ensure_history_dir() {
    # If the folder already exists, there is nothing to do.
    if [[ -d "$HISTORY_DIR" ]]; then
        return 0
    fi

    # mkdir -p creates the whole path if needed.
    # If that fails, we stop before changing any files.
    if ! mkdir -p "$HISTORY_DIR"; then
        echo "Error: Failed to create history directory: $HISTORY_DIR" >&2
        exit 1
    fi
}

# Parse command line arguments
# $# means "how many command-line pieces are left to read?"
while [[ $# -gt 0 ]]; do
    case $1 in
        -n|--dry-run)
            # Dry run means "show me the plan, but do not touch my files."
            DRY_RUN=true
            shift
            ;;
        -v|--verbose)
            # Verbose is saved for future extra detail.
            VERBOSE=true
            shift
            ;;
        -h|--help)
            usage
            ;;
        -p|--pattern)
            # -p must be followed by the rename rule we should use.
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
# A rename tool needs to know the rule before it can do any work.
if [[ -z "$PATTERN" ]]; then
    echo "Error: Pattern required. Use -p 'pattern'" >&2
    exit 1
fi

# Check if files are provided
# If the user did not name any files, there is nothing to rename.
if [[ $# -eq 0 ]]; then
    echo "Error: No files specified" >&2
    exit 1
fi

# Generate operation ID
# This ID is like a label on a notebook page.
# It helps us find the right undo history later.
OPERATION_ID=$(date +%Y%m%d_%H%M%S)_$$
HISTORY_FILE="${HISTORY_DIR}/${OPERATION_ID}.log"

# Function to apply pattern to filename
# This takes one filename and one rule, then returns the new filename.
# It only changes the name in text first. The actual file move happens later.
apply_pattern() {
    local filename="$1"
    local pattern="$2"
    # basename is the file name without the folders before it.
    local basename="$(basename "$filename")"
    # dirname is the folder where the file lives.
    # We keep it here as a reminder that names and folders are different ideas.
    local dirname="$(dirname "$filename")"

    # Parse name and extension, handling dotfiles correctly
    # Example:
    #   "photo.jpg"   -> name="photo", ext="jpg"
    #   ".bashrc"     -> name=".bashrc", ext=""
    #   "README"      -> name="README", ext=""
    local name ext
    if [[ "$basename" == .* && "${basename#.}" != *.* ]]; then
        # Dotfile with no additional extension (e.g., .bashrc)
        name="$basename"
        ext=""
    elif [[ "$basename" == *.* ]]; then
        name="${basename%.*}"
        ext="${basename##*.}"
    else
        # No extension
        name="$basename"
        ext=""
    fi

    case "$pattern" in
        s/*)
            # This is a sed-style search-and-replace rule like s/ /_/g.
            # We allow safe text changes, but block flags that could run commands
            # or write to files for safety.
            local flags="${pattern##*/}"
            if [[ "$flags" =~ [ew] ]]; then
                echo "Error: Unsafe sed flags not allowed in pattern" >&2
                exit 1
            fi
            # echo sends the current file name into sed, which prints the new one.
            printf '%s\n' "$basename" | sed "${pattern}"
            ;;
        prefix:*)
            # Add text to the front, like "IMG_photo.jpg".
            local prefix="${pattern#prefix:}"
            printf '%s\n' "${prefix}${basename}"
            ;;
        suffix:*)
            # Add text near the end.
            # If there is an extension, keep the extension at the very end.
            local suffix="${pattern#suffix:}"
            if [[ -n "$ext" ]]; then
                printf '%s\n' "${name}${suffix}.${ext}"
            else
                printf '%s\n' "${basename}${suffix}"
            fi
            ;;
        ext:*)
            # Swap the extension, like changing ".jpg" into ".png".
            local new_ext="${pattern#ext:}"
            if [[ -n "$ext" ]]; then
                printf '%s\n' "${name}.${new_ext}"
            else
                printf '%s\n' "${basename}.${new_ext}"
            fi
            ;;
        lower)
            # Turn capital letters into lowercase letters.
            printf '%s\n' "$basename" | tr '[:upper:]' '[:lower:]'
            ;;
        upper)
            # Turn lowercase letters into capital letters.
            printf '%s\n' "$basename" | tr '[:lower:]' '[:upper:]'
            ;;
        *)
            # If we do not recognize the rule, stop and explain why.
            echo "Error: Unknown pattern: $pattern" >&2
            exit 1
            ;;
    esac
}

# Main renaming logic
# main is the "do the job" function.
main() {
    # Newline-delimited history cannot represent newline names. Refuse the
    # complete input batch before any mutation rather than producing bad undo data.
    local input
    for input in "$@" "$PATTERN"; do
        if [[ "$input" == *$'\n'* ]]; then
            echo "Error: Newlines in paths or patterns are not supported; nothing renamed." >&2
            return 1
        fi
    done
    # Only real rename runs need the undo-history folder.
    if [[ "$DRY_RUN" == false ]]; then
        ensure_history_dir
    fi

    # Print a simple summary so the user can see what is about to happen.
    echo "Starting batch rename operation: $OPERATION_ID"
    echo "Pattern: $PATTERN"
    echo "Files: $#"
    echo "Dry run: $DRY_RUN"
    echo "---"
    
    # Process each file
    # "$@" means "all the file names the user gave us."
    for file in "$@"; do
        # Skip missing files instead of crashing the whole batch.
        if [[ ! -e "$file" && ! -L "$file" ]]; then
            echo "Warning: File not found: $file" >&2
            continue
        fi
        
        # Ask apply_pattern what the new file name should be.
        local old_path="$file"
        if [[ "$old_path" != /* ]]; then old_path="$PWD/$old_path"; fi
        # Keep the physical parent (including trailing characters) before
        # checking the history format's supported-path boundary.
        local parent
        parent=$(cd -P -- "$(dirname "$old_path")" && pwd -P && printf '.')
        parent="${parent%.}"
        parent="${parent%$'\n'}"
        if [[ "$parent" == *$'\n'* ]]; then
            echo "Error: Newlines in directory paths are not supported; nothing renamed for this file." >&2
            return 1
        fi
        old_path="$parent/$(basename "$old_path")"
        local new_name
        if ! new_name=$(apply_pattern "$old_path" "$PATTERN"); then
            return 1
        fi
        if [[ -z "$new_name" || "$new_name" == */* || "$new_name" == *$'\n'* ]]; then
            echo "Error: A pattern must produce one nonempty filename without slashes or newlines." >&2
            return 1
        fi
        local new_path="$parent/$new_name"
        
        # Skip if name unchanged
        # If the rule does not change the name, there is no reason to move the file.
        if [[ "$old_path" == "$new_path" ]]; then
            echo "Skipping (unchanged): $file"
            continue
        fi
        
        # Check for conflicts
        # We do not want to accidentally land on top of another real file.
        if [[ -e "$new_path" || -L "$new_path" ]]; then
            echo "Warning: Target already exists: $new_path" >&2
            continue
        fi
        
        # Show preview or perform rename
        if [[ "$DRY_RUN" == true ]]; then
            # In dry-run mode, we only tell the story of what would happen.
            echo "[DRY RUN] Would rename: $file -> $new_path"
        else
            echo "Renaming: $file -> $new_path"
            # Write-ahead: record undo entry before mutation so a failed
            # mv never leaves files renamed without a recoverable log.
            # Think of this like writing the answer in your notebook
            # before moving the game piece on the board.
            if ! printf '%s\n%s\n' "$old_path" "$new_path" >> "$HISTORY_FILE"; then
                echo "Error: Failed to write undo history. Aborting." >&2
                exit 1
            fi
            # mv is the command that actually moves or renames the file.
            mv "$old_path" "$new_path"
        fi
    done
    
    # Dry runs do not make a history file, so only real runs print undo info.
    if [[ "$DRY_RUN" == false ]]; then
        echo "---"
        echo "Operation completed. History saved to: $HISTORY_FILE"
        echo "To undo, run: undo-rename.sh $OPERATION_ID"
    fi
}

# Run main function with remaining arguments
# This starts the script.
main "$@"
