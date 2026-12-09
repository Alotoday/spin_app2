# Project handoff — Claude Code

> Long-term project memory, updated by the assistant after meaningful work. GitHub sync is **not** automatic. Never include secrets, credentials, raw chats or private user data.

## Project overview
- Project name: LuckyRound (spin_app2), package com.alotoday.luckyround
- Repository / primary branch: Alotoday/spin_app2, branch `production`
- Platforms / SDK versions: Android only; Flutter 3.38.9 / Dart 3.10.8; version 2.0.0+10

## Current status
- Last verified working branch and HEAD: production @ 8f254d7 = origin/production (pushed 2026-12-09)
- Main objectives / completed features: 2.0.0 rewrite per SPEC-APP + AdHub v2 config, points/ads caps/UMP, new UI and themes, custom wheels, history, share, telemetry, E2E
- Active task and progress: all 5 phases done; waiting on Owner inputs to release
- Known issues and regressions: none open from tests; iOS not configured
- Pending Owner decisions: real ad unit ids + privacy URL in config/app_release.json; AdHub hosting upload

## Decisions
<!-- One line each: YYYY-MM-DD — decision. The newest 8 lines load at session start. -->
2026-12-07 — Version 2.0.0+10 (Owner: live versionCode unknown, use 10).
2026-12-07 — Release ad unit ids + privacy URL come from config/app_release.json (left blank for Owner); release build fails if missing.
2026-12-07 — Use a newly created emulator only; never the 192.168.10.x adb devices.
2026-12-07 — Do not upload AdHub to hosting; Owner does it.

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
| 2026-12-08 | Phases 1–5 of the 2.0.0 update: 794b14f, 05eaff8, 95ef62d, 331b1ae, 26a3398, 47d92f2, ea567f7 | production @ ea567f7 (pushed 2026-12-09 with 8f254d7) | analyze: no issues; flutter test 95/95; integration test PASS (25 screenshots); real AdHub (XAMPP) maintenance/force/optional update/telemetry OK; in-place upgrade 1.0.1+2→2.0.0+10 keeps data; trial release AAB/APK built with test ids (not for upload) | Real ad ids/privacy URL missing; AdHub not hosted; Play upload pending |
| 2026-12-07 | Committed handoff update (312c39b) and pushed (67054d3..312c39b, no force) | production @ 312c39b = origin/production | None new | Same next step as below |

## Next session
- Next task: Owner fills config/app_release.json, hosts AdHub, then build with `tool/build_android_release.ps1` and upload the AAB to Play.
- Safe starting point and blockers: production @ ea567f7; blocked on Owner inputs above.
- Commands or checks to repeat: flutter analyze; flutter test; integration test per docs/BUILD.md §9.

## Release / deployment
- Last known release and evidence:
- Production release authorized? No, unless Owner explicitly approves.
