# AGENTS.md

Guidance for AI coding agents (and humans) working in this repository.

## Project

`skillz` is a single-file Bash + fzf tool that browses AI-assistant **skills**
(`SKILL.md` directories) for Claude, Codex, and OpenCode. It is **read-only**: it
discovers, lists, previews, and reports on skills, but never installs, edits, or
executes them.

## Layout

| Path                                  | What it is                                              |
| ------------------------------------- | ------------------------------------------------------- |
| `skillz`                              | The entire program (executable Bash script)             |
| `tests/skillz.test.sh`                | Plain-Bash test suite (no fzf needed)                   |
| `interview/bash-fzf-skill-browser.md` | The specification (source of truth for requirements)    |
| `README.md`                           | User-facing documentation                               |
| `LICENSE`                             | MIT                                                     |

## Build / run / test

```sh
bash -n skillz                 # syntax check
bash tests/skillz.test.sh      # full suite (must stay green)
./skillz --list                # smoke test discovery without fzf
./skillz --doctor              # smoke test diagnostics
```

There is no build step. After editing, always run `bash -n skillz` and the test suite.

## Hard constraints (do not violate)

1. **Bash + fzf + POSIX utilities only.** No `jq`, Python, Node, or other runtimes.
   `bat`/`batcat` may be *used if present* but must never be *required*.
2. **Read-only.** Never `source`, `eval`, execute, or write skill content. Discovery,
   preview, and diagnostics only read files. Open actions use a pager (`$PAGER`).
3. **Treat skill files as untrusted.** Quote every path. On the plain text path, strip
   terminal escape sequences (`tr -d '\033\015'`).
4. **Function-local variables.** Bash has no block scope; declare helper variables with
   `local`. A past bug came from `emit_record` clobbering the `discover` loop variable —
   keep internals `local`.
5. **Keep the CLI surface small and the behavior deterministic** (stable ordering,
   predictable output). Honor `NO_COLOR`.

## Architecture (functions in `skillz`)

- **Discovery**
  - `walk_source_dirs CALLBACK` — the **single source of truth** for *where* skills
    live. It invokes `CALLBACK <dir> <assistant> <scope>` for every candidate skills
    directory (project upward-walk, global, built-in/plugin, and env paths).
    **To add or change a source location or assistant, edit this one function.**
  - `scan_skills_dir DIR A S` — discovery callback; emits a record for `DIR/SKILL.md`
    and each `DIR/*/SKILL.md`.
  - `emit_record` — builds one normalized TAB record into `RECORDS`.
  - `discover` — `RECORDS=""; walk_source_dirs scan_skills_dir`.
  - `walk_env_dirs` — splits a colon-separated env var (empties ignored) into the walk.
- **Rendering / list**
  - `sorted_records` — sort by scope rank → assistant → name; drop exact dupes.
  - `build_fzf_lines` — turn records into fzf input lines (see column contract below).
  - `fmt_assist` (grey, no brackets), `fmt_scope` (`[scope]`, plain), name colored cyan
    in `build_fzf_lines`. `cw CODE TEXT` applies ANSI only when `COLOR=1`.
- **Interactive filters**
  - `filter_fzf_lines SCOPE ASSIST`, `next_scope`, `next_assist`, `cmd_reload` back the
    `alt-f` / `alt-a` fzf `reload` binds via a per-run state dir.
- **Preview**
  - `do_preview` prints the metadata block; `render_excerpt FILE COLOR` does bat
    (Nord, if color + bat present) or the plain `head` + ESC-strip fallback.
- **Diagnostics**
  - `run_doctor` + `doctor_scan_dir` + `doctor_check_skill` reuse `walk_source_dirs`.
- **Internal hooks** (re-invoked by fzf, dispatched at the top of `main`):
  `__preview`, `__reload`, `__keymap`. These run before option parsing.

### fzf line column contract (TAB-delimited)

```
1 display   2 name   3 assistant   4 scope   5 source_type   6 path   7 desc
```

fzf is launched with `--delimiter=TAB --with-nth=1 --nth=1`; preview/selection read the
hidden columns. Preview bind passes the current `$COLOR` as the trailing arg.

## Conventions

- **Adding an assistant / source:** edit `walk_source_dirs` only; pick the assistant
  label and scope. If it is a shared location used by several tools, label it
  `standard` (see `.agents/skills`). Verify real on-disk conventions before adding —
  do not invent paths.
- **Colors:** name = cyan (`36`), assistant = grey (`90`), scope label = plain; the fzf
  chrome uses a cyan/grey `--color` theme (mirrors `ocsz`). Doctor severities: error =
  red (`31`), warn = yellow (`33`). All gated on `COLOR`.
- **Globbing:** use `shopt -s nullglob` around skill-dir globs and unset it after.
- **New behavior must ship with tests** in `tests/skillz.test.sh`.

## Testing conventions

- Pure Bash assertions (`assert_contains` / `assert_not_contains` / `assert_eq`); no
  external test framework.
- Build fixtures under a `mktemp -d` sandbox with a **fake `HOME`** and a fake project
  tree; never touch the real environment.
- Exercise internal hooks directly (e.g. `"$SB" __preview … 1`, `"$SB" __reload scope
  "$state" 0`) to test preview/reload without a TTY.
- fzf is **not** required by the suite. To validate fzf option/bind *grammar* without a
  TTY, pipe through `fzf --filter='' …` (returns 0 if parsed).
- Keep the suite green; it currently has 60+ checks.

## Gotchas

- `ctrl-f` / `ctrl-a` are fzf's built-in cursor moves and `ctrl-s` can freeze a
  terminal — that's why the filter binds use the `alt-` prefix.
- `walk_source_dirs` excludes `HOME` itself from the project walk so global locations
  under `$HOME` aren't double-counted as "project".
- Colon path lists cannot express paths containing a literal `:` (documented limitation).
- The spec (`interview/bash-fzf-skill-browser.md`) predates a few additions made on
  request: `--list`, `--doctor`, the interactive key binds, the `standard` assistant
  label, and `bat`/Nord preview. Prefer matching current behavior; update the spec if
  you change requirements.
