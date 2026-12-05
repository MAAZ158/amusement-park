# Progression Plan (approved with changes)

**Approved changes (2026-12-05):** Frost and Lime cost 120 and Royal 400. Persistence uses **ProfileStore via Wally**, with `PlayerData` kept as a thin wrapper. The login streak continues if the next claim is within 48 hours of the last claim.

This plan is based on reading `ServerStorage/ParkMoney.lua` and the scripts that call it. Work is done in small steps, one commit per step (see section 11). **Implementation stops after step 1 (DataStore) so it can be tested before continuing.**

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

## 3. Persistence: ProfileStore (via Wally) behind a thin `PlayerData` wrapper

**Dependency.** `wally.toml` pins `ProfileStore = "lm-loleris/profilestore@1.0.3"` under `[server-dependencies]`. `wally install` writes `ServerPackages/`, which Rojo maps to `ServerScriptService.ServerPackages` (`ServerPackages/` is gitignored, as with any installed packages; `wally.lock` is committed). Wally is already pinned in `rokit.toml`. ProfileStore provides the parts we would otherwise hand-write: **session locking**, retries with backoff, autosave, release-on-leave and `BindToClose`.

**New module `ServerStorage/PlayerData.lua`** is the only code that touches ProfileStore. Everything else (`ParkMoney`, shop, streak) calls `PlayerData`:
- `PlayerData.start()` creates the store (`PlayerData_v1`, or `PlayerData_Test` in Studio) and hooks `Players.PlayerAdded` / `PlayerRemoving`.
- `PlayerData.get(player)` returns the loaded data table, or `nil` if not loaded yet. `PlayerData.waitFor(player)` yields until loaded or the player leaves.
- `PlayerData.isPersistent(player)` is false when the player is on temporary data (see below).
- `PlayerData.changed(player)` is a signal other systems can use to refresh attributes.
- The wrapper keeps the store behind its own small API, so ProfileStore could be swapped without touching the rest of the game.

**Record** (key `Player_<UserId>`):
```
{
  coins = 0,
  ownedKarts = { Blaze = true },
  equippedKart = "Blaze",
  streak = { day = 0, lastClaim = 0 },   -- lastClaim is os.time() of the last claim
  stats = { races = 0, wins = 0 },
}
```
ProfileStore's `Reconcile()` fills in new fields for old players, so the template can grow safely.

**Behaviour:**
- **Session lock:** `StartSessionAsync` with `Cancel` set so the player is kicked with a "please rejoin" message when the session cannot be started, and a profile held by another server is released by ProfileStore's own session-end handling (`OnSessionEnd` kicks the old copy).
- **Load failure:** if the store is unreachable the player gets a **temporary table that is never saved** and a "Progress not loaded, coins won't be saved" notice. This prevents overwriting a good save with an empty one.
- **Leave and shutdown:** `EndSession` on `PlayerRemoving`. ProfileStore handles `BindToClose` itself and saves every session.
- **Studio:** ProfileStore falls back to a mock store when Studio API access is off, so it never fails in tests, and persistence testing needs API access on plus the Studio store name (`PlayerData_Test`), so live data is never touched.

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

- **Server-driven, UTC.** The record stores `lastClaim` (an `os.time()` value) and `day` (1 to 7).
- **A claim is available once per UTC calendar day:** `floor(os.time() / 86400) > floor(lastClaim / 86400)`.
- **The streak continues if the claim is within 48 hours of the last claim:** `os.time() - lastClaim <= 172800` gives `day += 1`. Otherwise it resets to day 1. (So claiming at 23:00 one day and at 00:30 the next is allowed and continues the streak. Claiming at 08:00 on Monday and 07:00 on Wednesday, 47 hours later, also continues it. 49 hours later resets it.)
- Rewards: day 1: 10, day 2: 15, day 3: 20, day 4: 25, day 5: 30, day 6: 40, **day 7: 75 coins plus a bonus** (for example a discount token for a skin). After day 7 the streak loops to day 1.
- **Claiming is a button**, not automatic. A new RemoteEvent `ClaimDaily` is **validated on the server**: the player must have a loaded profile, a claim must be available, and the call is rate limited to one per 2 seconds. The reward comes from the server's own table, and the client sends nothing but the request.
- The server publishes the streak state through player attributes (`StreakDay`, `CanClaimDaily`) so the UI never trusts its own clock.

## 7. Kart skin shop (Blaze, Frost, Lime, Royal) with server-side validation

**Catalogue** in a new shared module `ReplicatedStorage/KartCatalog.lua`: `{ id = "Blaze", name, price, order }`. The client reads it for display only. The server uses its own copy for every decision.

| Skin | Price |
|---|---|
| Blaze | free (default, owned by everyone) |
| Frost | 120 |
| Lime | 120 |
| Royal | 400 |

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
- `wally.toml` and `wally.lock` (ProfileStore dependency), and `default.project.json` gets a `ServerPackages` mapping.
- `src/ServerStorage/PlayerData.lua`: thin wrapper over ProfileStore.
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

**Rojo notes:** new `src/` files must be added while **Rojo is disconnected**, then reconnected, or Rojo creates duplicates in Studio. Studio-only contents are protected by the existing `init.meta.json` files. The `ServerPackages` mapping also needs `$ignoreUnknownInstances`.

## 9. Studio test plan

Setup: enable Studio API access, use the Studio test DataStore name, and run **Test → Local Server with 2 to 3 players**.

**Persistence**
1. Join, earn or spend coins, leave, rejoin. The balance and owned karts are restored.
2. Wipe the test key, join. The new-player defaults appear (100 coins, Blaze owned).
3. Add a field to the template and join with an old record. The new field appears and old values are kept.

**Session lock**
4. With the same player in two servers (two Studio instances on the same test store), the second server's session ends the first and the first player is kicked. The record is not overwritten.
5. Rejoin right after leaving. The load succeeds after ProfileStore releases the session.
6. Leave normally. The session is released.

**Retries and failures**
7. Make the store unreachable (for example a bad store name through a temporary debug flag). The player gets temporary data, sees the notice, and `isPersistent` is false, and their play is never saved over the real record.
8. Normal saves succeed again once the flag is off.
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
17. Set the stored `lastClaim` to 30 hours ago. The next claim continues the streak. Set it to 47 hours ago: continues. Set it to 49 hours ago: resets to 1. Set it to 2 hours ago on the same UTC day: no claim available.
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

## 10. Decisions

Decided: prices (Frost and Lime 120, Royal 400), ProfileStore via Wally, a 48-hour streak window. Still open and low-risk: the other starting prices and rewards in sections 4 and 5 are guesses and are easy to change. Rollout: build and test with `FREE = true` first, then switch it off once the save system has run clean in tests.

## 11. Implementation steps (one commit each)

1. **DataStore:** Wally + ProfileStore, `PlayerData` wrapper, `ParkMoney` balance backed by the profile (coins persist; `FREE` stays true, so the game still looks free). **Stop here for testing.**
2. **Coins on:** route `CafeServer` and `FoodShop` through `ParkMoney`, new prices, `FREE = false`.
3. **Rewards:** kart race and Bumper Battle payouts.
4. **Login streak:** `ClaimDaily` remote, attributes, HUD button.
5. **Kart skin shop:** `KartCatalog`, `ShopRequest`, ownership check in `KartRace`, picker UI.
