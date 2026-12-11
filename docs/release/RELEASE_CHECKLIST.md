# Release Checklist — Soft Launch Gate

Public launch is **not authorized** until every required box is checked with evidence (Studio log, Hub screenshot, or harness output).

---

## Required (all must be true)

- [ ] Zero unresolved **P0** defects
- [ ] Zero unresolved **P1** defects (including runtime-validation gaps listed as blockers)
- [ ] SoftLaunchGuard `SoftLaunchReady=true` on target place
- [ ] First-session FTUE runtime PASS (fresh account)
- [ ] Building + racing representative pieces PASS
- [ ] Multiplayer guest terminals + challenges + spectate PASS (2+ clients)
- [ ] Persistence soak PASS on **isolated** DataStore (lock, reconnect, offline mutation)
- [ ] Monetization ProcessReceipt PASS (test purchases; idempotent redelivery)
- [ ] Analytics delivery PASS in Creator Hub (not only local calls)
- [ ] Mobile phone + tablet usable for FTUE, dock, place, browse, Welcome Back
- [ ] Performance acceptable on low-end mobile (**measured**)
- [ ] Rust experiment config confirmed (`Rust.Enabled=false` unless explicitly re-enabled)
- [ ] No public experience publish performed during certification

---

## Soft-launch configuration review

| Setting | Expected for private soft-launch | Public launch |
|---------|----------------------------------|---------------|
| `SoftLaunch.Enabled` | true | true until ops say otherwise |
| `SoftLaunch.RequireLiveProducts` | true | true |
| `SoftLaunch.HideUnpublishedProducts` | true | true |
| `SoftLaunch.PlacementDiagnostics` | true OK | prefer false |
| `Analytics.PlacementDiagSampleRate` | 1 OK for testers | lower (e.g. 0.05–0.2) |
| `Rust.Enabled` | false (05 retention experiment) | confirm product intent |
| `WeeklyArchitectObjectives.Enabled` | true | true |
| DataStore | `ForgeYourObby_PlayerData_v1` | same; never wipe prod |

---

## Pre-publish operator steps

1. Tag RC: `checkpoint/sprint05a-release-candidate`
2. Rojo sync → private test place only
3. Run SoftLaunchGuard; paste output into release notes
4. Complete `TEST_MATRIX.md` runtime rows
5. Update `RELEASE_CERTIFICATION.md` recommendation to CERTIFIED only if gate green
6. **Do not** publish public experience from this checklist alone

---

## Rollback

```bash
git checkout checkpoint/pre-release-certification
# Rojo re-serve; Studio reconnect
```

If DataStore corruption suspected: stop traffic, restore from Roblox DataStore versioning / prior place — do not run destructive scripts against production keys.
