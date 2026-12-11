# P0 Incident — Empty Grey Baseplate Recovery

**Status: EMPTY-WORLD INIT = RUNTIME-VERIFIED RECOVERED** (`WorldZones parts=299`, `SoftLaunchReady=true`).  
**Decorative ServerStorage kits:** still OPEN — see `P0_ASSET_INTEGRITY.md`.  
**Incident checkpoint:** `checkpoint/incident-p0-empty-world` → `7b7da7b`  
**Hardened WorldBuilder:** `checkpoint/incident-p0-worldbuilder-hardened` / later tips

---

## Confirmed root-cause analysis (code)

The playable world is **procedurally built at runtime** by `WorldBuilder.server.luau` into `Workspace.WorldZones`. It is **not** stored as a full authored Workspace map in Git.

If `WorldBuilder` never reaches `buildWorldZones()`, Studio shows the default **grey Baseplate**. Client systems (FTUE, abilities, HUD) can still run — matching the recording (character + FTUE + sparse effects on an empty plate).

### Most likely failure mode

From Sprint 02A (`58faf54`) onward, `WorldBuilder` does:

```lua
require(script.Parent:WaitForChild("WorldIdentityBuilder"))
```

`WaitForChild` **without a timeout hangs forever** if `WorldIdentityBuilder` ModuleScript is missing from `ServerScriptService.Server` (incomplete Rojo sync, wrong place, or interrupted connect). The script never calls `buildWorldZones()` → empty grey world.

Supporting evidence:
- Snapshot zip `forge-your-obby-code-20261211.zip` includes a Sprint-02A-era `WorldBuilder` that **requires** identity APIs in the live tree, while that zip itself **omits** `WorldIdentityBuilder.luau` — a desync pattern that reproduces this hang.
- Visible grey Baseplate implies `baseplate.Transparency = 1` never ran (that line is inside `buildWorldZones`).

### Rojo contribution

| Factor | Assessment |
|--------|------------|
| `default.project.json` does not map Workspace content | World must be built by scripts; empty place + failed WorldBuilder = grey plate |
| `Server` path previously lacked `$ignoreUnknownInstances` | Can delete Studio-only siblings under `Server` on sync (not Workspace itself) |
| Live `rojo serve` on `:34872` | Must be connected to the **same** place being played |

Git does **not** contain Studio VFX packs or optional ServerStorage mesh kits; those are place-file assets. Core plaza/quarry/gym/lanes are procedural and recoverable from code.

---

## Revisions

| Rev | Role |
|-----|------|
| `863e4ff` | Pre-02A — WorldBuilder **without** WorldIdentity require (last simple world boot) |
| `58faf54` | **First risky revision** — adds hard `WaitForChild("WorldIdentityBuilder")` |
| `7b7da7b` | Incident baseline (pre-recovery hardening) |
| Recovery tip | Soft-require identity + xpcall + Rojo ignoreUnknownInstances |

Last **genuinely proven** functional runtime in this environment: **not re-verified here** (no Studio control). Last theoretically robust boot without identity dependency: **`863e4ff`**.

---

## Recovery changes applied

1. `WorldBuilder.server.luau` — timed identity load, PlazaAnvil fallback, xpcall around build, READY part-count log.
2. `default.project.json` — `$ignoreUnknownInstances` on Server/Workspace/ServerStorage/StarterPlayer to reduce destructive sync.

Sprint systems (FTUE, competition, recognition, etc.) preserved.

---

## Product owner — exact Studio verification (required to close)

Do **not** keep playtesting a broken empty plate. Perform this once:

1. Confirm Cursor `rojo serve` shows **Port 34872**.
2. In Studio: open the **Forge Your Obby** place (not a random Baseplate), Rojo plugin **Connect** → green / synced.
3. Explorer → `ServerScriptService.Server` must list **`WorldIdentityBuilder`** (ModuleScript) and **`WorldBuilder`** (Script).
4. Press **Play** (F5) — full server+client, not client-only.
5. Output must show:
   - `[WorldBuilder] Boot — loading modules…`
   - `[WorldBuilder] READY — WorldZones parts=N` with **N ≥ 50** (typically hundreds)
6. Workspace must contain **`WorldZones`** with HubPlaza / quarry / gym folders.
7. Baseplate should be invisible/non-colliding; meadow turf visible.

If Output shows `WorldIdentityBuilder missing after 8s` but READY still prints with parts ≥ 50 → world recovered via fallback.  
If FATAL traceback → paste the full Output block for the next fix.

**Place backup (code build, not Studio-authored art):** `backups/incident-p0/fyo-rc-*.rbxlx`

---

## Rollback

```bash
git checkout checkpoint/incident-p0-empty-world
# or
git checkout 7b7da7b
```

Then Rojo reconnect. Prefer recovering forward with the hardened WorldBuilder rather than rolling back all sprints.
