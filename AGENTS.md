# Project Dustfall agent instructions

These instructions apply to the entire repository, including delegated work and resumed sessions.

## Before making changes

1. Read [docs/GAME_BIBLE.md](docs/GAME_BIBLE.md) and [README.md](README.md) in the checkout you will edit. Every coding agent must read both, even for a small fix.
2. Read the technical documentation relevant to the task. Follow links from the README and check the current implementation, configuration, Rojo mappings and tests. Use the starting points below.
3. Check `git status --short --branch`, `git log -5 --oneline` and the requested branch's remote head. The development branch is `feature/owner-admin-panel`. Preserve other work. Use an isolated worktree at the correct revision when the existing checkout contains unrelated changes.
4. Identify the production entry point and the behavior to preserve. A previous report or passing mock cannot establish what runs in Studio.

| Area | Start here |
|---|---|
| Startup, movement and camera | [Studio playtest](release/NEXT_STUDIO_PLAYTEST.md), [locomotion comparison](release/LOCOMOTION_COMPARISON.md) |
| HUD, menus and prompts | [Game Bible](docs/GAME_BIBLE.md#retro-lunar-workshop), [UI playtest](release/NEXT_STUDIO_PLAYTEST.md), [vacuum shop](docs/VACUUM_SHOP.md) |
| Cleaning and profiles | [Dust verification](release/MOVEMENT_AND_DUST_V2_VERIFICATION.md), [stress results](release/PERFORMANCE_STRESS_TEST.md), [persistence](docs/PERSISTENCE.md) |
| Progression and rewards | [Player journey](release/PLAYER_JOURNEY_VERIFICATION.md), [missions](docs/LUNAR_MISSIONS.md), [events](docs/LUNAR_EVENTS.md), [monetization](docs/MONETIZATION.md) |
| Construction and robots | [Base](docs/LUNAR_BASE.md), [robots](docs/CLEANING_ROBOTS.md) |
| Assets, audio and release | [Import checklist](release/ASSET_IMPORT_CHECKLIST.md), [release integration](release/RELEASE_INTEGRATION.md), [release tasks](release/RELEASE_TASKS.md) |

## Creative authority

The Game Bible is the authoritative record of creator-approved design decisions. It takes precedence over older handoffs, mockups, prior agent reports and names embedded in code. **Never change creative direction without explicit creator approval.** If a proposed change conflicts with the Bible, explain the conflict and obtain the creator's decision before implementing that change. Record approved changes in the Bible in the same work. Keep unapproved ideas and temporary engineering notes out of it.

Preserve the cozy cartoon lunar cleaning loop. Use Retro Lunar Workshop for UI. The legacy `LiquidGlassTheme`, `GlassComponents` and `LiquidGlassHUD` module names remain for compatibility. Reuse them and keep white button labels legible through every state.

## Recurring mistakes and how to prevent them

Keep this section current. When a recurring failure is confirmed, add or refine a short prevention rule with the production path or check that catches it. Prefer a regression test alongside the fix. Avoid speculative rules or a chronological changelog.

- **Old build tested by mistake.** Use the current Rojo project and the same gameplay SHA for build and serve. Archived installers, generated places and the edit history of an old report can point to obsolete code.
- **Claimed fixes missing on GitHub.** Review staged and untracked files. Check the actual committed diff. After an authorized push compare `git rev-parse HEAD` to `git ls-remote origin refs/heads/feature/owner-admin-panel`. Report a local commit or failed push accurately.
- **Headless success mistaken for native behavior.** Exercise real production modules, including delayed startup, replacement characters and cleanup. Check walking, spawn collision, input latency and layout on devices in Studio before claiming success. Label technical renders and estimates.
- **Missing or duplicated runtime assets.** Trace the loader, expected hierarchy, names, pivots and attachments. A local GLB or WAV still needs an authorized platform import. Keep fallbacks, never invent IDs, and avoid installing scripts alongside duplicate Rojo systems.
- **Stale sessions and duplicate rewards.** Keep authoritative actions on the server. Distinguish confirmed session loss from uncertain writes, preserve transaction identity across retries and test replay, departure and rejoin. Use isolated Studio stores. Preserve legacy masks and separate temporary event dust from permanent restoration.
- **Visual changes bypassing shared controls.** Exercise nested labels, active, disabled, focus and touch states. Check overlays on narrow screens. Luau treats zero as truthy, so test optional numeric outlines explicitly before hiding an icon fill.

## Before handoff

Run the relevant `tools/check_*.py` suites, Luau compilation and `rojo build default.project.json -o <temporary-output>.rbxlx` for code changes. Report failures, missing tools and remaining Studio checks. Keep unrelated edits out of the commit. Push only when authorized. Never merge into main or publish the Roblox experience without explicit creator approval.
