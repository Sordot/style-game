# S.T.Y.L.E. — Game Design & Technical Context

> **Elevator Pitch:** A snappy, desktop party platformer inspired by H.O.R.S.E. and S.K.A.T.E., built in **Godot 4 (GDScript)**. Players join via Steam lobby, direct room/LAN, or local couch hotseat, take turns calling their shot on single-screen pixel-art arenas, and execute flashy platforming lines as quirky animal mascots while the lobby watches, heckles, and tries to match their style.

## 1. Core Gameplay Loop & Rules

### Match Format

* **Platform & Modes:** Desktop (Windows, macOS, Linux) supporting **Online Multiplayer** (Steam friend lobbies / ENet) and **Local Couch Hotseat** (pass-the-controller or multi-gamepad).
* **Player Count:** 2–8 players per lobby (optimal: 3–6 for brisk turn rotation).
* **Scoring & Elimination:** Classic **S-T-Y-L-E** elimination. Failing to match a valid trick earns the next letter. Spelling **STYLE** (5 letters) eliminates the player into permanent Spectator/Heckler mode until a single winner remains.
* **Arena Structure:** Single-screen arenas (no camera scrolling) so spectators always have 100% visibility of the entire route and map toys.

### Turn Flow (Watch & Heckle)

1. **Target Declaration (5–8 seconds):**
   * The active **Setter** selects one of the arena's strategic **Target Buttons / Collectibles** (highlighted on-screen; selectable via mouse click or cycling with D-pad/directional inputs).
   * Once locked in, a brief 3-2-1 countdown begins.
2. **The Set Run (Max 30 seconds):**
   * The Setter attempts to reach and trigger the declared target.
   * While running, the 60Hz physics loop silently tracks **Style Conditions** and records a compact **Ghost Replay Log** of the run.
   * **If the Setter fails** (timeout or hazard): No penalty; the Setter role passes immediately to the next active player.
   * **If the Setter succeeds:** The trick is locked in. The UI announces the Target + any triggered Style Conditions (capped at **2–3 most impressive conditions** so challengers can read them at a glance).
3. **The Mimic Turns (Sequential):**
   * Each remaining active player takes a turn attempting the exact same Target + Style Conditions while everyone else spectates.
   * **Dynamic Mimic Timer:** Capped at `min(30s, Setter's Clear Time + 5s)` to keep rounds fast and prevent stalling.
   * **Ghost Replay:** Challengers can toggle or view a translucent, shader-tinted ghost of the Setter's exact line replayed directly in the arena.
   * **Outcome:** Match the target and all active conditions to stay safe; fail (timeout, hazard, or missed condition) to earn a letter.
4. **Rotation:** After all challengers attempt the trick, the Setter role rotates to the next active player.

## 2. Movement Mechanics & Game Feel

**Design Philosophy:** *Accessible Precision.* Responsive, crisp, Celeste-lite baseline controls that anyone familiar with standard platformers can pick up in 10 seconds. Expressive, flashy lines come from combining clean fundamentals with map toys—avoiding obscure, frame-perfect hidden tech.

### Core Verbs

* **Run:** Snappy horizontal acceleration and deceleration with tight air control.
* **Jump:** Variable jump height (release early for short hop), **Coyote Time** (~100ms / 6 physics ticks), **Jump Buffering** (~100ms / 6 physics ticks), and **2–4px Ledge Corner-Correction** on jumps and dashes.
* **Wall-Slide & Wall-Jump:** Controlled descent on vertical surfaces; crisp kick-off impulse with brief input lock (~120ms) to prevent accidental wall-hugging.
* **Single Directional Air Dash:** 8-way short burst with brief hitstop/freeze-frame (~40ms) and afterimage trail. Refreshes upon touching ground or hitting a Dash-Reset Crystal.
* **Grapple / Swing:** Context-sensitive button (with an automatic proximity indicator) to latch onto designated Grapple Points and release with preserved momentum.

## 3. Auto-Tracked Style Conditions & Ghost System

During a Setter's run, a dedicated `StyleTracker` component logs telemetry every `_physics_process` tick. Upon hitting the declared target, qualifying conditions are evaluated and attached to the trick:

| Condition | Detection Logic | Challenger Requirement |
| :--- | :--- | :--- |
| **No Dash** | `dash_count == 0` during the run. | Reach target without pressing Dash. |
| **No Wall-Jump** | `wall_jump_count == 0` during the run. | Reach target without wall-jumping. |
| **Minimal Floor Touches** | `ground_touch_count <= N` (e.g., 0 or 1 touch after leaving spawn). | Match or beat the Setter's floor-touch count. |
| **Map Toy Chain** | Hit 2+ distinct map toys (e.g., Bounce Pad $\rightarrow$ Boost Ring) without touching neutral ground in between. | Trigger the same toy chain sequence (or count) before hitting the target. |
| **Speed Run** | Always available or triggered on fast clears (`clear_time < 10.0`). | Beat `Setter's Clear Time + buffer` (e.g., +1.5s to +2.5s). |

* **Readability Rule:** If a Setter triggers 4+ conditions simultaneously, prioritize the top 2–3 highest-prestige conditions (e.g., *Map Toy Chain* > *Minimal Floor Touches* > *No Dash*) so HUD badges stay clean and fun.
* **Ghost Replay System:** Every physics tick (60Hz), the active runner records a compact frame struct (`pos_x, pos_y, anim_id, flip_h`). A full 30-second run is only 1,800 frames (~15–20 KB uncompressed, ~3–5 KB compressed with `PackedByteArray.compress()`), making it trivial to send over a reliable RPC and play back with zero physics desync on every client.

## 4. Map Design & Interactive Toys

Arenas are authored directly in the **Godot 2D Editor** using `TileMapLayer` for crisp visual iteration and instant F6 playtesting.

### Core Map Toy Kit (Reusable `.tscn` Scenes)

1. **Bounce Pads / Springs:** Launch players vertically or diagonally; resets air dash on contact.
2. **Dash-Reset Crystals:** Floating pickups that immediately restore air dash and respawn after ~2.5 seconds.
3. **Directional Boost Rings:** Fixed-angle rings that rocket the player along a set vector with brief gravity suspension.
4. **Crumble / Timed Platforms:** Shake on contact, break after ~0.6s, and reform after ~2.5s.
5. **Moving Platforms & Conveyors:** Deterministic, tick-driven platforms (reset to `arena_tick = 0` at the start of every turn so every player gets identical timing).
6. **Grapple / Swing Points:** Overhead anchors allowing pendulum swings and high-arc launches.
7. **Spikes / Instant-Fail Hazards:** High-contrast danger tiles that immediately end the current attempt on contact.

### Launch Arena Concepts (Varied Environments)

* **Sunset Rooftop Skatepark:** Kickers, AC-unit bounce pads, neon boost rings, and billboard wall-jump chutes.
* **Retro Arcade Toybox:** Pinball bumpers (springs), conveyor belts, pixel crumble blocks, and claw-machine grapple hooks.
* **Midnight Neon Diner:** Jukebox dash crystals, awning trampolines, steaming vent boosts, and hanging sign grapples.

## 5. Spectator & Party Experience

### MVP Scope (Core Heckling)

* **Floating Emotes:** Spectators press hotkeys or gamepad face buttons to fire quick-react emotes (e.g., 🔥, 💀, 👏, 😱, 🤡) that float up along the edges of the arena—strictly cosmetic and positioned so they never obscure the active runner's hitbox or upcoming obstacles.
* **Sound Stingers:** Rate-limited, lighthearted audio reactions (airhorn, crowd gasp, sad trombone, hype cheer) synced across the room, taking full advantage of Godot's native Audio Bus effects (reverb, pitch variation, ducking).

### Phase 2 / Stretch Party Features

* **Harmless Background Props:** Spectators can toss confetti, popcorn, or pixel tomatoes into the background parallax layer.
* **Crowd Hype Meter & Streak Crown:** Active runners who land consecutive tricks or high-condition lines wear a floating pixel crown and trigger celebratory background animations.

## 6. Visual Direction & Aseprite MCP Asset Pipeline

* **Art Style:** Detailed, vibrant, expressive pixel art with a lighthearted party tone.
* **Characters:** Quirky animal mascots (e.g., skateboarding Shiba, parkour Frog, hoodie Cat, rollerblading Duck, headband Raccoon).
* **Base Viewport Resolution:** **640 × 360** (16:9). Configure Godot's stretch mode to `canvas_items` (or `viewport`) with **Integer Scaling** and `Texture Filter: Nearest` so pixel art scales razor-sharp to 1280×720 (2x), 1920×1080 (3x), and 2560×1440 (4x).
* **Grid & Sprite Specs:**
  * **Character Sprites:** `32 × 32` px canvas (with a forgiving `CollisionShape2D` hitbox of ~`14 × 24` px centered at the feet).
  * **Terrain Tiles:** `16 × 16` px tiles (40 × 22.5 tile grid per single-screen arena).
  * **Map Toys & Targets:** `16 × 16` or `32 × 32` px animated sprites.
* **Aseprite MCP Export Conventions:**
  * Export character animations as horizontal sprite sheets + JSON metadata (`--sheet-type horizontal --format json-array`) into `assets/sprites/`, paired with a lightweight Godot EditorScript/importer to auto-build `SpriteFrames` resources.
  * Required character animation tags: `idle`, `run`, `jump_up`, `fall`, `wall_slide`, `dash`, `grapple`, `celebrate`, `bonk`.
  * Keep color palettes cohesive per arena with high foreground/background contrast so hazards and targets pop immediately.

## 7. Technical Architecture (Godot 4 Desktop)

### Engine & Physics Settings

* **Engine:** **Godot 4.x (GDScript)** — Forward+ or Compatibility renderer (both run natively at 120+ FPS on desktop).
* **Physics Tick Rate:** Locked **60Hz** (`physics/common/physics_ticks_per_second = 60`) with **Physics Interpolation** enabled for buttery-smooth rendering on 120Hz/144Hz monitors.
* **Player Controller:** Custom `CharacterBody2D` script with explicit state machine (`GROUND`, `AIR`, `WALL_SLIDE`, `DASH`, `GRAPPLE`), coyote/buffer timers in physics ticks, and raycast-assisted corner correction.

### Low-Lag Networking Model (Godot Multiplayer API)

Because only **one player runs at a time**, we eliminate traditional multiplayer platformer lag:

1. **Transport Layer:**
   * **Development / LAN / Direct IP:** Godot's built-in `ENetMultiplayerPeer`.
   * **Online Friend Lobbies (Target):** **GodotSteam (`SteamMultiplayerPeer`)** for zero-friction Steam friend invites, lobby codes, and free Valve relay servers (automatic NAT traversal, no dedicated server hosting bill).
2. **Zero-Latency Local Simulation:** The active runner has local authority over their `Player` node and simulates movement at 60Hz with 0ms input delay.
3. **Spectator Streaming:** The active runner sends lightweight state snapshots (`pos, vel, anim_id, facing`) to the lobby at **20–30Hz** via `@rpc("any_peer", "unreliable_ordered")`, which spectators smoothly interpolate.
4. **Deterministic Arena Reset:** Before every turn, the Host broadcasts a `start_turn(active_peer_id, target_id, arena_seed)` RPC. All clients reset moving platforms, crumble tiles, and dash crystals to `arena_tick = 0` so timing is identical for every runner.
5. **Turn Completion & Ghost Sync:** When the active runner hits the target (or fails), they send the result, triggered Style Conditions, and compressed Ghost Replay `PackedByteArray` via `@rpc("any_peer", "reliable")` to the Host, which updates the S-T-Y-L-E scoreboard and broadcasts the ghost to the room.

### Input Mapping

Unified via Godot's native `InputMap` (plug-and-play support for Keyboard, Xbox, PlayStation, and Switch Pro controllers):

* **Move:** Arrow Keys / WASD / Left Stick / D-Pad
* **Jump:** Space / Z / Gamepad South (A / Cross)
* **Dash:** Shift / X / Gamepad West (X / Square) or Right Trigger
* **Grapple:** E / C / Gamepad East (B / Circle) or Left Trigger
* **Spectator Emotes:** Number keys `1–5` / Gamepad D-Pad or Face Buttons when spectating

### Project Folder Structure (Optimized for Antigravity Agents)

Separating pure logic, reusable scenes, networking, and headless tests keeps the project easy for Antigravity agents to navigate and verify via `godot --headless`:

```text
style-godot/
├── project.godot
├── assets/
│   ├── sprites/              # Aseprite MCP exports (.png + .json)
│   ├── tilesets/             # Arena TileSet (.tres) resources
│   ├── audio/                # SFX, spectator stingers, music
│   └── shaders/              # Ghost silhouette, dash afterimage, hit-stop flash
├── src/
│   ├── autoload/
│   │   ├── NetworkManager.gd # ENet / SteamMultiplayerPeer lobby & RPC routing
│   │   ├── GameManager.gd    # S-T-Y-L-E state machine, turn order, elimination
│   │   └── AudioManager.gd   # SFX pooling & rate-limited spectator stingers
│   ├── core/
│   │   ├── StyleTracker.gd   # Auto-tracked Style Condition evaluator (pure logic)
│   │   ├── GhostRecorder.gd  # 60Hz frame capture, compression & playback
│   │   └── TurnRules.gd      # Dynamic timer math & condition priority ranking
│   ├── entities/
│   │   ├── player/           # Player.tscn, PlayerController.gd, GhostPlayer.tscn
│   │   └── toys/             # BouncePad, DashCrystal, BoostRing, CrumbleTile,
│   │                         # MovingPlatform, GrapplePoint, Hazard, TargetButton
│   ├── arenas/
│   │   ├── BaseArena.tscn    # Shared arena reset logic, spawn, target registry
│   │   ├── RooftopSkatepark.tscn
│   │   ├── ArcadeToybox.tscn
│   │   └── NeonDiner.tscn
│   └── ui/
│       ├── MainMenu.tscn     # Host / Join / Local Hotseat
│       ├── Lobby.tscn        # Mascot select, ready check, arena vote
│       ├── MatchHUD.tscn     # Timer, S-T-Y-L-E letters, active Style badges
│       └── HeckleOverlay.tscn# Edge-anchored floating emotes & spectator controls
├── tools/
│   └── aseprite_import.gd    # EditorScript converting Aseprite JSON -> SpriteFrames
└── tests/                    # Headless GUT / GdUnit4 tests (StyleTracker, TurnRules, Ghost)
```

## 8. Recommended MVP Build Milestones

1. **Milestone 1 — Movement Sandbox & Arena Template (Local):**
   * Configure the 640×360 integer-scaled Godot 4 project and `InputMap`.
   * Build `Player.tscn` with responsive run, variable jump, coyote time, jump buffering, corner-correction, wall-slide/wall-jump, and 8-way air dash.
   * Create `BaseArena.tscn` with a `TileMapLayer` test gym and 1 placeholder 32×32 mascot from Aseprite MCP.
2. **Milestone 2 — Map Toys, Style Tracker & Ghost Replay:**
   * Implement Bounce Pads, Dash Crystals, Boost Rings, Crumble Tiles, Moving Platforms, Grapple Points, Spikes, and Target Buttons as reusable `.tscn` scenes.
   * Build `StyleTracker.gd`, Target Declaration UI, and `GhostRecorder.gd` with a silhouette shader, plus headless unit tests in `tests/`.
3. **Milestone 3 — Local Hotseat & Online Multiplayer Loop:**
   * Implement `GameManager.gd` (S-T-Y-L-E elimination, turn rotation, dynamic mimic timer).
   * Wire up `NetworkManager.gd` with `ENetMultiplayerPeer` (and `SteamMultiplayerPeer` wrapper) for lobby creation, 20–30Hz spectator streaming, and reliable ghost/result sync.
4. **Milestone 4 — Polish, Heckling & Launch Arenas:**
   * Add `HeckleOverlay.tscn` (floating cosmetic emotes + audio stingers), audio bus polish, 3 complete Aseprite-authored arenas, and 4–6 playable animal mascots.