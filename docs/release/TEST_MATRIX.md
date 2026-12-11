# Test Matrix — Sprint 05A

Every row has exactly one status: **PASS** / **FAIL** / **BLOCKED** / **NOT EXECUTED**.

Harness rows executed via `python3 tests/run_certification_tests.py` (2026-12-11).

---

## A. Build & dependency

| ID | Test | Status | Notes |
|----|------|--------|-------|
| BLD-01 | Rojo sourcemap | PASS | `/tmp/fyo-sourcemap.json` |
| BLD-02 | Rojo build rbxlx | PASS | `/tmp/fyo-cert.rbxlx` ~892KB |
| BLD-03 | All modules `--!strict` | PASS | 41/41 |
| BLD-04 | Remotes folder contract vs SoftLaunch REQUIRED_* | PASS | Aliases added 05A |
| BLD-05 | Selene lint | NOT EXECUTED | Tool absent |
| BLD-06 | Luau analyze | NOT EXECUTED | Tool absent |
| BLD-07 | SoftLaunchReady=true in Studio | NOT EXECUTED | Needs live catalog IDs |

---

## B. Deterministic harness

| ID | Test | Status |
|----|------|--------|
| REC-01..10 | Architect recognition + integrity | PASS |
| WEEK-01..04 | UTC week + rollover | PASS |
| COMP-01..04 | Revision vs lifetime + classify | PASS |
| RUST-01..02 | Rust feature flag multipliers | PASS |
| HYDR-01..02 | RetentionMeta hydrate | PASS |
| UI-01..03 | Welcome Back gate logic | PASS |

---

## C. Persistence (Studio / isolated DataStore)

| ID | Test | Status |
|----|------|--------|
| PER-01 | Fresh profile creation | NOT EXECUTED |
| PER-02 | Legacy V1 migration | NOT EXECUTED |
| PER-03 | AnalyticsMeta / CompetitiveMeta / RetentionMeta round-trip | NOT EXECUTED |
| PER-04 | Session lock concurrent login | NOT EXECUTED |
| PER-05 | Autosave interval | NOT EXECUTED |
| PER-06 | Disconnect during placement + rollback | NOT EXECUTED |
| PER-07 | Save failure rollback | NOT EXECUTED |
| PER-08 | BindToClose flush | NOT EXECUTED |
| PER-09 | Offline mutation unverifies + revert on save fail | NOT EXECUTED |
| PER-10 | Weekly rollover across week boundary | NOT EXECUTED |
| PER-11 | Recognition persists across rejoin | NOT EXECUTED |

---

## D. First-session / FTUE

| ID | Test | Status |
|----|------|--------|
| FTUE-01 | Profile init + spawn orientation | NOT EXECUTED |
| FTUE-02 | Starter course clear | NOT EXECUTED |
| FTUE-03 | Mine → craft Anvil → train → Heavy Push | NOT EXECUTED |
| FTUE-04 | HeavyPushGate place + upgraded verify | NOT EXECUTED |
| FTUE-05 | Guide survives death/respawn | NOT EXECUTED |
| FTUE-06 | Guide survives disconnect/reconnect | NOT EXECUTED |
| FTUE-07 | Completion time measurement | NOT EXECUTED |
| FTUE-08 | Welcome Back hidden while FtueStep&lt;5 | PASS (static/harness UI-01) |

---

## E. Building & racing

| ID | Test | Status |
|----|------|--------|
| BLD-R-01 | Standard / ability / moving / turn / mutation / mastery place | NOT EXECUTED |
| BLD-R-02 | Material deduct + rollback on save fail | NOT EXECUTED |
| BLD-R-03 | Feedback only after auth confirm | NOT EXECUTED |
| BLD-R-04 | Arena dress no shortcuts | NOT EXECUTED |
| BLD-R-05 | Checkpoints / PB / bounty | NOT EXECUTED |

---

## F. Multiplayer

| ID | Test | Status |
|----|------|--------|
| MP-01 | Guest start/clear/wipe/abandon | NOT EXECUTED |
| MP-02 | Duplicate terminal per RunId | NOT EXECUTED |
| MP-03 | Owner/runner departure | NOT EXECUTED |
| MP-04 | Owner edit mid-run → revision | NOT EXECUTED |
| MP-05 | Lifetime vs revision counters | NOT EXECUTED |
| MP-06 | Challenge accept/decline/expire/cooldown | NOT EXECUTED |
| MP-07 | Rematch same-server only | NOT EXECUTED |
| MP-08 | Spectate enter/exit camera restore | NOT EXECUTED |
| MP-09 | Friend presence quest labeling | NOT EXECUTED |
| MP-10 | Solo showcase NPC not advancing Comp*/recognition | NOT EXECUTED |

---

## G. Retention

| ID | Test | Status |
|----|------|--------|
| RET-01 | Rank eligibility matrix | PASS (harness) |
| RET-02 | Rank monotonic / persist | PASS static + harness; runtime NOT EXECUTED |
| RET-03 | VIP separate from earned rank | NOT EXECUTED |
| RET-04 | Weekly idempotency | PASS (harness) |
| RET-05 | Welcome Back offline labeling | NOT EXECUTED |
| RET-06 | Rust disabled multipliers | PASS (harness + static) |
| RET-07 | Offline mutation invalidates verify | PASS (static); runtime NOT EXECUTED |
| RET-08 | Legendary farm GuestCompletions-alone | PASS (harness REC-06) |

---

## H. Security

| ID | Test | Status |
|----|------|--------|
| SEC-01 | VerifyCourse cannot force CourseVerified | PASS (static — advisory only) |
| SEC-02 | ClientMetric allowlist | PASS (static) |
| SEC-03 | Mine/train distance + cooldown | PASS (static) |
| SEC-04 | Challenge recipient authorization | PASS (static) |
| SEC-05 | ProcessReceipt idempotency | PASS (static) |
| SEC-06 | Controlled abuse playtest | NOT EXECUTED |

---

## I. Mobile / accessibility / performance / analytics / monetization

All rows: **NOT EXECUTED** (no device lab / MicroProfiler / Creator Hub / test purchases from this environment). See `tests/studio/MANUAL_RUNTIME.md`.
