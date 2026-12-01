# Autosave and persistent progress

**Status: implemented and tested with isolated Luau engine/cloud doubles. Live Roblox DataStore, cross-server handoff, native shutdown timing and Studio gameplay are NOT TESTED.** No save system can guarantee unsaved RAM survives a hard server crash or a prolonged cloud outage.

## Existing system extended

The authoritative backend remains `EconomyService` + pure `CoinLedger` transformations, using the existing `DustfallPlayerData_v1` DataStore and `player_<UserId>` key. Studio retains the existing `_Studio` suffix to protect live accounts. There is no second player-data service or new DataStore.

`src/vacuum/shared/EconomyConfig.luau` is the central configuration:

- `AutosaveSeconds=60`: dirty gameplay snapshots are saved after about 60 seconds. Initial deadlines include a deterministic 0–12 second player-specific stagger. Subsequent successful critical writes naturally shift each profile's deadline.
- `RefreshSeconds=60`, `LeaseSeconds=180`: clean profiles still need a session-lock heartbeat. This is an intentional DataStore write even when gameplay did not change; it prevents competing servers taking the same profile.
- `MaxSaveAttempts=3`, retry delay 0.5 then 1 second (exponential, capped by `RetryMaxSeconds`). A failed batch remains dirty for the scheduler to retry; no callback grants defaults after a failed load.
- Both `StandardRead` and `StandardWrite` budgets are checked before `UpdateAsync`. Budget waiting and retries share `OperationTimeout=12` seconds. Roblox's own yielding request cannot be forcibly cancelled by Luau.
- `CloseTimeout=24`: leave/shutdown freezes new actions, captures inventory synchronously, waits for any in-flight operation and attempts a final flush/release. Shutdown flushes profiles concurrently. A failure logs **final save NOT confirmed**, retains the durable lease and never pretends to have saved.
- `MaxProfileBytes=3,500,000`: every candidate update is checked using native `HttpService:JSONEncode` before returning it to DataStore. Over-limit data is rejected, never truncated. `MaxStoredDust=1200` matches the largest implemented vacuum; increase deliberately with future equipment migrations.

Only one save can run per profile. The server keeps live collection, XP, mission progress, robot cargo and masks in memory. Collection does not send a DataStore request. Purchases, sales, equipment selection, mission rewards, milestone rewards and Developer Product receipts remain immediate atomic checkpoints through this same backend.

## Persisted data and load behavior

| System | Persisted fields / behavior |
| --- | --- |
| Coins | One balance, sale idempotency sequence, receipt grant history. No new balance. |
| Levels | Cumulative total XP and collection XP; level, strength and region eligibility are derived. |
| Vacuums | Owned regular IDs, selected regular ID, preferred premium ID as a **preference only**, and authoritative handheld inventory. |
| Premium | Receipt grants remain atomic and idempotent. Pass ownership is verified with the existing current-entitlement service; saved booleans never grant access. |
| Base | Existing ownership, purchased stages including Garage, building levels and expansion table remain preserved. |
| Robots | Ownership, level, collected/delivered lifetime counters and unbanked cargo. Battery/activity restart safely docked; no offline earnings. |
| Missions | Active contract, bounded progress, completed/claimed state; reward flags and currency/XP commit together. |
| Exploration | Clean Score/manual/robot totals, historical known totals, personal cleaned-cell masks, per-region restoration counts, construction exemptions and paid milestones. |
| Transient state | No particles, meshes, UI animation, current waypoint, robot route or offline simulation is saved. |

Load claims the existing profile with `UpdateAsync` and a random session token. A different live lease blocks the new session until release or expiry. Stale tokens cannot overwrite a newer owner. Missing legacy fields are initialized without deleting Coins, equipment, buildings or unknown fields. Malformed/future schemas fail closed; they are never replaced with defaults.

Respawning keeps the same memory inventory and profile. Rejoining restores unsold dust before selecting the saved vacuum. A premium preference is rechecked with Roblox. If entitlement is denied, the regular fallback may be **overfull**: earned dust is kept, collection is blocked, and normal selling can empty it.

## Inventory and sale reconciliation

Handheld storage persists as `{version=1, collected=<lifetime counter>, sold=<lifetime counter>}`. Stored Dust is their difference. These counters describe this authoritative inventory, not a second balance. Routine snapshots merge monotonically under the owned session.

A sale locks the live inventory, saves collected dust and all other dirty gameplay snapshots, then advances `sold` and Coins in ONE `UpdateAsync`. The durable sale sequence prevents repeated payout. If a response is lost after a commit, retries use the same sequence; if the player disconnects before the GUI clears, the final save cannot reduce the already committed `sold` counter. Rejoining restores zero sold cargo, not the stale on-screen amount.

Final release also records its session token. A lost release response can therefore be retried without reintroducing the old inventory or blocking a confirmed release. A newer session always takes precedence.

Concurrent close callers now share one operation result (`done`, `success`, `reason`). Registry removal is never evidence of save success. Failed closes retain the frozen account and inventory snapshot; the scheduler retries a bounded batch after `SaveRetrySeconds` while the server is running. Each waiter keeps the result of its original attempt even if a later retry succeeds. Completed results remain associated with that Player session through weak keys. Shutdown joins an in-flight close, or starts another attempt for a previously failed close. If the session token has been taken over, retries cannot overwrite the new owner; the failed frozen state remains quarantined in memory. A process exit still ends all memory retention.

## Full-Moon masks and size measurement

The current sphere has **1,572,864 logical cells**, divided into **6,144 chunks of 256 cells**. Each touched chunk stores a 64-character hexadecimal bit mask; untouched chunks have no entry. The renderer reconstructs from those logical masks, so unloading/recreating visual chunks cannot regrow saved dust.

The automated test constructs a completely cleaned current Moon and serializes the actual ledger-shaped profile. Independent Python JSON encoding measured **454,209 bytes**, including all 6,144 masks and fixture profile fields. This is below Roblox's documented **4,194,304-character per-key limit**. Native runtime serialization is additionally checked on every real write; the fixture measurement does not substitute for native serialization testing.

Because this Moon fits comfortably in one profile, separate chunk keys are unnecessary. A dirty profile writes the full atomic snapshot, including unchanged mask strings; there is no DataStore request per chunk or per cell. Only newly changed masks are recomputed, and only dirty gameplay snapshots trigger autosave. This deliberately trades a bounded ~454 KB worst-case snapshot for atomic consistency of cleaned cells, inventory, score, XP and rewards. It avoids cross-key partial-commit reconciliation entirely.

Old surface generations and unpruned receipt history remain preserved and may grow the profile beyond this current-Moon fixture. Runtime size guard fails safely before Roblox's limit. Monitor `ProfileBytes`; if future worlds or large histories approach the cap, add a versioned manifest/journal migration with interrupted-write reconciliation before enabling that content. Do not split keys ad hoc or prune acknowledged purchase IDs.

## Shared-world limitation

The actual game currently creates one shared Moon per server. Every profile's **personal masks persist**, and joining restores their union into that server's shared surface. A fresh server imports joining players' masks, not every account in the universe. Score and personal restoration milestones persist separately from the shared-world percentage. Separate player planets and globally synchronized restoration are not implemented by this save update. See [exploration semantics](LUNAR_EXPLORATION.md).

The targeted two-profile audit confirms that this is NOT private surface isolation. Joining A removes A's saved dust for B as well, and B cannot collect those cells again. Joining B unions B's mask without overwriting A's profile, and overlapping mask bits increase world totals only once. Only the winning live cleaner receives resources/score. Personal percentages represent attributed contribution, so they need not equal the visible shared surface. The safe future correction is a server-owned world identifier with a distinct dust state for each owned Moon; mask restoration and delta/snapshot replication must target that matching world. Client-only dust masking or copying the global union into every profile would break accounting. No planetary rewrite or data migration is performed by this audit.

Owned protected construction footprints persist as non-score restoration exemptions. This avoids an unreachable 100% milestone under a saved building. They grant no inventory, XP or Clean Score. Legacy totals with no historical cell locations remain totals; locations are not fabricated.

## Actual automated tests

Run `python3 tools/check_persistence.py --luau-dir /path/to/luau`. It executes production services with an isolated scheduler, DataStore, Marketplace and engine doubles:

- 60-second dirty saves and distinct staggered first deadlines; no writes while collecting before the deadline.
- Legacy migration preserving Coins/XP/equipment/base/robot cargo/unknown fields.
- Same-record inventory + XP + cleaned masks.
- Concurrent save rejection and collection during a yielding save.
- Both budgets at zero, bounded timeout, dirty retry after budgets return.
- Three lost committed sale responses, disconnect and reconnect without duplicate Coins/dust.
- Unsold dust surviving leave/rejoin and character respawn.
- Lost release response, lease contention, takeover and stale-writer rejection.
- Corrupt inventory fail-closed; oversized candidate rejected without replacing existing data.
- Complete-Moon serialization measurement and runtime byte guard.
- Premium preference reload with active trial vs denied entitlement, no saved-owned bypass, overfull cargo retained and sold 1:1.
- Actual registered BindToClose callback saving unbanked inventory/XP/masks and releasing sessions, with no offline earnings.

Existing economy, equipment, progression, missions, robots, Marketplace, gameplay, dust rendering, UI/lifecycle, storage feedback, base and Moon checks are also run. Headless pass results are not proof of native Roblox behavior.

## Synchronize and verify in Studio

1. Run `rojo serve default.project.json`, connect the Rojo plugin, synchronize while Play is stopped, then Play. Alternatively run the regenerated `studio/InstallLargeMoon.luau` in Edit-mode Command Bar. Keep one runtime installation.
2. Use a published isolated TEST experience; enable Studio API access there. Confirm `_Studio` records, never test destructive migrations on live accounts.
3. Collect visible dust, wait 60–72 seconds after joining or 60 seconds after the latest checkpoint. Inspect player `SaveStatus`, `LastSavedAt`, `ProfileBytes`, `CoinsReady` and `CleaningReady` attributes in server view.
4. Leave with unsold dust, rejoin another server: check the quantity, selected equipment, Score, XP, base, missions, robot cargo and the same visible cleaned holes. Respawn should change none of the balances.
5. Sell using both HUD and E collector. Confirm exact 1:1 Coins and zero dust after reconnect. In an isolated service-failure harness, check committed-response loss and retries.
6. Buy/equip regular equipment and build stages, then rejoin. Test a real configured premium entitlement, expiry/refund behavior and unbanked over-capacity dust without assuming a saved flag proves ownership.
7. Test normal server shutdown with several active profiles. Inspect logs for unconfirmed final saves and verify the next server waits for/reconciles session ownership.
8. Profile maximum-mask startup time, JSON cost, DataStore throughput and mobile dust reconstruction. Test native two-client streaming and high-latency service behavior.

A sudden process crash can lose gameplay since the last acknowledged checkpoint (normally up to roughly 60 seconds, longer during an outage). Interrupted save responses are reconciled idempotently; a prolonged outage beyond Roblox's shutdown window cannot be guaranteed away. This remains **code complete, live gameplay/cloud acceptance unverified**, not a claim of perfect crash consistency.

## Roblox API references

- [DataStore limits and budget/serialization rules](https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits).
- [Current DataStore request-budget enums](https://create.roblox.com/docs/reference/engine/enums/DataStoreRequestType).
- [Roblox player-data and purchasing guidance](https://create.roblox.com/docs/cloud-services/data-stores/player-data-purchasing).
