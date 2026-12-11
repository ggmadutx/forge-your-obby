# Studio Manual Runtime Procedures

Cursor cannot drive Roblox Studio. Execute these on a **private test place** with an isolated DataStore (or Studio play solo / local server). Mark results into `docs/release/TEST_MATRIX.md`.

---

## 0. Setup

1. `rojo serve` from repo tip (or open built `.rbxlx`).
2. Connect Studio place mapped by `default.project.json`.
3. Use tester accounts only; never production player data.
4. Output window: confirm SoftLaunchGuard prints and `SoftLaunchReady`.

**Expected:** Remotes folder populated; no missing REQUIRED_FUNCTIONS errors.

---

## 1. First-session (FTUE-01..07)

**Account:** brand-new UserId.

| Step | Action | Expected |
|------|--------|----------|
| 1 | Join | Profile loads; FtueStep starts; no Welcome Back |
| 2 | Find Start Pad / arena | World identity dress; starter stones present |
| 3 | Clear starter course | Checkpoints sequential; own clear advances FTUE |
| 4 | Mine Iron | Distance + cooldown enforced; ores increase |
| 5 | Craft Anvil Dumbbells | Materials deducted; equip owned |
| 6 | Train Upper | Station reach check; Heavy Push unlocks |
| 7 | Place HeavyPushGate | CourseVerified false after place |
| 8 | Clear upgraded course | CourseVerified true; recognition may rise |
| 9 | Die / respawn | FTUE coach still correct |
| 10 | Leave + rejoin | FtueStep / segments / attributes restored |

Measure wall-clock for steps 1–8; **do not** lower thresholds to hit 5 minutes.

---

## 2. Building & racing (BLD-R-*)

Place one of each: platform, ability gate, moving, turn, mutated (after claim), mastery if unlocked, weekly piece if available.

**Expected:** ghost → pending → success toast only after server OK; failed save restores materials; dress parts `CanCollide=false` where intended; finish awards once.

---

## 3. Multiplayer (MP-*)

Two clients (A owner, B runner) same server.

| Case | Expected |
|------|----------|
| B starts on A StartPad | Guest attempt Comp* increments for A |
| B clears | Clear terminal once; GuestCompletions +1 for A; B weekly GuestClearOther |
| B wipes / abandons | Distinct counters; no clear credit |
| A places mid-run | B run abandoned/invalidated; revision bumps; lifetime Comp* kept |
| Challenge A→B | Accept teleports intent; decline/expire/cooldown work |
| Rematch | Only if A still on server |
| Spectate | Enter/exit restores camera |
| Friend quest | Presence reward copy; not clear reward |
| Solo | Showcase holograms; NPC royalties do **not** bump Comp* / GuestCompletions |

---

## 4. Retention (RET-*)

| Case | Expected |
|------|----------|
| Rank after verified+HeavyPush | ≥ Forgemaster |
| GuestCompletions grind without verify | Does **not** grant Legendary |
| Leave ≥ offline MinSeconds | Welcome Back shows SIM/OFFLINE; mutations → unverified |
| FtueStep&lt;5 | No Welcome Back |
| Mine/train with old RustStacks while Enabled=false | Full effectiveness (multiplier 1) |

---

## 5. Monetization

Use Roblox **test** purchases only.

1. Buy a live DevProduct once → grant + save.
2. Force redelivery / duplicate PurchaseId → PurchaseGranted, no double grant.
3. Cancel mid-prompt → no grant.
4. Rejoin → entitlements persist (gamepasses via ownership check).

---

## 6. Analytics (Creator Hub)

After a private session with real traffic:

Confirm events appear (names only; no user ids): `ActivationLoop_v2` / partial customs, `BuilderActivated`, guest terminal customs, `CourseEditedAfterGuest`, `SpectateStarted`, `ChallengeSent`, `ArchitectRankEarned`, `WeeklyObjProgress`, `ReturnSummaryShown`, placement diags if enabled.

Confirm **no** `RustApplied` while `Rust.Enabled=false` after an offline return.

Local `LogCustom` success alone is **not** delivery proof.

---

## 7. Mobile

Phone + tablet: FTUE text readable, dock targets ≥44px, lane browser scroll, challenge prompt, spectate EXIT, Welcome Back dismiss, ReducedEffects if configured.
