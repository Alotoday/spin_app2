# Project handoff — Claude Code

> Long-term project memory, updated by the assistant after meaningful work. GitHub sync is **not** automatic. Never include secrets, credentials, raw chats or private user data.

## Project overview
- Project name:
- Repository / primary branch:
- Platforms / SDK versions:

## Current status
- Last verified working branch and HEAD:
- Main objectives / completed features:
- Active task and progress:
- Known issues and regressions:
- Pending Owner decisions:

## Decisions
<!-- One line each: YYYY-MM-DD — decision. The newest 8 lines load at session start. -->

## Architecture and contracts
- Key modules and purpose:
- API / database / security contracts that must not break:
- Relevant docs and test commands:

## Recent changes and proof
| Date | Task / outcome | Branch / commit | Tests actually run | Remaining risk |
| --- | --- | --- | --- | --- |
| 2026-12-07 | Project status audit; report at docs/BAO-CAO-HIEN-TRANG-DU-AN-2026-12-07.md | production @ f43bf70 (3 ahead of origin, unpushed) | flutter analyze: 42 issues, 0 error, 6 warning; flutter test: 52/52 pass (Flutter 3.38.9) | Release rewarded ad unit not configured server-side; iOS not configured; CLAUDE.md outdated |
| 2026-12-07 | Rewrote CLAUDE.md project section, .ai-team/backlog-bugs.md, backlog-features.md to match post-Firebase code | production @ f43bf70 (docs only, uncommitted) | None (docs only; facts checked by grep against lib/) | BUG-M6/M7/M10 not re-verified at runtime |
| 2026-12-07 | Fixed i18n keys (Stats/Customize/Home, Add_new→add_new) + removed 6 unused imports; .gitignore now ignores graphify-out/, .serena/, .mcp.json, signing secrets; 4 local commits f748b35, ad00605, 4fc0e2b, ae491e1 (repo-local git identity set) | production @ ae491e1, 7 commits ahead of origin, NOT pushed | flutter analyze: 36 issues, 0 error, 0 warning; flutter test: 52/52 pass | Push awaits Owner confirmation |
| 2026-12-07 | Committed handoff (67054d3) and pushed production to origin (59c7235..67054d3, no force) on Owner approval | production @ 67054d3 = origin/production | None new (last run: analyze 0 error/0 warning, test 52/52) | Release rewarded ad unit still unconfigured |
| 2026-12-07 | Committed handoff update (312c39b) and pushed (67054d3..312c39b, no force) | production @ 312c39b = origin/production | None new | Same next step as below |

## Next session
- Next task: Owner configures release Rewarded Ad Unit on AdMob/Admin; then re-check `POST /api/v1/config` (environment=release), rebuild with `tool/build_android_release.ps1`, upload to Play Console.
- Safe starting point and blockers:
- Commands or checks to repeat:

## Release / deployment
- Last known release and evidence:
- Production release authorized? No, unless Owner explicitly approves.
