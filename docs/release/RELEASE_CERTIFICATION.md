# Forge Your Obby — Release Certification (Sprint 05A)

**Recommendation: NOT CERTIFIED for public launch**

Static inspection and deterministic harness results are insufficient for public launch without Studio multiplayer/runtime, purchase, analytics delivery, and SoftLaunchReady=true on a private place.

---

## Identity

| Field | Value |
|-------|-------|
| Baseline commit | `de75f2c` (`checkpoint/sprint04-retention`) |
| Pre-cert checkpoint | `checkpoint/pre-release-certification` → `de75f2c` |
| Candidate commit | `checkpoint/sprint05a-release-candidate` (code remediations landed in `2518099`) |
| Candidate checkpoint | `checkpoint/sprint05a-release-candidate` |
| Branch | `feat/phase6-progression-and-ux` |
| Feature freeze | Active — defect remediation / tests / docs / release safeguards only |
| Public deploy | **Not authorized / not performed** |

---

## Files changed (Sprint 05A)

- `src/shared/ArchitectRecognition.luau` — Legendary integrity (verified+manual+clears; no GuestCompletions-alone)
- `src/shared/GameConfig.luau` — eligibility notes; LegendaryGuestCompletions deprecated for rank
- `src/client/ObbyHudChrome.luau` — Welcome Back must not open on weekly attrs alone
- `src/server/SoftLaunchGuard.server.luau` — forge alias remotes in REQUIRED_FUNCTIONS
- `tests/run_certification_tests.py` — deterministic harness (out of Rojo tree)
- `tests/studio/MANUAL_RUNTIME.md` — Studio procedures
- `docs/release/*` — this pack

---

## Commands executed and results

| Command | Result |
|---------|--------|
| `git tag checkpoint/pre-release-certification de75f2c` | PASS — tag created |
| `rojo sourcemap default.project.json -o /tmp/fyo-sourcemap.json` | PASS — sourcemap written |
| `rojo build default.project.json -o /tmp/fyo-cert.rbxlx` | PASS — ~892KB place built |
| `rojo build … /tmp/fyo-cert2.rbxlx` (post-fix) | PASS |
| Python static scan (strict headers, remotes, requires) | PASS — 41 `.luau` files, all `--!strict`; all Remotes mentioned on server |
| `python3 tests/run_certification_tests.py` | **PASS — 26/26** |
| `selene` / `luau-analyze` / `stylua` | **NOT EXECUTED** — tools not installed on host |
| Studio playtest / multi-client | **NOT EXECUTED** — no Studio runtime from Cursor |
| Roblox analytics Creator Hub verification | **NOT EXECUTED** |
| Marketplace test purchases | **NOT EXECUTED** |
| Performance MicroProfiler capture | **NOT EXECUTED** |

---

## Tests summary

| Status | Count | Notes |
|--------|-------|-------|
| PASS | 26 | Deterministic harness (`tests/run_certification_tests.py`) |
| FAIL | 0 | Harness |
| BLOCKED | Many runtime rows | See `TEST_MATRIX.md` |
| NOT EXECUTED | Studio/runtime/analytics/monetization/perf/mobile | Required for certification |

---

## Defects identified

| ID | Sev | Summary | Status |
|----|-----|---------|--------|
| P1-05A-01 | P1 | Legendary via GuestCompletions alone / clears without architecture | **Resolved** — require verified+manual+CompLifeClears (floor on attempts+PB) |
| P1-05A-02 | P1 | Welcome Back always opened because WeeklyObjTotal always synced | **Resolved** — weekly alone cannot open banner |
| P1-05A-03 | P1 | ApplyLaneTemplate minted recognition without manual place | **Resolved** — ManualPlace gates construction evidence |
| P2-05A-01 | P2 | SoftLaunchGuard omitted forge alias remotes | **Resolved** — aliases listed |
| P2-05A-02 | P2 | PlacementDiagnostics=true + sample rate 1 (soft-launch volume) | Open — leave for private soft-launch; disable before public |
| P2-05A-03 | P2 | Challenge respond burned invite before recipient auth | **Resolved** |
| P2-05A-04 | P2 | ChallengePromptOpen silent drop | **Resolved** |
| P3-05A-01 | P3 | Forgemaster overlaps Apprentice via verified+manual (solo path) | Deferred — intentional; balance proposal only |
| P3-05A-02 | P3 | Legendary still farmable by one ally with 12 clears on verified course | Deferred balance — unique-runner metadata would be new retention mechanic |

No confirmed P0 (data loss / auth bypass / init failure) found in static security pass; full remote abuse playtest **NOT EXECUTED**.

---

## Remaining release blockers

1. SoftLaunchReady=true with live StoreCatalog product/gamepass IDs (RequireLiveProducts).
2. Studio first-session FTUE runtime PASS.
3. Multiplayer guest terminal / challenge / spectate runtime PASS.
4. Persistence soak (session lock, reconnect, offline mutation) on isolated DataStore.
5. Monetization ProcessReceipt private-place test PASS.
6. Analytics delivery confirmation in Creator Hub (not local LogCustom calls).
7. Mobile viewport pass on phone + tablet.
8. Performance baseline on low-end mobile (measured, not estimated).

---

## Performance measurements

**NOT EXECUTED.** No frame-time, memory, remote traffic, or rebuild duration numbers were captured. Do not treat estimated performance as measured.

---

## Persistence evidence

| Check | Evidence | Status |
|-------|----------|--------|
| Fresh defaults + RetentionMeta/CompetitiveMeta/AnalyticsMeta hydrate | Code review `DataManager.reconcileProfile` | PASS (static) |
| Session lock kick <120s | Code review load path | PASS (static) |
| Offline mutation unverifies + revision bump + save-fail revert | Code review join accrual | PASS (static) |
| Weekly EnsureWeeklyWeek | Harness WEEK-01..04 | PASS |
| Rank MaxRank monotonic | Harness REC-10 | PASS |
| Runtime DataStore soak | — | NOT EXECUTED |

DataStore key: `ForgeYourObby_PlayerData_v1` (+ legacy `ForgeYourObby_V1` import). Use a **separate Studio place / test universe** for destructive failure tests — never production player profiles.

---

## Analytics delivery evidence

Local `AnalyticsTracker.LogCustom` / ClientMetric allowlist review: **static PASS**.  
Published private-place Creator Hub verification: **NOT EXECUTED**.

RustApplied while `Rust.Enabled=false`: static path returns 0 applied stacks → emit skipped — **PASS (static)**; confirm in Hub after offline soak with rust disabled.

---

## Manual Studio requirements

Follow `tests/studio/MANUAL_RUNTIME.md` and `TEST_MATRIX.md`. Minimum for re-certification attempt:

1. Fresh alt account FTUE → HeavyPushGate → verify.
2. Two-client guest clear/wipe/abandon + challenge + rematch + spectate.
3. Offline leave ≥ MinSeconds → return → SIM/OFFLINE labeling + unverified after mutation.
4. SoftLaunchGuard output SoftLaunchReady=true.
5. One test Developer Product receipt (Roblox test) + duplicate delivery.
6. Creator Hub custom events spot-check for ActivationLoop_v2 / ArchitectRankEarned / WeeklyObj*.

---

## Rollback instructions

```bash
git checkout checkpoint/pre-release-certification
# or
git reset --hard checkpoint/sprint04-retention   # only if explicitly authorized
```

Rojo: reconnect Studio to the rolled-back tree; do not publish.

---

## Release recommendation

**NOT CERTIFIED.**

Zero open P0/P1 in code after 05A remediations, but core gameplay, multiplayer, persistence soak, purchases, analytics delivery, mobile, and SoftLaunchReady were **not runtime-validated**. Public launch remains blocked until the gate in `RELEASE_CHECKLIST.md` is green.
