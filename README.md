# Bash Rename Toolkit

A Bash toolkit for batch-renaming files with undo support.

## Features

- Batch rename files using patterns and transformations
- Undo support for safe renaming operations
- Preview changes before applying
- Supports regex patterns and common string operations
- Simple command-line interface

## Installation

1. Clone the repository:
   ```bash
   git clone https://github.com/example/bash-rename-toolkit.git
   cd bash-rename-toolkit
   ```

2. Make the scripts executable:
   ```bash
   chmod +x bin/rename-files.sh bin/undo-rename.sh
   ```

3. (Optional) Add to PATH:
   ```bash
   export PATH="$PATH:$(pwd)/bin"
   ```

## Usage

### Batch Rename

```bash
# Replace spaces with underscores
./bin/rename-files.sh -p 's/ /_/g' *.txt

# Add prefix to files
./bin/rename-files.sh -p 'prefix:IMG_' *.jpg

# Change file extension
./bin/rename-files.sh -p 'ext:png' *.jpg

# Preview changes (dry-run)
./bin/rename-files.sh -n -p 's/ /_/g' *.txt
```

### Undo Rename

```bash
# Undo the last rename operation
./bin/undo-rename.sh

# Undo a specific operation by ID
./bin/undo-rename.sh 20240315_143022
```

## Patterns

- `s/pattern/replacement/flags` - Sed-style substitution
- `prefix:string` - Add prefix to filename
- `suffix:string` - Add suffix to filename (before extension)
- `ext:extension` - Change file extension
- `lower` - Convert filename to lowercase
- `upper` - Convert filename to uppercase

## Testing

Run the test suite:
```bash
./tests/test-rename.sh
```
## Recoverable rename history

New operations record absolute physical paths, so undo works from another directory. Newlines in paths/patterns and generated path separators are rejected because the history format cannot represent them. Missing renamed files and conflicts remain pending in the history for a later retry; malformed/partial logs are left untouched.

Older relative-path logs are preserved. Use `undo-rename.sh --base-dir /original/directory OPERATION_ID` to recover one explicitly; the tool does not guess which directory the old record meant. `BASH_RENAME_HISTORY_DIR` can select a separate history location for isolated tests without changing the normal default under your home directory.
