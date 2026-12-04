# Go-Kart Overhaul Plan (draft, waiting for your approval)

The place is **asghar ali mubarak park** (cloud, version 30). Nothing has been changed yet.

## 1. What I found (read-only inspection)

### What exists now
| Thing | Details |
|---|---|
| Scripts | `KartRace` (server, 1,289 lines: lobby, race, AI, items), `KartClient` (client, lobby UI, driving, HUD), `KartDrive` (shared handling), `KartTrack` (track shape) |
| Karts | 4 kart designs: Blaze, Frost, Lime, Royal. Each is about 30 Roblox Parts welded together, weighs 50 and **has no real wheels**. It slides on two box "skids". |
| Track | Flat loop, 1,357 studs long and 28 wide, made of **525 separate 4.6-stud road tiles** plus curbs, barriers and catch fences |
| Extras | Lobby, showroom, grandstand, start lights, 12 item boxes, 4 turbo pads, AI racers, power-ups (Nitro, Rocket, Oil) |
| Area | x 170 to 540, z −171 to 246, east of the park. The water park is just north of it. Free space for expansion: east to x ≈ 950 and south to z ≈ −600. |

### Why the driving feels glitchy (actual causes, not guesses)
1. **Two motors fight each other.** Every kart has an `AlignOrientation` that locks its **whole rotation, including which way it faces**, to one fixed direction, and no script ever updates it. At the same time, an `AngularVelocity` tries to turn the kart when you steer. On every turn these two push against each other, which causes **shaking, vibration and twitchy, inconsistent steering**. It also forces the kart to stay perfectly level, so it **cannot follow hills or banked corners** at all.
2. **Box skids on a tiled road.** With no wheels, the kart slides on 1.5-stud box skids with almost no friction (0.05). The road is 525 separate tiles, so the skid edges catch on the tile seams. That's why karts **get stuck, bump and bounce on small irregularities**.
3. **The forces are huge for how light the kart is.** The kart weighs 50, but the motors push with 90,000 force and 400,000 torque. When two karts touch, those forces fling them apart, causing **explosive or jittery collisions and flips**.
4. **Only flat (horizontal) speed is controlled.** The motor sets only the left/right/forward speed and leaves up/down to gravity. On a flat track that's fine, but on hills the kart would **launch off crests** and keep full speed uphill.
5. **Mixed ownership in collisions.** Player karts are simulated on each player's computer, and AI karts on the server. When those touch, each side sees the hit slightly differently. Too-strong forces (cause 3) make that a **visible glitch for other players**.

Because of causes 1, 2 and 4, the current system cannot simply be adjusted for a hilly track. The **driving core** (`KartDrive` plus the kart's motor parts) needs to be rebuilt. Everything else stays: the lobby, race logic, AI, items, HUD and results.

## 2. The new driving system (arcade "raycast" kart)
This is the standard way smooth arcade karts are made in Roblox:
- **Raycast suspension:** 4 invisible rays at the wheel positions act as springs with dampers. The kart rides smoothly over seams and bumps and tilts naturally on slopes and banks. No box skids touch the road.
- **Upright control:** only the kart's "up" direction is aligned, to the ground beneath it and smoothed. The heading is left free for steering, so the motors don't fight and the kart doesn't flip. In the air it slowly levels itself.
- **Grip:** a sideways-friction force stops sliding, with a little drift allowed at high speed for an arcade feel.
- **Drive force along the slope:** uphill and downhill feel consistent, and downforce keeps the kart on crests.
- **Realistic mass and forces,** sized to each other, so collisions bump instead of exploding.
- **Controls:** W/↑ accelerate, S/↓ brake then reverse, A/D/←/→ steer. Steering eases in and is a bit gentler at high speed.
- **Networking:** each player's computer simulates their own kart (as now). Collisions use a softer bump response like the bumper cars. Kart-to-kart contact is tuned so one player's driving can't throw another's kart.
- The AI uses the same module, so bots drive the hills too.

## 3. New kart models (Blender)
**3 karts minimum. I suggest 4, matching your current kart picker:**
- **Blaze** (red, flame decals)
- **Frost** (blue/white)
- **Lime** (yellow-green)
- **Royal** (purple/gold)

Each kart gets:
- a shaped body and side pods
- front/rear bumpers
- a bucket seat and steering wheel
- an engine at the back
- 4 wheels with rims and tyre tread

Build rules:
- Low-poly and bright & cartoony, about 3–6k triangles per kart.
- Wheels and the steering wheel are separate pieces, so I can animate them.
- Transforms applied and origins set correctly, so the kart faces −Z, the Roblox forward direction.
- Sized for a Roblox character, checked against an R15 dummy.
- Exported as FBX.

**Importing into Roblox needs one of these from you:**
- **Option A (simple):** I export the FBX files to a folder. You do **File → Import 3D** in Studio for each one, which takes about 1 minute per kart. Then I wire them up.
- **Option B (automatic):** you create an Open Cloud API key with asset upload permission and add it to the MCP config yourself. Then I can upload the files directly.

Collision: the visible mesh never collides. A simple invisible box handles kart-to-kart and wall hits, and the suspension rays handle the ground.

## 4. New track (proposal; you approve the shape before I build)
- **About 3,200 studs long** (2.4× the current track) and **36 studs wide** (was 28), so there's room to overtake with 4 karts.
- It stays in the **same area east of the park** and expands east (to x ≈ 900) and south (to z ≈ −550). It won't touch the park, water park or other zones. The current lobby, showroom and grandstand stay where they are.
- **Built smooth:** I generate the road surface as long continuous mesh strips in Blender (or as overlapping wedge parts if importing is a problem), so there are no tile seams.

Rough layout, in race order:
1. **Start/finish straight** (about 300 studs): grid, gantry with start lights, checkered line, pit lane alongside
2. **Turn 1:** wide right-hander, **banked about 12°**
3. **Uphill climb** (about 6% grade, rising 25 studs) to an **elevated section** on supports
4. **Crest, then the long downhill sweeper:** the "exciting" section, with a gentle crest so karts don't jump
5. **Tight hairpin** at the bottom (the overtaking spot)
6. **Back straight** (about 400 studs) with turbo pads
7. **Esses/chicane** (left-right-left)
8. **Big banked 180° bowl** (about 18° bank)
9. **Short rise and dip,** then the final corner back onto the main straight

Every slope change is blended smoothly, with a maximum grade of about 8% and no sudden steps.

**Environment:**
- tyre-wall and Armco barriers
- red/white curbs
- painted track lines and grid boxes
- pit garages
- 2–3 spectator grandstands, one with a roof
- sponsor-style signs (made up, cartoony)
- a start gantry with lights
- a checkered finish line and bridge
- flags and lamps with decorative lights

All of it is kept lightweight for phones.

**Script updates that come with the new track:** `KartTrack` gets height and bank data along the path, so lap tracking, checkpoints, the AI, item boxes and turbo pads all follow the new shape.

## 5. Kart animation & feedback
- Wheels spin at the actual speed and front wheels turn with steering. The steering wheel turns too.
- The body leans in corners and dips when braking or accelerating, driven by the suspension.
- Visual effects:
  - exhaust puffs
  - brake lights
  - tyre smoke when drifting
  - a nitro flame plus speed lines and a small FOV kick
- All animation runs on each player's computer from the real physics, so it always matches.

## 6. Work order (each step ends with screenshots/video for you to check)
1. **Back up:** export `GoKarts` and the 4 kart scripts to `.rbxm` files on disk. Version 30 also stays in Roblox's version history.
2. **Physics first, on the current track:** build the new driving core, test it on the existing flat track and compare it with the old one. This is the critical stage, so it's done first.
3. **Build a small test strip** with a hill, a bank and a crest to tune slopes before building the full track.
4. **Blender karts:** model them, show you renders, export FBX, then you import or I upload.
5. **Connect the new karts** to the new driving core: wheels, seat, collision box.
6. **Build the new track** after you approve the layout, then update `KartTrack`, the AI, checkpoints and items.
7. **Environment and decoration** pass.
8. **Testing:**
   - a solo race
   - **a 4-player local test** in Studio (4 test clients) covering: everyone driving at once, collisions, hills, banks and top speed
   - checking the logs for errors
   - a performance check
9. **Fix whatever the tests find,** and report honestly what was and wasn't tested. A real-server test with your friends after publishing is still recommended.

## 7. What I need from you
- Approve this plan, or change it. Especially the **track layout** and the **4 karts vs 3**.
- For Blender: when we reach step 4, start a **new Claude session** so the Blender tools load. The connection is already working.
- For importing: choose **Option A** (you click Import 3D) or **Option B** (API key).
- Keep Studio open on **asghar ali mubarak park** while I work.
