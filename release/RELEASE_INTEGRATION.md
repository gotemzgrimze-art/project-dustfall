# Release integration

Use the [pinned Studio playtest](NEXT_STUDIO_PLAYTEST.md) for the revision and the Rojo commands. The [asset checklist](ASSET_IMPORT_CHECKLIST.md) covers manual imports. The playtest can run using fallback art and silent cues.

## Dust recovery and rendering

- `DustLayer.client.luau` retains up to 1,024 records by version. A stale snapshot must have a complete queued suffix through the newest observed version. A gap, evicted record or oversized batch requires a newer snapshot. If the single RPC stalls, a payload-free request on DustChanges asks for a private DustRestored reply every 12 seconds while behind. Both paths use the same five-second server throttle. A stalled RPC can remain suspended, but retries do not spawn more RPCs.
- `DustService.sweepPath` keeps the 180,000 partial-cell cap and existing 4×4 masks. At capacity it can finish existing fragments and reuse a freed slot in another cell under the same brush. It commits only after finding 16 new eligible samples. Full eligible cells still use the compact bitmap. A narrow isolated pass can still stall when there are too few eligible samples or no slot can be released. Center the nozzle over nearby fresh dust or a remaining fragment.
- `DustPlanner` aborts oversized plans instead of returning incomplete traversal results. Above 18,000 mesh leaves or 4,096 fallback leaves, the renderer streams that face around the player using a 48, 32 or 24 stud radius until the next snapshot. Distant dust on that face can disappear or pop into view. The renderer never edits server coverage. The limits govern rebuilds, not total instances or GPU memory. Contoured cells can contain many triangles.
- `DustBackend` cancels superseded builds and releases staged resources. Wedge creation yields after at least 256 parts at a leaf boundary. Incremental edits remain synchronous. The surface sample cache rotates at 32,768 insertions.

## Preferences and save confirmation

The existing Settings page applies all nine choices immediately. `ClientPreferences` coalesces edits for 350 ms. `EconomyService.preferences` accepts only validated changes for the caller's ready profile. Missing or invalid saved fields use `SettingsModel` defaults. Old profiles need no rewrite on load.

The optional `settings` field shares the existing autosave, lease, transaction and close paths. A change during a write remains dirty. If the profile would exceed 3,500,000 bytes, the server retries sizing with the previous settings so the optional edit cannot block progression. Settings pending can persist in that case. Leaving before an edit reaches the server can also lose that last edit.

Settings shows the last acknowledged profile write in UTC, including lease renewals. It also shows active saves, unavailable saves, pending preference edits and lost sessions. Wait for Settings pending to clear before testing rejoin.

## Configuration checks

Run from the repository root with Python 3 and Luau on PATH. Alternatively append `--luau-dir` and the directory containing the Luau executable.

```sh
python tools/check_release_config.py
```

This checks local manifest and checklist references, GLB headers, audio configuration, product and pass IDs, server-only owner configuration, the solo guard and Studio suffix. Empty slots are reported. For a fully configured build, first confirm Max Players is 1 in Creator Hub and check `print(game:GetService("Players").MaxPlayers)` in Studio. Then run the stricter check with the observed value.

```sh
python tools/check_release_config.py --strict --max-players 1
```

Strict mode expects every offer, every audio cue and the enabled owner panel to be configured. It will fail on the supplied defaults. The player count argument is a manual observation. The checker cannot query platform permissions, ownership, pricing, moderation or the live experience configuration.

| Manual setup | Source |
| --- | --- |
| Upload authorized audio and enter approved URIs | `src/moon/shared/AudioConfig.luau` |
| Configure the four optional cosmetic passes | `src/vacuum/server/CosmeticPassConfig.luau` |
| Confirm the Prismatic pass and three Coin product IDs against Creator Hub | `src/vacuum/shared/MonetizationConfig.luau` |
| Add only your numeric UserId to OwnerUserIds if admin access is wanted | `src/admin/server/AdminConfig.luau` |
| Keep SoloRelease enabled and StudioSuffix set to _Studio. Test alone in a separate test experience | `src/vacuum/shared/EconomyConfig.luau` |

No native Studio rendering, mobile profiling, network timing, cloud persistence, imports, purchases or uploads were verified here.

## Verification

Tested gameplay revision `c54409d33ef84e2fe6a73a43f0349e8faddb3636` on `feature/owner-admin-panel` based on `4aa99dc`. The subsequent handoff commit changes documentation only.

Rojo built `default.project.json`. Luau compiled all 250 files under src, tests, studio and tools. All 44 tools/check_*.py suites passed with engine and storage doubles where applicable. Reproduce the focused checks with the Luau executable directory substituted below.

```sh
python tools/check_preferences.py --luau-dir /path/to/luau
python tools/check_dust_visuals.py --luau-dir /path/to/luau
python tools/check_profile_stress.py --luau-dir /path/to/luau
python tools/check_persistence.py --luau-dir /path/to/luau
python tools/check_player_journey.py --luau-dir /path/to/luau
```

The tests recovered after a stalled RPC and one lost restore push. The 180,000-partial fixture occupied 1,141,203 bytes with the test encoder. Slot recycling credited one unit and zero on replay. A 65,536-hole face retained 1,059 and 1,338 nearby fallback leaves at two positions. These are logical counts from the test harness.

The normal configuration check passed for 163 local references. Separate negative checks rejected a supplied two-player limit and rejected strict mode with 30 silent cues, five disabled passes, three disabled products and an empty owner allowlist. These inputs do not verify the platform player limit.
