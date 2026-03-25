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
- `undo` - Convert filename to undo (uppercase)

## Testing

Run the test suite:
```bash
./tests/test-rename.sh
```
 handlers