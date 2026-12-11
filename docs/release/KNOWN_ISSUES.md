# Known Issues — Release Candidate

Last updated: Sprint 05A (post `de75f2c` remediations).

Severity: **P0** blocker · **P1** major · **P2** minor · **P3** enhancement.

---

## Open

| ID | Sev | Area | Description | Mitigation / next step |
|----|-----|------|-------------|------------------------|
| OPEN-01 | P1* | Release gate | SoftLaunchReady may remain false until all StoreCatalog Ids are live (`RequireLiveProducts`) | Publish products; confirm SoftLaunchGuard print |
| OPEN-02 | P1* | Runtime | No Studio multiplayer / FTUE / persistence soak executed in 05A | Run `tests/studio/MANUAL_RUNTIME.md` |
| OPEN-03 | P1* | Analytics | Delivery not verified in Creator Hub | Private place + Hub custom events |
| OPEN-04 | P1* | Monetization | ProcessReceipt not exercise-tested | Roblox test purchases only |
| OPEN-05 | P1* | Mobile/Perf | No measured frame/memory on low-end devices | MicroProfiler + phone playtest |
| OPEN-06 | P2 | Config | `SoftLaunch.PlacementDiagnostics=true` + sample rate 1 | Acceptable for soft-launch; set false / lower sample before public |
| OPEN-07 | P3 | Recognition | Forgemaster via verified+manual overlaps Apprentice (solo-friendly) | Intentional; optional later: require HeavyPushGate only |
| OPEN-08 | P3 | Recognition | Legendary still reachable with one cooperating clearer (12 CompLifeClears on verified course) | Balance: unique-runner counters (new meta — post-freeze) |
| OPEN-09 | P3 | Docs | README tip commit hash may lag branch tip | Update on release |

\*Treated as release blockers until runtime-validated even if not code defects.

---

## Resolved in Sprint 05A

| ID | Sev | Description | Fix |
|----|-----|-------------|-----|
| P1-05A-01 | P1 | Legendary via GuestCompletions alone / clears without architecture | `ArchitectRecognition.EvaluateRank` requires verified+manual+clears |
| P1-05A-02 | P1 | Welcome Back opened for every post-FTUE player (weekly attrs always present) | Banner opens only on offline/gift/comp/rematch/rank&gt;Apprentice |
| P1-05A-03 | P1 | `ApplyLaneTemplate` minted recognition from auto-built segments | Construction evidence gated on `AnalyticsMeta.V2.ManualPlace` |
| P2-05A-01 | P2 | SoftLaunchGuard missing forge alias remotes | Added `StartForgeRecipe` / `ClaimCompletedForge` |
| P2-05A-03 | P2 | `RespondCourseChallenge` burned invites before recipient auth | Auth before consume |
| P2-05A-04 | P2 | `ChallengePromptOpen` allowlisted but never emitted | Emit branch added |

---

## GuestCompletions semantics (reference)

- **Incremented** only on real-player guest clear royalty flush (`ObbyService` owner credit).
- **Not** incremented by NPC visitor royalties (`NpcLaneCleared` analytics only).
- **Not** used for Architect Legendary after 05A (royalty/mastery unlocks only).
- **CompLifeClears** is the recognition clear signal (also real guests only).

---

## Apprentice / Forgemaster overlap

Forgemaster is granted by HeavyPushGate **or** (CourseVerified ∧ HasManualPiece). A verified manual course therefore skips remaining at Apprentice. This is intentional solo progression, not a VIP grant. Rank never decreases.
