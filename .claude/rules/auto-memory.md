# Project memory

Two stores, never mixed:
- Semantic: `docs/AI-HANDOFF.md`, written by you: decisions, completed work, tests actually run, fixed bugs, blockers, next step. Reaches other machines only when the Owner commits it.
- Technical snapshot: branch, HEAD, changed-file count, written by a local hook outside the repo. No AI involved.

SessionStart injects a short summary. Read the full handoff only when the summary is not enough or before editing it. Verify branch and HEAD against Git before relying on notes.

Update the handoff in the same turn when the Owner states a decision or when work, a test result, a fix, a blocker or the next step changes. Put decisions under `## Decisions`, add one row per task under `## Recent changes and proof`, keep prior content, write facts only.

Leave every file unchanged when the Owner only asks, reads or explores. Project facts belong in the handoff, not in native auto memory.

Never store secrets, credentials, `.env` values, raw chat, transcripts or customer data. Never commit, push, pull, merge, reset or deploy unless the Owner asks.
