# skillz

A fast, read-only terminal browser for AI coding-assistant **skills**, built with
**Bash + [fzf](https://github.com/junegunn/fzf)**.

`skillz` discovers the `SKILL.md` skills available from your current location across
**Claude Code**, **Codex**, and **OpenCode** (plus the shared `.agents/skills`
convention), and lets you fuzzy-search, filter, preview, and inspect them — without
ever running their contents.

```
opencode [project ] slides       Create and edit Synology Office slides …
claude   [built-in] code-review   Review code changes …
codex    [global  ] repo-map      Summarize repository structure …
standard [global  ] skill-creator Create and improve skills …
```

(`assistant` is grey, `[scope]` plain, the skill **name** is cyan, inside a cyan/grey
fzf theme.)

## Highlights

- **Read-only & safe** — never sources, evals, or executes skill content; untrusted
  files are read only, and terminal escape sequences are stripped on the plain path.
- **Multi-assistant, multi-scope** — `project` / `global` / `built-in`, each entry
  labeled by assistant (`claude` / `codex` / `opencode` / `standard`).
- **Interactive fzf UI** — fuzzy search, live scope/assistant filters, and a
  syntax-highlighted preview pane.
- **POSIX-only** — Bash, fzf, and standard shell utilities. No `jq`, Python, or Node
  required. `bat` is used only if present.

## Requirements

- **Bash**
- **fzf**
- *Optional:* **bat** (or **batcat** on Debian/Ubuntu) for syntax-highlighted preview
  excerpts (Nord theme by default).

## Install

```sh
git clone <your-fork-or-path> skillz
cd skillz
chmod +x skillz
# put it on your PATH, e.g.:
ln -s "$PWD/skillz" ~/.local/bin/skillz
```

## Usage

```sh
skillz              # interactive browser (fzf)
skillz --list       # print discovered skills to stdout (no fzf)
skillz --doctor     # report problems and exit (non-zero on errors)
skillz --no-color   # disable colors (text labels are kept)
skillz --help       # full help
```

### Keys (interactive view)

| Key      | Action                                                                 |
| -------- | ---------------------------------------------------------------------- |
| `enter`  | Select skill — print its metadata block to stdout                      |
| `alt-f`  | Cycle scope filter: all → project → global → built-in → all            |
| `alt-a`  | Cycle assistant filter: all → claude → codex → opencode → standard → all |
| `ctrl-o` | Open the highlighted `SKILL.md` in `$PAGER` (read-only)                |
| `ctrl-/` | Toggle the preview pane                                                |
| `?`      | Show the key map in the preview pane                                   |
| `esc`    | Quit without selecting                                                 |

> The filter keys use the `alt-` prefix so the bare letters `f`/`a` still go to fzf's
> fuzzy search.

## What it discovers

Skills are `SKILL.md` files (a directory per skill). `skillz` enumerates a single,
shared set of source locations:

| Assistant  | Project (walks up from CWD)        | Global                          | Built-in / system                                   |
| ---------- | ---------------------------------- | ------------------------------- | --------------------------------------------------- |
| `claude`   | `.claude/skills`                   | `~/.claude/skills`              | `~/.claude/plugins/**/skills`                       |
| `opencode` | `.opencode/skills`                 | `~/.config/opencode/skills`     | —                                                   |
| `standard` | `.agents/skills`                   | `~/.agents/skills`              | —                                                   |
| `codex`    | `.codex/skills`                    | `~/.codex/skills`               | `/etc/codex/skills`                                 |

- **`standard`** is the shared `.agents/skills` location (read by multiple agents,
  e.g. OpenCode and Codex), so it is deliberately *not* attributed to a single tool.
- **Project** discovery walks upward from the current directory to (but not including)
  your home directory, so skills in a parent project are found from nested folders.
- Default order is **project → global → built-in**, then by assistant, then by name.
  Duplicate names (same skill in several places) are shown as separate entries.

## Configuration

All configuration is via environment variables:

| Variable                       | Purpose                                                        |
| ------------------------------ | -------------------------------------------------------------- |
| `SKILL_BROWSER_CLAUDE_PATHS`   | Extra Claude skill source paths (colon-separated)              |
| `SKILL_BROWSER_OPENCODE_PATHS` | Extra OpenCode skill source paths (colon-separated)            |
| `SKILL_BROWSER_CODEX_PATHS`    | Extra Codex skill source paths (colon-separated)               |
| `SKILL_BROWSER_BAT_THEME`      | `bat` theme for the preview excerpt (default: `Nord`)          |
| `NO_COLOR`                     | If set, disables all colors                                    |

```sh
export SKILL_BROWSER_OPENCODE_PATHS="$HOME/work/skills:/opt/shared/skills"
export SKILL_BROWSER_BAT_THEME="Dracula"
```

Path lists use PATH-style `:` separators; empty segments are ignored and paths
containing a literal `:` are not supported. A path may point at a skills *container*
(`DIR/*/SKILL.md`) or a single skill (`DIR/SKILL.md`).

## Preview

The preview pane shows a metadata block (name, assistant, scope, path, description)
plus the **first 40 lines** of the skill file:

- If `bat`/`batcat` is installed and color is on → syntax-highlighted markdown using
  the **Nord** theme (override with `SKILL_BROWSER_BAT_THEME`).
- Otherwise → plain text with terminal escape sequences stripped.

## Diagnostics — `skillz --doctor`

A read-only health check over the same source locations. It reports:

- **errors:** missing `SKILL.md`, invalid frontmatter (no `---` header), broken symlinks
- **warnings:** missing `name:` / `description:`, duplicate skill names

```
$ skillz --doctor
Skill diagnostics:

ERROR  missing SKILL.md   opencode project  /path/.opencode/skills/foo
WARN   no description     claude   global   ~/.claude/skills/bar/SKILL.md
WARN   duplicate name     slides x2  (opencode/project, opencode/global)

Checked 49 skill(s) across 15 source director(ies); 1 error(s), 2 warning(s).
```

Exit status is non-zero when **errors** are found (warnings do not fail), so it is
usable in CI.

## Scripting — `skillz --list`

Prints the discovered rows to stdout without launching fzf. Selecting a skill in the
interactive view prints a stable, human-readable metadata block:

```
Skill: slides
Assistant: opencode
Scope: project
Source Type: directory
Path: /path/to/skill
Description: Create and edit Synology Office slides
```

## Development

Run the test suite (plain Bash; fzf not required — discovery, preview, reload, doctor,
and CLI paths are exercised headlessly with fixtures and a fake `HOME`):

```sh
bash tests/skillz.test.sh
```

See [`AGENTS.md`](AGENTS.md) for architecture and contribution conventions, and
[`interview/bash-fzf-skill-browser.md`](interview/bash-fzf-skill-browser.md) for the
full specification.

## License

[MIT](LICENSE)
