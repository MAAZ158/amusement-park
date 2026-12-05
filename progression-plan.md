# Progression Plan (draft, waiting for approval)

Nothing in the repo or the live place has been changed except this file. This plan is based on reading `ServerStorage/ParkMoney.lua` and the scripts that call it.

## 1. What exists today

- **`ParkMoney`** (`src/ServerStorage/ParkMoney.lua`) holds coins as an `IntValue` called `Coins` inside the player's `leaderstats` folder. The balance is **not saved**. Every join starts at `START_COINS = 200`.
- `ParkMoney.FREE = true` turns everything free: tickets, rides and food cost nothing, `setup()` creates no leaderstats, and `spend()` always returns true. The flag is mirrored to `ReplicatedStorage` attribute `FreeMode`, and `ParkHUD` hides the coin panel while it is true.
- Prices are `TICKET_PRICE = 50`, `RIDE_PRICE = 10`, `FOOD_PRICE = 5`. Café items cost 5 to 14 (`ReplicatedStorage/CafeMenu.lua`).
- **Coins are changed in several places, not just through `ParkMoney`:**
  - `CafeServer` does `coins.Value -= price` and a refund `coins.Value += price`.
  - `FoodShop` also edits `coins.Value` directly.
  - `ParkTickets`, `RideSeats` and `FerrisWheelController` go through `spend`, `payForRide` and `give`.
- **Rewards exist only for two mini-games.** `HockeyServer` pays 30 for a win and 10 for playing. `IceDodgeball` pays 25 and 5. Both call `ParkMoney.give`.
- `KartRace` and the Bumper Battle (`BumperCarController`) pay nothing. They only show messages such as "You won the Bumper Battle!".
- **Kart choice:** the four karts are `ReplicatedStorage.KartModels.{Blaze, Frost, Lime, Royal}` (Order 1 to 4). In `KartRace`, the `"kart"` remote action accepts any model name, with no ownership check.

## 2. Goals

1. Coins and unlocks persist between sessions and servers, with no duplication and no lost data.
2. Coins are turned on with low prices, so a new player can enjoy the park right away.
3. Races and mini-games pay coins, validated on the server.
4. A 7-day login streak gives a daily reward.
5. A kart skin shop sells Blaze, Frost, Lime and Royal, and the server decides what a player owns and can use.

## 3. Persistence: DataStore with session locking

**New module `ServerStorage/PlayerData.lua`.** It is the only code that touches DataStore. Other scripts talk to `ParkMoney`, and `ParkMoney` talks to `PlayerData`.

**Record (one key per player, `Player_<UserId>`):**
```
{
  version = 1,
  coins = 0,
  ownedKarts = { Blaze = true },
  equippedKart = "Blaze",
  streak = { day = 0, lastClaimUtcDay = 0 },
  lock = { jobId = "...", placeId = ..., time = <os.time> },
  stats = { races = 0, wins = 0 }
}
```
- A `version` field plus a small `migrate()` step makes later changes safe.
- A **template of defaults** is merged in on load, so new fields appear for old players.

**Session locking (one server owns a player at a time):**
- On join, call `UpdateAsync`. If `lock.jobId` is empty, expired (older than 5 minutes), or equals this server's `game.JobId`, claim it by writing our `jobId` and the current time. Otherwise another server still owns the player.
- If another server owns it, **retry for up to about 20 seconds** with short waits (the old server is probably saving on leave). If it is still locked, **kick the player with a "please rejoin" message.** Never load the record without the lock.
- While the player is in the game, a heartbeat save refreshes `lock.time` every 60 seconds, so a crashed server's lock expires.
- On leave and on shutdown, one final `UpdateAsync` saves the data and **clears the lock** (only if the stored `jobId` is still ours).
- The record is held in a server-side table `profiles[player]`. Reads and writes use that table, never the DataStore.

**Retries:**
- Every DataStore call goes through one `retry()` helper: pcall, then wait and retry on failure with exponential backoff (1s, 2s, 4s, 8s, up to 5 attempts), then log a warning. Throttling errors back off longer.
- Autosave every 60 seconds, **staggered per player** so saves don't all fire together.
- If the **load** fails after all retries, the player plays with **temporary data that is never saved**, and sees a "Progress not loaded, coins won't be saved" notice. This prevents wiping a good save with an empty one.

**`BindToClose`:**
- `game:BindToClose` saves every player in parallel (spawn per player, then wait until all finish or about 25 seconds pass), and clears each lock.
- In Studio (`RunService:IsStudio()`), the same path runs, and the save is skipped unless Studio API access is enabled.

**Studio note:** Output already shows `StudioAccessToApisNotAllowed ... ControlLayoutV1`. Studio API access is off, so for tests it must be enabled (Game Settings → Security). `PlayerData` uses a **test DataStore name in Studio** (for example `PlayerData_Test`) so test runs never touch live player data.

**Why not ProfileService:** it solves the same problem, but pulling in a third-party module adds a dependency. If you prefer it, the plan stays the same, and `PlayerData` becomes a thin wrapper around it. Your call.

## 4. Turning coins on with low prices

**Single place for money.** All coin changes go through `ParkMoney` (`spend`, `give`, plus a new `balance`). The two scripts that edit `Value` directly (`CafeServer` and `FoodShop`) are switched to the `ParkMoney` calls. The `leaderstats.Coins` value stays as a **read-only mirror** for the HUD and leaderboard, written only by `ParkMoney`. The real balance lives in the profile.

**Turning it on:** set `ParkMoney.FREE = false`. The flag stays as a kill switch, so everything can go back to free in one line.

**Proposed starting prices (easy to change later):**

| Item | Now | Proposed |
|---|---|---|
| Start coins | 200 | 100 (first join only) |
| Park ticket | 50 | 10 |
| Ride fare | 10 | 2 |
| Food (stalls) | 5 | 2 |
| Café items | 5 to 14 | 3 to 8 |
| Kart skins | n/a | see section 7 |

The ticket is kept at 10 so the entry prompt still works, and a new player keeps most of their 100 coins for rides, food and the first skin.

**Safety:** `spend` is atomic. It checks the balance and subtracts in one step with no yield between the check and the change, so two prompts firing in the same frame can't overspend. `give` and `spend` ignore non-integer, negative or non-finite amounts.

## 5. Coin rewards for races and mini-games

All rewards are **paid by the server from server-side results**. No remote carries an amount.

| Activity | Reward |
|---|---|
| Kart race | 1st: 40, 2nd: 25, 3rd: 15, finish: 8. Only real players, only if they finished, and a cap of 1 payout per player per race. |
| Ice hockey | existing 30 (win) and 10 (play), unchanged |
| Ice dodgeball | existing 25 and 5, unchanged |
| Bumper Battle | winner 20, played 5 |
| Trash can | existing 2, unchanged |

- **Anti-abuse for races:** pay only players who were in the race for its full length, and give nothing for races that never started or were cancelled. Races with only AI racers pay nothing. Race payouts happen once, at the results step in `KartRace`, behind a `paid` flag on the racer.
- Existing reward code in hockey and dodgeball only gets its calls routed through `ParkMoney.give`, which now persists.
- Rewards show the existing "+N coins" toast (`ParkNotify`).

## 6. 7-day login streak

- **Server-driven, UTC.** `day = floor(os.time() / 86400)`. On join (after load):
  - If `lastClaimUtcDay == today`: already claimed, nothing to do.
  - If `lastClaimUtcDay == today - 1`: streak continues, `day += 1`.
  - Otherwise: the streak resets to day 1.
- Rewards: day 1: 10, day 2: 15, day 3: 20, day 4: 25, day 5: 30, day 6: 40, **day 7: 75 coins plus a bonus** (for example a discount token for a skin). After day 7 the streak loops to day 1.
- **Claiming is a button**, not automatic, so players see it. A new RemoteEvent `ClaimDaily` is **validated on the server**: the player must have a loaded profile, today must not already be claimed, and the call is rate limited to one per 2 seconds. The reward comes from the server's own table, and the client sends nothing but the request.
- The server tells the client the current streak state through attributes on the player (`StreakDay`, `CanClaimDaily`) so the UI never trusts its own clock.
- Grace period: none in v1 (a missed day resets). We can add one skip-per-week later if you want.

## 7. Kart skin shop (Blaze, Frost, Lime, Royal) with server-side validation

**Catalogue** in a new shared module `ReplicatedStorage/KartCatalog.lua`: `{ id = "Blaze", name, price, order }`. The client reads it for display only. The server uses its own copy for every decision.

| Skin | Price |
|---|---|
| Blaze | free (default, owned by everyone) |
| Frost | 60 |
| Lime | 60 |
| Royal | 150 |

**Purchase flow (new `ShopRequest` remote, server-validated):**
1. Check the player has a loaded profile.
2. Check `type(skinId) == "string"` and that the id exists in the catalogue (never trust a price from the client).
3. Check the player doesn't already own it.
4. Per-player cooldown (0.5 seconds) and an "in progress" lock, so double taps can't double-charge.
5. `ParkMoney.spend` with the server price. On failure send a toast ("Not enough coins").
6. On success add to `ownedKarts`, **force a save right away**, and tell the client (attribute `OwnedKarts` on the player, plus a toast).
- If the save fails after all retries, the purchase **stays in memory** and the autosave keeps retrying, which is safer than refunding after the player has already used it.

**Equip (the existing `"kart"` action in `KartRace`):** it now also requires `ownedKarts[arg]`. An unowned or unknown name is ignored (it already checks that the model exists). The lobby entry and `KartChoice` attribute only ever hold an owned skin.

**Vehicles:** this plan doesn't change how karts are simulated, so the existing network ownership setup stays as is.

**UI (mobile-first):** extend the existing kart picker in `KartClient` with a price tag and a lock on unowned karts, plus a Buy button. Large touch targets, scale-based sizing, and no keyboard-only controls. The coin balance and the daily-reward button live in the existing HUD (`ParkHUD`), also sized for phones.

## 8. Files that would change

**New**
- `src/ServerStorage/PlayerData.lua`: DataStore, session lock, retries, autosave, `BindToClose`.
- `src/ReplicatedStorage/KartCatalog.lua`: skin ids, names, prices.
- `src/ServerScriptService/ProgressionServer.server.lua`: daily streak, `ClaimDaily` and `ShopRequest` remotes, player attributes.
- `src/StarterPlayer/StarterPlayerScripts/ProgressionClient.client.lua`: daily reward button and shop UI helpers (or folded into `ParkHUD` and `KartClient`).

**Edited**
- `src/ServerStorage/ParkMoney.lua`: back the balance with `PlayerData`, add `balance`, make `spend` and `give` strict, keep `FREE`, update the price constants.
- `src/ServerScriptService/CafeServer.server.lua` and `FoodShop.server.lua`: stop editing `Coins.Value` directly.
- `src/ServerScriptService/KartRace.server.lua`: race payouts, ownership check on `"kart"`.
- `src/ServerScriptService/BumperCarController.server.lua`: win and play rewards.
- `src/ServerScriptService/HockeyServer.server.lua` and `IceDodgeball.server.lua`: only if reward amounts need to change (they already call `give`).
- `src/ServerScriptService/ParkTickets.server.lua` and `RideSeats.server.lua`: price text and flow check once `FREE = false`.
- `src/StarterPlayer/StarterPlayerScripts/KartClient.client.lua`: lock, price and Buy in the kart picker.
- `src/StarterPlayer/StarterPlayerScripts/ParkHUD.client.lua`: coin panel, daily reward button.
- `ReplicatedStorage/CafeMenu.lua`: lower café prices.
- `CLAUDE.md`: a short note on `PlayerData` and the "all coins go through `ParkMoney`" rule.

**Rojo notes:** new `src/` files must be added while **Rojo is disconnected**, then reconnected, or Rojo creates duplicates in Studio. Studio-only contents are protected by the existing `init.meta.json` files.

## 9. Studio test plan

Setup: enable Studio API access, use the Studio test DataStore name, and run **Test → Local Server with 2 to 3 players**.

**Persistence**
1. Join, earn or spend coins, leave, rejoin. The balance and owned karts are restored.
2. Wipe the test key, join. The new-player defaults appear (100 coins, Blaze owned).
3. Add a field to the template and join with an old record. The new field appears and old values are kept.

**Session lock**
4. Write a fake lock (other `jobId`, fresh time) into a test key with the command bar, then join. The player retries, then is kicked with the "rejoin" message, and the record is not overwritten.
5. Same with a lock older than 5 minutes. The join succeeds and takes the lock.
6. Leave normally. The lock is cleared in the stored record.

**Retries and failures**
7. Add a temporary debug flag that makes DataStore calls fail. Load fails, so the player gets temporary data, sees the notice, and their play is never saved over the real record.
8. Save failures retry with backoff (check timing in Output), then succeed once the flag is off.
9. Stop the server with players inside. `BindToClose` saves everyone, and the data is there on the next run.

**Economy**
10. Set `FREE = false`. Buy a ticket, ride, food and a café item. Balances drop by the new prices and are never negative.
11. Fire two purchases in the same frame with 5 coins. Only one succeeds.
12. Set `FREE = true`. Everything is free again and nothing is charged.

**Rewards**
13. Finish a kart race in 1st, middle and last. Payouts match the table, once each.
14. Leave mid-race or start an AI-only race. No payout.
15. Finish a hockey game, a dodgeball game and a Bumper Battle. Amounts match and persist.

**Login streak**
16. Claim on day 1. Reward is correct and the button disappears.
17. Change the stored `lastClaimUtcDay` to yesterday (command bar). The next join continues the streak. Change it to 3 days ago. The streak resets to 1.
18. Streak at 7 gives the day-7 reward, then loops.
19. Fire `ClaimDaily` twice quickly, or with extra arguments. It pays once.

**Skin shop**
20. Buy Frost with enough coins. It is owned, coins drop, and the save fires.
21. Buy with too few coins, buy twice, send a fake skin id and a number instead of a string. All rejected with no charge and no errors.
22. Select an unowned kart through the `"kart"` remote (command bar fire). Rejected.
23. Rejoin. Owned skins and the equipped skin are restored. AI racers still use any kart.

**Mobile and general**
24. Test the shop, HUD coin panel and daily button in the Device Emulator (phone sizes): no overlap, touch targets large enough.
25. Play for 5 minutes with 2 to 3 clients. Output shows no script errors and no DataStore warnings beyond the expected test ones.

## 10. Risks and decisions for you

- **Existing players:** nothing is saved today, so there is no old data to migrate. Everyone starts fresh at 100 coins the first time they join after launch.
- **Prices** in sections 4, 5 and 7 are starting guesses. Tell me what to change.
- **Custom DataStore module or ProfileService?** Default: custom (section 3).
- **Streak reset with no grace day:** OK for v1?
- **Rollout:** build and test with `FREE = true` first, then switch it off once the save system has run clean in tests.
