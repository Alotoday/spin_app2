# Tool router

Use the fewest tools the task needs; never run them all. For every row below except the first, invoke the listed tool first, even when the answer looks obvious. If a tool is unavailable, say so and continue with Read and Grep.

| Task | Use |
|---|---|
| Question, reading | Read/Grep only |
| Architecture of a large or unfamiliar source | `graphify update .` then `graphify query "..."` to orient; Serena to confirm symbols |
| Edit existing code | `impact-check` with Serena `find_referencing_symbols`, then edit, then `regression-gate` |
| New feature | `agent-skills:spec-driven-development` if unclear, then `safe-implement` |
| App or Flutter UI | `ui-ux-pro-max` |
| Landing or marketing page | `design-taste-frontend`. If it is not in your skill list, begin your reply by telling the Owner it is opt-in: `node D:\Dev\tools\project-manager\bootstrap.cjs . --enable pm-taste` |
| Bug, wrong behavior, failing test | `agent-skills:debugging-and-error-recovery` |
| Domain terms, module design | `domain-modeling`, `codebase-design` |
| Ending important work, changing machine | `session-handoff` |
| Task across two or more areas, whole-project review, many files | `orchestrate`, which decides whether to use subagents. Otherwise work alone |

Graph output is a hint, not proof: Dart call edges are missing. Serena is read-only here; edit with Edit. Do not enable Superpowers, Ponytail, Caveman, Claude-Mem or Beads hooks without Owner approval.
