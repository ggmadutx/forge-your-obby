# Forge Your Obby

**Mine → Forge → Train → Obby** — a Roblox experience where you dig ore, craft gym gear, unlock movement abilities, and build trap-filled lanes for other players to race.

Branch tip: `feat/phase6-progression-and-ux` @ `de5a3db`  
Sync: Rojo (`default.project.json`) → Studio place file

---

## Fantasy in one line

Build a meaner course than your neighbors. Mining and training are **ammo** for lane pieces and abilities — not homework.

---

## Core loop

| Step | Where | What you do |
|------|--------|-------------|
| **Mine** | Ember Quarry (west) + explore landmarks | Swing veins for Fe / Ti / Obs; later Hardwood, Scrap, Magma, Frost, Aether |
| **Forge** | Iron Forge Gym + Ancient Forge queue | Craft Anvil / Squat / Tread / Core gear; blueprints cook on timers |
| **Train** | Gym stations | Reps raise Upper / Lower / Cardio / Core → unlock abilities |
| **Obby** | Your green Start Pad → gold Finish | Place pieces, race guests, earn trophies + creator royalties |

**FTUE teach path:** Place → Clear starter lane → Mine → Craft Anvil Dumbbells → Unlock Heavy Push → place Iron Gates.

---

## World (live coords — hub-and-spoke)

Do **not** move gameplay pads when dressing art.

| Zone | Approx origin | Role |
|------|---------------|------|
| Hub Plaza | `(0, 0, 0)` | Lanes, rivalry board, explore tour |
| Ember Quarry | `(-110, 0, -40)` | Early ores → gym + starter pieces |
| Iron Forge Gym | `(110, 0, -40)` | Craft / train / abilities |
| Hardwood Grove | `(-88, 0, 22)` | Mid mat → Conveyor |
| Scrap Yard | `(52, 0, 18)` | Mid mat → Sweeper |
| Magma Vent | `(-125, 0, -72)` | Late mat → Collapsing Magma |
| Glacier Outcrop | `(-135, 0, 8)` | Late mat → Glacier Slalom |
| Architect's Trial | `(0, 0, -56)` | Hard climb · mastery rewards |

Ring 2/3 expansion stays **locked** until retention says the hub is solved (`GameConfig.CtrScale.AllowRingExpansion = false`).

---

## Abilities (gym-earned — never free at spawn)

| Ability | Stat gate | Signature placeable |
|---------|-----------|---------------------|
| Heavy Push | Upper | Iron Gate |
| High Jump | Lower | Narrow Ledge |
| Air Dash | Cardio | Dash Gap |
| Brace / Ice Grip / Ground Pound / Wall Cling | Mid–late | Sweeper, Glacier, Magma, Wraparound |

Poses: procedural `AbilityPoseAnimator` by default (`rbxassetid://0` anim slots are intentional).

---

## Architecture (Rojo)

```
src/
  shared/   → ReplicatedStorage.Shared   (GameConfig SSOT, Remotes, types)
  server/   → ServerScriptService.Server (authority, DataStore, WorldBuilder)
  client/   → StarterPlayerScripts.Client (HUD, dock, input, VFX/SFX)
```

**Rules of the road**

- Never trust the client — validate remotes on the server.
- `GameConfig.luau` is the single source of truth for stats, pieces, prices, soft-launch flags.
- Bind world with `CollectionService` tags (`MineNode`, `GymStation`, `ObbyCheckpoint`, `ObbyObstacle`) — no deep Workspace path hardcodes.
- Persistence lives in `DataManager` only (session lock, retries, schema migrate, autosave + BindToClose).

---

## Soft-launch status

Concept-friction Phases **0–6** are in code:

| Phase | Goal | Shipped |
|-------|------|---------|
| 0 | Testers + metrics, no AAA art | Soft launch gate, live products |
| 1 | First 60s = run → want more | Starter stone lane, Start Pad spawn |
| 2 | Loud social | Visit/wipe toasts, rivalry board, Beat-PB holos |
| 3 | Fantasy matches progression | Explore mat copy, dock ★ gates, Iron Gate earn, merchant after FTUE |
| 4 | Micro-loop / session | 44px dock, unlock juice, one “while away” banner |
| 5 | Monetization = loop | Passes / Chaos / Boosts pitch; chaos server shouts |
| 6 | CTR readiness | Package B dress on current coords; thumb A/B after ~1000 DAU |

**Still ops (not more systems)**

1. Studio Play → Output `SoftLaunchReady=true`
2. Experience icon = middle “FORGE YOUR OBBY” logo
3. Keep **one** homepage thumbnail Active
4. Live publish smoke (FTUE + one real purchase)

---

## Monetization (loop fuel)

**Passes** — bigger plot, 2× ores, VIP royalties on *lanes you build*  
**Chaos** — Trophy Frenzy / Low-G Meteor = server moments (not quiet inventory)  
**Boosts** — starter ore pack (once), instant forge finish  

Receipts: single `ProcessReceipt`, idempotent `PurchaseId` tracking; paid chaos queued on `PendingPaidChaos` until the world event actually starts.

---

## Dev quick start

```bash
# from repo root
rojo serve
# → localhost:34872 — connect Roblox Studio Rojo plugin
```

Useful Output checks: SoftLaunchGuard checklist, CollectionService tags on nodes/stations, FTUE step advancing through Heavy Push.

---

## Studio tag / attribute cheat sheet

| Tag | Key attributes |
|-----|----------------|
| `MineNode` | `OreType` (string), `Mutation` (string?) |
| `GymStation` | `EquipId` (string), `OwnerUserId` (number?) |
| `ObbyCheckpoint` | `Order` (number), `PlotId` (string) |
| `ObbyObstacle` | `ObstacleType` (string), `RequiredAbility`?, `RequiredStat`? |

Player attributes (replicated): `FtueStep`, `Stat_*`, `Ability_*`, `Ore_*`, `LaneFails` / `LaneClears`, `VerifiedBestTime`, `StarterPackClaimed`, gamepass flags.

---

## Viral boxes to watch

1. **Session length** — micro-loop / dock / first clear  
2. **D1 return** — while-away / rust / weekly gift  
3. **Spend** — passes & chaos as loop moments  
4. **CTR** — Discover icon + single thumb until DAU supports A/B  

---

*Forge the course. Make them wipe.*
