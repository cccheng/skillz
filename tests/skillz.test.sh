#!/usr/bin/env bash
#
# Tests for skillz. Plain Bash + POSIX utilities only (no fzf needed:
# discovery/list/preview/CLI paths are all exercised without the UI).
#
# Usage: bash tests/skillz.test.sh

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
SB="$HERE/../skillz"
TAB=$(printf '\t')

pass=0
fail=0

ok() { printf 'ok   - %s\n' "$1"; pass=$((pass + 1)); }
no() { printf 'FAIL - %s\n' "$1"; fail=$((fail + 1)); }

assert_contains() { # haystack needle desc
  case "$1" in
    *"$2"*) ok "$3" ;;
    *) no "$3"; printf '       expected to contain: %s\n' "$2" ;;
  esac
}

assert_not_contains() { # haystack needle desc
  case "$1" in
    *"$2"*) no "$3"; printf '       expected NOT to contain: %s\n' "$2" ;;
    *) ok "$3" ;;
  esac
}

assert_eq() { # got want desc
  if [ "$1" = "$2" ]; then ok "$3"; else
    no "$3"; printf '       got=[%s] want=[%s]\n' "$1" "$2"
  fi
}

# ---------------------------------------------------------------------------
# Fixture sandbox: fake HOME + project tree with skills across all assistants.
# ---------------------------------------------------------------------------
SANDBOX=$(mktemp -d "${TMPDIR:-/tmp}/sb-test.XXXXXX")
trap 'rm -rf "$SANDBOX"' EXIT

FHOME="$SANDBOX/home"
PROJ="$FHOME/work/proj"
NESTED="$PROJ/src/deep"
mkdir -p "$FHOME" "$PROJ" "$NESTED"

make_skill() { # dir name description [extra_body_line]
  _d=$1 _name=$2 _desc=$3 _body=${4:-Body line one.}
  mkdir -p "$_d/$_name"
  {
    printf -- '---\n'
    printf 'name: %s\n' "$_name"
    printf 'description: %s\n' "$_desc"
    printf -- '---\n'
    printf '%s\n' "$_body"
  } >"$_d/$_name/SKILL.md"
}

# Global skills (under fake HOME)
make_skill "$FHOME/.claude/skills" code-review "Review code changes"
make_skill "$FHOME/.config/opencode/skills" slides "Create and edit slides"
make_skill "$FHOME/.agents/skills" repo-map "Summarize repository structure"

# Built-in (Claude plugin) skill
make_skill "$FHOME/.claude/plugins/official/skills" session-report "Generate a session report"

# Project skills (in project root) — includes a duplicate name "slides"
make_skill "$PROJ/.opencode/skills" slides "Project slides skill"
make_skill "$PROJ/.claude/skills" lint-fix "Fix lint errors"

# Project skill discoverable only via upward walk from a nested dir
make_skill "$PROJ/.agents/skills" build-check "Check the build"

# Skill with no description -> body paragraph fallback
mkdir -p "$FHOME/.codex/skills/nodesc"
{
  printf -- '---\n'
  printf 'name: nodesc\n'
  printf -- '---\n'
  printf 'Fallback description from body.\n'
} >"$FHOME/.codex/skills/nodesc/SKILL.md"

# Skill dir whose name contains spaces / specials
make_skill "$FHOME/.claude/skills" "weird name" "Has spaces"

# Skill whose description contains an ANSI escape (must be neutralized)
mkdir -p "$FHOME/.config/opencode/skills/evil"
{
  printf -- '---\n'
  printf 'name: evil\n'
  printf 'description: clean%bRED text\n' '\033[31m'
  printf -- '---\n'
  printf 'body%b\n' '\033[0m'
} >"$FHOME/.config/opencode/skills/evil/SKILL.md"

run() { # run from NESTED with fake HOME; args...
  ( cd "$NESTED" && HOME="$FHOME" NO_COLOR=1 "$SB" "$@" )
}

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------
LIST=$(run --list)

assert_contains "$LIST" "code-review" "global claude skill discovered"
assert_contains "$LIST" "slides" "opencode skill discovered"
assert_contains "$LIST" "repo-map" "agents/standard global skill discovered"
assert_contains "$LIST" "session-report" "built-in plugin skill discovered"
assert_contains "$LIST" "lint-fix" "project claude skill discovered"
assert_contains "$LIST" "build-check" "project skill found via upward walk from nested dir"
assert_not_contains "$LIST" "[claude" "assistant label has no brackets"
assert_contains "$LIST" "[project ]" "project scope label rendered"
assert_contains "$LIST" "[global  ]" "global scope label rendered"
assert_contains "$LIST" "[built-in]" "built-in scope label rendered"
assert_contains "$LIST" "weird name" "skill name with spaces listed"
assert_contains "$LIST" "Fallback description from body." "description body fallback works"

# .agents/skills is shared (OpenCode + Codex) -> labeled "standard", not "codex".
REPO_LINE=$(printf '%s\n' "$LIST" | grep 'repo-map')
assert_contains "$REPO_LINE" "standard " ".agents/skills labeled standard"
assert_not_contains "$REPO_LINE" "codex" ".agents/skills not labeled codex"
# .codex/skills stays attributed to codex.
NODESC_LINE=$(printf '%s\n' "$LIST" | grep 'nodesc')
assert_contains "$NODESC_LINE" "codex " ".codex/skills still labeled codex"

# Duplicate name "slides" appears as two entries (project + global)
DUP=$(printf '%s\n' "$LIST" | grep -c 'slides ' || true)
if [ "$DUP" -ge 2 ]; then ok "duplicate skill name shown as separate entries"; else
  no "duplicate skill name shown as separate entries"; printf '       count=%s\n' "$DUP"
fi

# Ordering: project entries come before global entries
PROJ_LN=$(printf '%s\n' "$LIST" | grep -n '\[project ' | head -n1 | cut -d: -f1)
GLOB_LN=$(printf '%s\n' "$LIST" | grep -n '\[global  ' | head -n1 | cut -d: -f1)
BUILT_LN=$(printf '%s\n' "$LIST" | grep -n '\[built-in' | head -n1 | cut -d: -f1)
if [ -n "$PROJ_LN" ] && [ -n "$GLOB_LN" ] && [ "$PROJ_LN" -lt "$GLOB_LN" ]; then
  ok "ordering: project before global"
else
  no "ordering: project before global"; printf '       proj=%s glob=%s\n' "$PROJ_LN" "$GLOB_LN"
fi
if [ -n "$GLOB_LN" ] && [ -n "$BUILT_LN" ] && [ "$GLOB_LN" -lt "$BUILT_LN" ]; then
  ok "ordering: global before built-in"
else
  no "ordering: global before built-in"; printf '       glob=%s built=%s\n' "$GLOB_LN" "$BUILT_LN"
fi

# --no-color output must not contain ESC
case "$LIST" in
  *$'\033'*) no "--no-color output contains no ESC" ;;
  *) ok "--no-color output contains no ESC" ;;
esac

# In color mode the skill name is cyan (ESC[36m) and the assistant is grey
# (ESC[90m); --no-color stays plain.
CLIST=$( cd "$NESTED" && HOME="$FHOME" "$SB" --list )
if printf '%s' "$CLIST" | grep -q $'\033''\[36m'; then
  ok "color mode colors the skill name cyan"
else
  no "color mode colors the skill name cyan"
fi
if printf '%s' "$CLIST" | grep -q $'\033''\[90m'; then
  ok "color mode colors the assistant grey"
else
  no "color mode colors the assistant grey"
fi

# Environment-variable extra paths (colon-separated, with empty segments)
EXTRA="$SANDBOX/extra1"
EXTRA2="$SANDBOX/extra2"
make_skill "$EXTRA" custom-one "Custom skill one"
make_skill "$EXTRA2" custom-two "Custom skill two"
ELIST=$( cd "$NESTED" && HOME="$FHOME" NO_COLOR=1 \
  SKILL_BROWSER_OPENCODE_PATHS="$EXTRA::$EXTRA2:" "$SB" --list )
assert_contains "$ELIST" "custom-one" "env colon path segment 1 discovered"
assert_contains "$ELIST" "custom-two" "env colon path segment 2 discovered (empty segments ignored)"

# No-skills case -> troubleshooting hints, no crash
EMPTY_HOME="$SANDBOX/empty"
mkdir -p "$EMPTY_HOME/blank"
NOSK=$( cd "$EMPTY_HOME/blank" && HOME="$EMPTY_HOME" NO_COLOR=1 "$SB" --list )
assert_contains "$NOSK" "No skills discovered." "no-skills prints troubleshooting"
assert_contains "$NOSK" "Troubleshooting:" "no-skills includes troubleshooting header"

# --help
HELP=$(run --help)
assert_contains "$HELP" "Usage: skillz" "help shows usage"
assert_contains "$HELP" "--no-color" "help documents --no-color"
assert_contains "$HELP" "SKILL_BROWSER_CLAUDE_PATHS" "help documents env config"
assert_contains "$HELP" "read-only" "help states read-only safety"

# Unknown flag -> exit 2 + stderr error
ERR=$(run --bogus 2>&1)
RC=$?
assert_eq "$RC" "2" "unknown flag exits 2"
assert_contains "$ERR" "unknown option: --bogus" "unknown flag error message"
assert_contains "$ERR" "Usage:" "unknown flag prints usage"

# Positional argument -> exit 2
ERR2=$(run somequery 2>&1)
RC2=$?
assert_eq "$RC2" "2" "positional argument exits 2 (no initial query support)"
assert_contains "$ERR2" "unexpected argument: somequery" "positional argument error message"

# Preview mode: metadata + bounded excerpt, ESC stripped
BIGSKILL="$FHOME/.config/opencode/skills/big"
mkdir -p "$BIGSKILL"
{
  printf -- '---\n'
  printf 'name: big\n'
  printf 'description: Big skill\n'
  printf -- '---\n'
  i=1
  while [ "$i" -le 100 ]; do printf 'line %d\n' "$i"; i=$((i + 1)); done
} >"$BIGSKILL/SKILL.md"

PV=$( HOME="$FHOME" "$SB" __preview opencode global big directory "$BIGSKILL/SKILL.md" )
assert_contains "$PV" "Skill: big" "preview shows skill name"
assert_contains "$PV" "Assistant: opencode" "preview shows assistant"
assert_contains "$PV" "Scope: global" "preview shows scope"
assert_contains "$PV" "Excerpt: first 40 lines" "preview shows excerpt header"
assert_contains "$PV" "line 1" "preview includes start of body"
assert_not_contains "$PV" "line 100" "preview does not include far-down content"
# Excerpt = exactly the first 40 lines of the file (frontmatter + body).
ECOUNT=$(printf '%s\n' "$PV" | awk 'f{c++} /Excerpt: first 40 lines/{f=1} END{print c+0}')
assert_eq "$ECOUNT" "40" "preview excerpt bounded to exactly 40 file lines"

# Preview strips ESC from file content
PVE=$( HOME="$FHOME" "$SB" __preview opencode global evil directory \
  "$FHOME/.config/opencode/skills/evil/SKILL.md" )
case "$PVE" in
  *$'\033'*) no "preview strips ESC from skill content" ;;
  *) ok "preview strips ESC from skill content" ;;
esac

# Preview of unreadable file degrades gracefully
PVU=$( HOME="$FHOME" "$SB" __preview claude global ghost directory "$SANDBOX/does-not-exist/SKILL.md" )
assert_contains "$PVU" "unable to read skill file" "preview handles unreadable file"

# bat integration: with color on (trailing flag 1) and bat present, the excerpt
# is syntax-highlighted (ANSI). Without bat, the test is skipped.
BAT=$(command -v bat 2>/dev/null || command -v batcat 2>/dev/null || true)
if [ -n "$BAT" ]; then
  PVB=$( HOME="$FHOME" "$SB" __preview opencode global big directory "$BIGSKILL/SKILL.md" 1 )
  case "$PVB" in
    *$'\033'*) ok "color preview uses bat (syntax-highlighted ANSI)" ;;
    *) no "color preview uses bat (syntax-highlighted ANSI)" ;;
  esac
else
  ok "bat not installed (bat preview test skipped)"
fi
# Plain preview (no color flag) never emits ANSI, regardless of bat presence.
PVP=$( HOME="$FHOME" "$SB" __preview opencode global big directory "$BIGSKILL/SKILL.md" )
case "$PVP" in
  *$'\033'*) no "plain preview (no color flag) strips ANSI" ;;
  *) ok "plain preview (no color flag) strips ANSI" ;;
esac

# ---------------------------------------------------------------------------
# Key map (shown via '?')
# ---------------------------------------------------------------------------
KM=$("$SB" __keymap)
assert_contains "$KM" "Cycle scope filter" "keymap lists scope filter"
assert_contains "$KM" "Cycle assistant filter" "keymap lists assistant filter"
assert_contains "$KM" "ctrl-o" "keymap lists open key"

# ---------------------------------------------------------------------------
# Reload filtering (backs the f/a fzf binds)
# ---------------------------------------------------------------------------
# Scope filter: with scope=project, only project rows survive.
RST=$(mktemp -d "${TMPDIR:-/tmp}/skillz-st.XXXXXX")
printf 'project' >"$RST/scope"
RL=$( cd "$NESTED" && HOME="$FHOME" "$SB" __reload none "$RST" 0 )
assert_contains "$RL" "[project ]" "reload scope=project keeps project rows"
assert_not_contains "$RL" "[global  ]" "reload scope=project excludes global rows"
assert_not_contains "$RL" "[built-in]" "reload scope=project excludes built-in rows"
rm -rf "$RST"

# Assistant filter: with assist=standard, only standard rows survive.
RST2=$(mktemp -d "${TMPDIR:-/tmp}/skillz-st.XXXXXX")
printf 'standard' >"$RST2/assist"
RL2=$( cd "$NESTED" && HOME="$FHOME" "$SB" __reload none "$RST2" 0 )
assert_contains "$RL2" "repo-map" "reload assist=standard keeps standard skill"
assert_not_contains "$RL2" "code-review" "reload assist=standard excludes claude skill"
rm -rf "$RST2"

# Cycling advances and persists the axis state.
RST3=$(mktemp -d "${TMPDIR:-/tmp}/skillz-st.XXXXXX")
( cd "$NESTED" && HOME="$FHOME" "$SB" __reload scope "$RST3" 0 ) >/dev/null
assert_eq "$(cat "$RST3/scope")" "project" "reload scope advance writes 'project'"
( cd "$NESTED" && HOME="$FHOME" "$SB" __reload scope "$RST3" 0 ) >/dev/null
assert_eq "$(cat "$RST3/scope")" "global" "reload scope advance cycles to 'global'"
rm -rf "$RST3"

# ---------------------------------------------------------------------------
# Doctor diagnostics
# ---------------------------------------------------------------------------
DHOME="$SANDBOX/dhome"
DSK="$DHOME/.config/opencode/skills"
mkdir -p "$DSK"
make_skill "$DSK" good "A good skill"                 # healthy
mkdir -p "$DSK/missingmd"                             # missing SKILL.md
mkdir -p "$DSK/badfm"; printf 'not frontmatter\nbody\n' >"$DSK/badfm/SKILL.md"  # invalid
mkdir -p "$DSK/nodesc2"; printf -- '---\nname: nodesc2\n---\n' >"$DSK/nodesc2/SKILL.md"  # no desc
ln -s "$SANDBOX/no-such-target" "$DSK/brokenlink"     # broken symlink
DPROJ="$DHOME/proj"; mkdir -p "$DPROJ/.opencode/skills"
make_skill "$DPROJ/.opencode/skills" good "Project good"  # duplicate name "good"

DOUT=$( cd "$DPROJ" && HOME="$DHOME" NO_COLOR=1 "$SB" --doctor ); DRC=$?
assert_contains "$DOUT" "missing SKILL.md" "doctor reports missing SKILL.md"
assert_contains "$DOUT" "invalid frontmatter" "doctor reports invalid frontmatter"
assert_contains "$DOUT" "no description" "doctor reports missing description"
assert_contains "$DOUT" "broken symlink" "doctor reports broken symlink"
assert_contains "$DOUT" "duplicate name" "doctor reports duplicate name"
assert_contains "$DOUT" "ERROR" "doctor prints ERROR severity"
assert_eq "$DRC" "1" "doctor exits 1 when errors present"

# Doctor on a clean home: no problems, exit 0.
CHOME="$SANDBOX/chome"
mkdir -p "$CHOME/.config/opencode/skills"
make_skill "$CHOME/.config/opencode/skills" solo "Solo skill"
COUT=$( cd "$CHOME" && HOME="$CHOME" NO_COLOR=1 "$SB" --doctor ); CRC=$?
assert_contains "$COUT" "No problems found" "doctor clean home reports no problems"
assert_eq "$CRC" "0" "doctor clean home exits 0"

# ---------------------------------------------------------------------------
printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
