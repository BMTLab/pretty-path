# pretty-path

A small CLI helper that pretty-prints your `PATH` (or any colon-separated path variable) line by line with colors and simple diagnostics.

> Instead of staring at a long, unreadable `$PATH`, `pretty-path` shows each entry on its own line, highlights user vs. system directories, 
> and helps you spot duplicates and broken paths at a glance.

---

## Features

1. **Readable PATH visualization**

    * Prints each entry on a separate line.
    * Replaces empty elements with `.` (current working directory).
    * Works on `$PATH`, `$MANPATH`, or any custom colon-separated string.

2. **Color-coded classification**
   Uses ANSI colors (when stdout is a TTY and `NO_COLOR` holds no value)
   to show what each entry represents:

    * **Cyan**   - current working directory (`.` or empty entry).
    * **Blue**   - user-local paths (inside `$HOME`, `~`, or relative paths).
    * **Green**  - system paths (absolute paths outside `$HOME`).
    * **Yellow** - path exists but is **not** a directory.
    * **Red**    - path does **not** exist.

3. **Sorting & de-duplication**

    * `-s` - sort entries alphabetically.
    * `-u` - remove duplicates while preserving the *first* occurrence.
    * `-d` - annotate duplicates with their original index (e.g. `[dup#3]`).

4. **Custom PATH input**

    * `-P <PATH>` lets you inspect any colon-separated value, not only `$PATH`.

5. **Safe to source, easy to execute**

    * Can be run as a normal script (`pretty-path`) or sourced into your shell profile to make it always available.

> [!TIP]
> `pretty-path` is especially handy when debugging strange `PATH` setups,
> checking what `sudo` or another user really sees, or cleaning up legacy shell configuration.

---

## Requirements

* Bash
* Standard Unix tools available in a typical Linux/macOS environment.

No external dependencies or network access are required!

---

## Installation

### 1. Place the script

Save the script somewhere under your home directory, for example:

### 2a. Use as a standalone CLI (script on PATH)

Alternatively, you can keep the script where it is and expose it via a symlink in a directory
that is already on your `PATH` (for example `~/.local/bin`):

```bash
chmod +x <path-to-pretty-path>/pretty-path.sh
sudo ln -s <path-to-pretty-path>/pretty-path.sh /usr/local/bin/pretty-path
```

Now you can call it as a regular command.

### 2b. Use as a sourced shell function

Add this snippet to your `~/.bashrc`, `~/.bash_profile`, or similar startup file:

```bash
# ~/.bashrc or ~/.profile

if [[ -f "$HOME/pretty-path.sh" ]]; then
  # Source to make `pretty-path` function available in the current shell
  # (the script auto-detects whether it was sourced or executed).
  source "$HOME/pretty-path.sh"
fi
```

Reload your shell configuration:

```bash
source ~/.bashrc
```

After that, `pretty-path` will be available as a function in your interactive shell sessions.

---

## Quick start

### Visualize your current PATH

```bash
pretty-path
```

This prints each `PATH` entry on its own line with colors applied when possible.

<img width="1247" height="816" alt="image" src="https://github.com/user-attachments/assets/1a880ae5-045f-4de6-a09a-d93b2dc054c2" />

### Remove duplicates

```bash
pretty-path -u
```

Shows a de-duplicated view of your `PATH` while preserving the order of the
first occurrences.

### Sort entries alphabetically

```bash
pretty-path -s
```

Sorts entries (by their display form) so that related directories group
naturally.

### Inspect another path-like variable

```bash
pretty-path -P "$MANPATH" # pretty-print MANPATH
pretty-path -P "/usr/bin:/bin:/usr/bin" # custom example
```

### Highlight duplicates explicitly

```bash
pretty-path -d
```

When `-d` is enabled, duplicate entries are annotated with their original 1-based index:

```text
/usr/local/bin
/usr/bin [dup#1]
...
```

If combined with sorting (and without `-u`), duplicates show up with `[orig#N]`, indicating where the first occurrence came from.

> [!IMPORTANT]
> `-d` does **not** remove duplicates by itself, it only marks them. Use `-u` if you want to see a unique set of entries.

---

## Colors and classification

`pretty-path` classifies each entry based on a simple heuristic:

* **Current working directory**
  Empty entries or `.` are treated as "current directory" and shown in cyan.

* **User paths**
  Entries are considered *user-local* (blue) if any of the following is true:

    * raw value is `~` or starts with `~/`,
    * tilde-expanded value is under `$HOME`,
    * entry is a relative path (does not start with `/`).

* **System paths**
  Absolute paths outside `$HOME` are treated as *system* (green).

* **Not a directory**
  If the path exists but is not a directory, it is shown in yellow.

* **Missing**
  Non-existent paths are shown in red.

When stdout is not a TTY (e.g., when piping to another command), colors are suppressed and plain text is printed.
A non-empty `NO_COLOR` turns colors off on a terminal too, as [no-color.org](https://no-color.org) asks.

---

## Command-line usage

```bash
pretty-path [-P <PATH>] [-s] [-u] [-d] [-h]
```

### Options

| Option         | Type  | Default    | Description                                                             |
|----------------|-------|------------|-------------------------------------------------------------------------|
| `-P <PATH>`    | value | env `PATH` | Use this colon-separated string instead of the current `$PATH`.         |
| `-s`           | flag  | `false`    | Sort entries alphabetically (by display string).                        |
| `-u`           | flag  | `false`    | Remove duplicate entries, keeping only the first occurrence.            |
| `-d`           | flag  | `false`    | Annotate duplicates with their original index (`[dup#N]` / `[orig#N]`). |
| `-h`, `--help` | flag  | -          | Show help and exit.                                                     |

Behavior summary:

* With no options, the script prints the current environment `PATH` as-is.
* `-u` and `-s` can be combined (e.g., dedupe then sort).
* `-d` only annotates duplicates; it does not change the number of entries.

---

## Exit codes

* `0` - success
* `1` (`PT_ERR_GENERAL`) - generic error
* `2` (`PT_ERR_USAGE`) - invalid usage or arguments

Example of checking for misuse in a script:

```bash
if ! pretty-path -Q 2> /dev/null; then
  echo "pretty-path: invalid option (expected failure)" >&2
fi
```

---

## License & disclaimer

This project is licensed under the [MIT License](./LICENSE).

> [!IMPORTANT]
> `pretty-path` is a convenience/debugging helper and makes no guarantees about the correctness or security of your environment configuration.
> Always review and edit your shell configuration (`.bashrc`, `.profile`, etc.) carefully when making changes based on its output.

---

## Contributing

Issues and pull requests are welcome.
If you have ideas for additional checks (e.g. shadowing diagnostics,`PATH` length warnings), feel free to open a discussion or PR :innocent:
