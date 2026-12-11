# P0 Asset Integrity — ServerStorage Props & Related Warnings

**Empty-world init:** runtime-verified **RECOVERED** (`WorldZones parts=299`, `SoftLaunchReady=true`).  
**Full decorative asset restoration:** still **OPEN** (optional place-file art; not in Git).

Rojo remains on **localhost:34872** (do not disconnect unnecessarily).

---

## 1. Did the seven props exist in the original functional place?

| Asset | Role | In Git / Rojo build? | Status |
|-------|------|----------------------|--------|
| QuarryArch | Quarry landmark | No | Optional; procedural arch if absent |
| StoneArchway | QuarryArch alias | No | Optional |
| StylizedRock | Meadow/quarry dress | No | Optional |
| ForgeCanopy | Gym framing | No | Optional |
| PlazaAnvil | Legacy hub monument | No | Optional; superseded by GrandForge when WorldIdentity loads |
| StylizedBush | Meadow scatter | No | Optional; see Hat mismatch |
| StonePillar | Plaza pillars | No | Optional |

Introduced as **optional** ServerStorage templates in `f95ed5e` (“place-file art, not Rojo”) with **procedural fallbacks**. Missing-prop warnings therefore **predate** the empty-baseplate incident and are **expected** when kits were never imported (or were lost from the Studio place file).

They are **not** required for SoftLaunchReady or core gameplay.

---

## 2. Place backups & version history

| Source | Contains these Models? |
|--------|-------------------------|
| `backups/incident-p0/*.rbxlx` | **No** — Rojo code builds only |
| `forge-your-obby-code-20261211.zip` | **No** — source tree only |
| Git history | **No** mesh/Model binaries |

**Recoverable only from:** Roblox Studio **place Version History** (cloud) or a local `.rbxl`/`.rbxlx` the owner saved **with** ServerStorage kits. Cursor cannot access Creator Hub version history.

---

## 3. Did Rojo remove them?

`default.project.json` maps `ServerStorage` with **`$ignoreUnknownInstances: true`** only (no `$path` wipe of contents). Rojo **does not sync** these kits into Git and **should not delete** existing ServerStorage Models on connect.

If kits disappeared, likely causes:

1. Playing / publishing a place that never had them (or an older draft).  
2. Manual delete / new Baseplate place.  
3. Restoring a code-only `.rbxlx` export without place-file art.

Not caused by the P0 WorldBuilder hang itself.

---

## 4. `StylizedBush (Hat)` type mismatch

WorldBuilder only accepts **`Model` or `BasePart`**. A Toolbox **`Hat`** named `StylizedBush` is listed in ServerStorage children but **ignored** as a template → counted missing → procedural bush used.

**Fix (owner, in Studio — no AI redesign):** replace with a real Model:

1. Delete or rename the Hat.  
2. Import / paste a bush **Model**, name it exactly `StylizedBush`.  
3. Play once; Output should list it under props found.

---

## 5. WorldIdentityBuilder vs PlazaAnvil fallback

After recovery, Output should show either:

- `[WorldBuilder] WorldIdentityBuilder loaded — GrandForge path available` → GrandForge used (PlazaAnvil kit not required), or  
- `WorldIdentityBuilder missing… PlazaAnvil fallback` → legacy anvil path.

With `parts=299` and no reported identity-missing warn in the recovery evidence, **GrandForge path is the expected outcome** when Rojo sync includes `WorldIdentityBuilder`. Re-check Output on next Play for the new explicit print.

---

## 6. `rbxassetid://203785492` asset-type warning

- **Not present** in `GameConfig` or any repo Luau reference.  
- Documented earlier (Dec 10 mobile session) as Studio/place ContentId noise (“Asset type does not match requested type”), often Lighting/Sky/core leftovers.  
- SoftLaunch already treats related VFX pack gaps as warn-only.  
- **No code restore available** — ignore unless it spam-loops every action; then inspect place Lighting/Sky for that ContentId in Studio Properties.

---

## Owner restore checklist (original art only)

1. Studio → **File → Version History** (or cloud place versions) → open a revision that still had ServerStorage kits.  
2. Copy Models named exactly as in the table into **current** place `ServerStorage`.  
3. Fix `StylizedBush` Hat → Model.  
4. Keep Rojo connected; Play → confirm `props found` lines and no wrong-type warn.  
5. Do **not** publish publicly until you choose to.

---

## Classification

| Item | Status |
|------|--------|
| Empty grey baseplate / WorldBuilder init | **RECOVERED** (runtime verified) |
| Optional ServerStorage decorative kits | **OPEN** — not in Git; restore from place history if desired |
| Core plaza / quarry / gym / progression | Procedural path **functional** without those kits |
