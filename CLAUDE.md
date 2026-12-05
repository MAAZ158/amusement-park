# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Thrilltopia: a Roblox amusement park with a zoo and a café, in the cloud place "asghar ali mubarak park" (placeId `91473036122303`). This repo holds the scripts (`src/`), Blender/FBX sources for custom models, and snapshots. There is no build, lint or test suite. Code is checked by running the place in Studio.

**The live game is the cloud place, not any local file.** `amusement park game.rbxl` is an old copy with only the first 5 rides, so don't use it. Most of the world (maps, rides, models, animations) exists only in Studio. `place/Thrilltopia-models.rbxm` is a snapshot of the built world. Before inspecting or editing, confirm the open Studio instance reports placeId `91473036122303` (`list_roblox_studios` / `get_connected_instances`).

The owner prefers planning first: present a plan and wait for a go-ahead before changing the game or running mutating Luau in Studio. Read-only inspection is fine. Never delete or overwrite things in the live place without confirming.

## Project rules

- Thrilltopia is a **multiplayer** Roblox amusement park. Design for many players at once, and never trust the client.
- **Every RemoteEvent/RemoteFunction is validated on the server:** check argument types, check value ranges, and enforce per-player cooldowns. Don't act on client-supplied positions, prices, damage or identities without checking them.
- **Vehicles need deliberate network ownership** (karts, golf carts, bumper cars, and so on). Decide per vehicle whether the driver's client or the server simulates it, and set it with `SetNetworkOwner` explicitly. Don't leave it to automatic assignment.
- **UI is mobile-first.** Lay it out for small touch screens first (scale-based sizing, large touch targets, no keyboard-only controls), then check that it works on desktop.
- **Write a plan and wait for approval before big changes.** This applies to new systems, refactors and anything that touches the live place.
- **Blender assets are low-poly and cartoony,** exported as FBX facing -Z. Earlier kart FBX imports came in facing +Z and needed a 180° turn, so check the facing after every import.

## Rojo (scripts only)

`default.project.json` maps `src/` to services: `ReplicatedStorage`, `ServerScriptService`, `ServerStorage`, `StarterGui` and `StarterPlayer.StarterPlayerScripts`. Tools are pinned in `rokit.toml` (rojo 7.7.1, wally).

```powershell
wally install             # first: installs ProfileStore into ServerPackages/ (gitignored; the first run clones the wally index and is slow)
rojo build -o test.rbxl   # validate the project file, then delete test.rbxl (*.rbxl is gitignored)
rojo serve                # then click Connect in the Rojo panel in Studio (Plugins tab)
```

File naming follows Rojo: `X.lua` is a ModuleScript, `X.server.lua` is a Script, `X.client.lua` is a LocalScript. A script with children becomes a folder with `init.*.lua` (see `ServerScriptService/ZooAI`, `SnowZoneController`).

Things that are easy to get wrong:
- **Sync is one-way (repo to Studio).** On connect, Rojo overwrites any mapped script that differs. Before connecting, check that `src/` is at least as new as Studio, or newer work gets rolled back. This happened with `Foods.lua`.
- **`$ignoreUnknownInstances` does not cascade into `src/` subfolders.** Any `src/` folder that also holds Studio-only children needs an `init.meta.json` with `"ignoreUnknownInstances": true`, or Rojo deletes those children. See the `ZooAI`, `ZooAnimations`, `ZooAIShared`, `ZooAnimGen` and `SettingsGui` metas. `SettingsGui` also sets `"className": "ScreenGui"` because it is a ScreenGui in Studio, not a folder.
- **Don't add new `src/` files while Rojo is connected.** Rojo creates duplicate instances instead of adopting existing ones. Disconnect, add the files, then reconnect so the initial sync matches by name.
- Only scripts are mirrored. Properties such as `Disabled` (for example `RinkSkates`, `SnowballThrow`) are not.
- To pull Studio's version of a script into `src/` (when Studio is ahead), the `robloxstudio` MCP can export scripts. Studio's HTTP access to localhost is blocked, so don't try to POST sources out. `.rbxm` exports plus `rojo build` to `.rbxlx` is a workable way to bulk-extract sources.

## Architecture

Scripts are grouped by feature. Client/server pairs communicate through RemoteEvents created at runtime.

- **Rides and attractions** are each one `ServerScriptService/*Controller.server.lua` (coaster, ferris wheel, carousel, drop tower, bumper cars, water park, surf, snow zone). They share path or physics modules in `ReplicatedStorage`: `CoasterPath`, `SlidePaths`, `BumperCarDrive`, `HockeyPhysics`.
- **Go-kart racing** is `KartRace` (server: lobby, race, AI, items) and `KartClient` (UI, driving, HUD). `KartDrive` and `KartTrack` are shared in `ReplicatedStorage`, and the AI uses the same drive module as players. The design notes are in `gokart-plan.md`. Kart models come from `blender/karts/*.fbx` and are uploaded as Model assets (4 karts).
- **Economy and food:** `ServerStorage/ParkMoney`, `Foods` and `ParkNPC` (NPC builder and animator, also used by zoo staff and visitors). `FoodShop`, `ParkVisitors` and `ParkTickets` are the server scripts that use them. The café (`CafeServer`, `CafeClient`, `CafeMenu`) extends `Foods.Menu`, so `Foods.lua` holds both the park and café menus.
- **Player data:** `ServerStorage/PlayerData` is a thin wrapper over ProfileStore (Wally package in `ServerScriptService.ServerPackages`). It does session locking, autosave and shutdown saves. Nothing else touches ProfileStore. `ParkMoney` keeps the saved coin balance in sync with `leaderstats.Coins`, so all coin changes should go through `ParkMoney`. Studio uses the store `PlayerData_Test`. The plan for coins, the streak and the kart skin shop is in `progression-plan.md`. Built from it: `DailyStreak` (7-day streak, `ClaimDaily`, day 7 also gives a 50% discount token), `ShopServer` (`ShopRequest`, skin prices from `ReplicatedStorage/KartCatalog`), kart ownership checked in `KartRace`'s `"kart"` action, and race/Bumper Battle payouts.
- **Zoo AI** (`ServerScriptService/ZooAI`): the server `Framework` picks weighted activities per animal, from the species modules in `ZooAI/Species`. It writes a JSON `PlanJson` attribute (path plus timed clips) about 2.5 times a second. **Clients simulate the movement locally** in `StarterPlayerScripts/ZooAnimalMover` and `ZooAnimPlayer`, with no position streaming. Plans use `ReplicatedStorage/ZooAIShared/PlanMath`, and clip durations come from `ReplicatedStorage/ZooAnimations/Manifest`. Habitats only run while a player is within about 300 studs. Add a new behaviour by adding a Species module. Some animals are unrigged store models and get procedural body motion only.
- **Zoo features:** `ZooStaff` (NPC routines), `ZooVisitor` and `ZooVisitorClient` (info, feed and photo prompts), `ZooSoundscape`, `ZooFacts`.
- `ServerStorage/ZooAnimGen` holds the animation-generator modules that were used in Studio to build the animation data under `ReplicatedStorage.ZooAnimations` (about 200k objects in the live place, not in the repo).

## Zoo animal asset pipeline (Blender to Roblox)

Animals are built by headless Blender scripts in `zoo_animals/scripts` (`zookit.py` is the shared kit, `common.py` holds the scale and helpers, and each species has its own script). The pipeline is: build `.blend`, export FBX, upload through Open Cloud, then load into Studio.

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" -b --factory-startup --python zoo_animals/scripts/<animal>.py
```

- The Blender MCP runs in safe mode (no exec or file access), so run Blender headless as above. `scripts/export.py -- tiger` exports the tiger, because its script doesn't export itself.
- Models face -Z, with scale baked at export (`SCALE = 0.028` in `common.py`). Never resize a skinned MeshPart in Studio, because the skin explodes.
- Textures upload as a Decal, and the returned image id goes in `MeshPart.TextureID`. Model and image ids are recorded in `zoo_animals/asset_manifest.json`. Update it after every re-upload.
- Uploads use the `robloxstudio` MCP `upload_asset`. It reads `ROBLOX_OPEN_CLOUD_API_KEY` and `ROBLOX_CREATOR_USER_ID` from the user's Claude config. Never type or display the key.
- Imported kart FBX quirks: meshes face +Z, rim children come in with Y and Z swapped, colours are lost, and extra karts get `.002` name suffixes.

## Repo notes

- `.gitignore` excludes `backups/`, `amusement park/`, `.claude/`, `*.rbxl`, `*.mp3` and `*.pdf`. Studio-state backups are kept in `backups/` and `zoo_animals/backups/`, so they aren't in git.
- Studio gotchas from the zoo work: set `Attachment.WorldPosition` after parenting, and ProximityPrompts only show when on camera, so tests must aim the camera.
- `ServerStorage.AssetTest` holds leftover candidate-asset test models and nothing in the game uses it. Moderated or permission-blocked audio ids there only produce Output noise.
- Expected Output noise in Studio: the `ControlLayoutV1` DataStore message (Studio API access is off) and a failed load of asset 203785492 that comes from Roblox's own UI.
