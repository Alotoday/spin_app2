#!/usr/bin/env bash
# Mac/Linux launcher. Requires Node.js and Claude Code. Without the starter on this machine,
# hooks committed in the repo still run; toolkit skills and Serena stay off.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STARTER_HOME="${CLAUDE_STARTER_HOME:-$HOME/Dev/tools/project-manager}"
command -v node >/dev/null 2>&1 || { echo '[ERROR] Node.js required' >&2; exit 1; }
command -v claude >/dev/null 2>&1 || { echo '[ERROR] Claude Code required' >&2; exit 1; }
EXTRA=()
if [[ -f "$STARTER_HOME/bootstrap.cjs" ]]; then
  node "$STARTER_HOME/bootstrap.cjs" "$ROOT" || exit $?
  while IFS= read -r line; do EXTRA+=("$line"); done < <(node "$STARTER_HOME/launch-args.cjs" "$ROOT" --lines --with-settings)
else
  echo "[NOTE] Starter not found at $STARTER_HOME; memory hooks only, no toolkit skills."
  # Hooks normally come from .claude/settings.json; --settings only covers an unmerged project.
  if ! grep -q 'auto-memory.cjs' "$ROOT/.claude/settings.json" 2>/dev/null && [[ -f "$ROOT/.claude/auto-memory.settings.json" ]]; then
    EXTRA=(--settings "$ROOT/.claude/auto-memory.settings.json")
  fi
fi
cd "$ROOT" || exit 1
claude ${EXTRA[@]+"${EXTRA[@]}"}
code=$?
node "$ROOT/.claude/hooks/auto-memory.cjs" launcher-exit </dev/null || :
exit "$code"
