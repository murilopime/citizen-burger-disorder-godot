# Citizen Burger Disorder — Godot port

Port of **Citizen Burger Disorder** (Kritz / Nick Blackburn, 2014) from Unity 4.5 to
**Godot 4.8** (GDScript), based on the restored source in
[ThisIsNotAPeople/Citizen-Burger-Disorder](https://github.com/ThisIsNotAPeople/Citizen-Burger-Disorder).
All rights to the original game remain with Nick Blackburn / Kritz.

**Play it:** download the `.exe` for Windows from the
[latest release](https://github.com/murilopime/citizen-burger-disorder-godot/releases/latest);
nothing to install.

## Layout

| Folder | What it is |
|---|---|
| `godot/` | The Godot project. Open `godot/project.godot` in Godot 4.8. |
| `godot/assets/` | Content converted from Unity: scenes, prefabs (`.tscn`), meshes (`.obj`), materials, textures, audio, fonts. Mirrors the Unity `Assets/` layout. |
| `godot/tools/` | Debug helpers: `check_scenes.gd` (load every scene headless) and `screenshot.gd` (render PNGs). |
| `godot/addons/godot_ai/` | [Godot AI](https://github.com/hi-godot/godot-ai) MCP plugin (MIT), used to drive the editor from Claude Code. |
| `tools/unity2godot/` | Python converter: Unity YAML scenes/prefabs/meshes/materials/audio → Godot. |
| `unity-original/` | Git submodule: the original Unity project, kept untouched as reference. |

## Status

- [x] Phase 1 — asset & scene conversion (all 49 scenes/prefabs load without errors)
- [x] Phase 2 — single-player core
  - [x] First-person player with stretchy arms: grab, carry and drop objects
  - [x] Food cooking (raw → cooked → burnt) on the grill and in the oven
  - [x] Burger stacking, serving on plates, washing plates in the sink (with soap bubbles), tips on the register
- [x] Phase 3 — AI
  - [x] Customers: walk the waypoint graph, group up, sit, order (speech bubble), eat, tip, leave; passers-by
  - [x] Rats: food left on the floor draws rats that steal it (`Rat`, `FloorTrigger`, `!RatGraph`); the sink scares them off
  - [x] Time of day: 8:00-22:00 day (1 game hour = 60 s), customer rate by hour, ambient light dims at night (`TimeOfDay`)
- [x] Phase 4 — fire
  - [x] Things catch fire: food left too long on the grill or in the oven, and anything next to a fire (`Flamable`)
  - [x] Flames follow what burns; many fires together start a big fire with smoke (`FireAnimate`, `FollowGameObject`)
  - [x] Fire extinguisher: hold it in one hand, press the other hand's grab button to spray (`FireInputController`); the sink also puts fires out
- [x] Phase 5 — menus & UI (Unity `OnGUI` → Godot Control nodes)
  - [x] Main menu (username, Play, Options, Quit) over the original menu scene and music, with its camera fly-through (`MovementAnimation`); pause menu (Resume, Options, Quit to Main Menu); options: mouse sensitivity 1-20, look inversion, the button hints at the bottom of the screen and Debug Mode on or off, saved in `user://settings.cfg`
  - [x] Kitchen monitor: open orders per table, ingredient ordering for $20 (`Computer`); point a stretched-out hand at a button and click that hand's grab button
  - [x] Delivery truck: drives in about 10 s after an order (6 s in the original) and drops boxes of ingredients; touch a box with the hand to open it: its loose walls fall open on hinges (`TruckDriving`, `TruckContents`, `Box`)
- [x] Phase 6 — improvements and bug fixes
  - [x] The player's arms can catch fire near flames; the flame sits on the hand, keeps burning when the arm is pulled in, and goes out in the sink or with the extinguisher (as the original arm prefab's `Flamable`)
  - [x] NPCs and rats find their way on navigation meshes (one baked for NPC size, one for rat size) instead of the original hand-placed waypoints: shorter routes, no more cutting corners into walls or walking through the restaurant front windows (the original waypoints are no longer in the level, only the markers for the door, the ways out of town and the rats' hole)
  - [x] The notepad from the original (never placed there) lies on the kitchen counter, between the fire extinguishers and the plates: once picked up it stays in the hand; click to draw on it with the pencil and to tear pages off into the other hand (the original needed four keys held down); the buttons are shown on screen; the sink washes pencil off
  - [x] Rats come only for food they can get at, one per piece, and turn back if it is picked up on the way; they also take buns and burgers left on the floor; things let go with the hand inside a counter land on it instead of getting stuck inside
  - [x] The cloudy sky of the original (`TimeOfDay`; it darkens at night) and one of the seven staff uniforms by chance
  - [x] The hand and what it holds stop at walls and counters, and it does not pick things up through them (`PlayerArm`; in the original they went through walls)
  - [x] Customers without a table leave after 90 s at the door, and a full queue does not keep out a group a table is free for (in the original, six people waiting for a big table shut the restaurant); passers-by no longer count towards the limit of 20 customers
  - [x] With the pause menu open, keys and clicks no longer move the player, the hands or the extinguisher
  - [x] Whiteboard on the kitchen wall (the original had one, never placed or usable): four pens, an eraser, and the camera comes up to it while drawing (`Whiteboard`)
- [x] Phase 7 — multiplayer, last so everything else is done first (Unity legacy networking → Godot high-level multiplayer, direct IP)
  - [x] Host a game or join one by address, up to 4 players, also while it is going on; see the others walk, look and stretch out their arms, each in a uniform of their own, with the original's "HELLO, MY NAME IS" badge (`Net`, `PoseTrail`, `NameTag`, `RouterPort`)
  - [x] Objects: food, plates, boxes, tips, extinguishers and the notepad are the same for everybody: carry and drop them, open boxes, put burgers together and serve them; only one can hold a thing, and one's own hands do not wait for the connection (`SharedWorld`, `BodyTrail`)
  - [x] Kitchen: how done food is, dirty plates, the sink, the register, the monitor (with everybody's hands) and the delivery truck (`UnityComponent.look`)
  - [x] Customers, rats and the time of day; with four players the customers come a little faster, as in the original
  - [x] Fire: flames, smoke, big fires, burning arms, and the water of everybody's extinguisher
  - [x] Drawings: what anybody writes on the notepad, tears off it or draws on the whiteboard, several at a time, is the same for everybody, also for who joins later; the pens and the eraser of the others are seen going over the board (`Drawing`)
  - [x] Chat, as in the original (Enter; the others read along word by word), except that typing no longer moves the player and what is in the hand stays there (`Chat`)
  - [x] Bad connections: others are shown a little later when their news comes in unevenly, so they still move smoothly (`Lag`); after an interruption of a few seconds everything catches up; who leaves is gone for everybody at once, who is not heard for 10 s as well

Each Unity MonoBehaviour became a child `Node` named after the script, with its
serialized field values stored in `metadata/unity_fields`. Ported so far: `Food`,
`Grill`, `Oven`, `BurgerStacking`, `Plate`, `Sink`, `CashRegister`, `NPC`, `SpawnNPC`, `TableGraph`, `TableNodes`, `Table`, `RotateToLookAtCamera`, `TimeOfDay`, `Rat`, `FloorTrigger`, `Flamable`, `FireAnimate`, `FollowGameObject`, `FireInputController`, `Computer`, `TruckDriving`, `TruckContents`, `Box` (see "Porting Unity scripts" below); the rest are still data only.

## Playing

Run the project (F5): it opens the main menu (`godot/scenes/main_menu.tscn`); Play loads the restaurant (`godot/scenes/game.tscn`).

| Input | Action |
|---|---|
| WASD / arrows | Move |
| Mouse | Look |
| Shift / Ctrl | Run / walk slowly |
| Hold Q / E | Stretch out the left / right arm |
| Left mouse (with Q) / Right mouse or Alt (with E) | Grab with that hand; release to drop |
| Other hand's grab button, while holding the fire extinguisher | Spray |
| Notepad or page in the hand | It stays there with nothing held down; click that hand's grab button to let go |
| Other hand's grab button, while holding the notepad | Write on it: the cursor shows and the page comes up close |
| While writing | Left mouse draws, right mouse tears the page off into the other hand; click off the page, Esc, Q or E to stop |
| Left mouse, arms in, looking at the whiteboard | Draw on it: left mouse draws, or takes a pen or the eraser from the ledge; right mouse always rubs out; click outside, Esc, Q or E to stop |
| Enter | Online: talk to the others; Enter sends it, Esc drops it |
| Esc | Pause menu (the game keeps running, as in the original) |

### Debug Mode

A switch in the options, off at first. With it on, the ways of the customers
and rats are drawn on the floor (`NavView`): green for who is going in, blue to
a seat, orange for who is going away or passing by, red for rats, with a square
at each corner and a ring at the end. Online only the host sees them.

It also brings a Debug button in the main menu and the pause menu, where those
lines can be switched off, and with a skin preview: choose a picture (or drop one on
the window) to see it on the body that players and customers share, and turn
that with the mouse. When the picture is saved again in a drawing program, the
preview follows. Start from
`godot/assets/Resources/skins/TEMPLATE.png` (256 x 512). It only shows the
picture: nobody wears it in the game.

### Together

Multiplayer in the main menu: one player presses Host a Game, the others type
that player's address and press Join. The host finds the addresses in the pause
menu (Esc). The game uses UDP port 25001, as the original did, and asks the
router to let it in; if the router does not do that, open the port by hand or
put everybody on Radmin VPN or Hamachi. The host closing the game ends it for
all. Everything is shared: the kitchen, the customers, fire and what is drawn.

Tip: the arm points 30° above where you look (as in the original), so look
down at the counter to reach food lying on it.

## Making the .exe

One file for 64-bit Windows, with everything in it but the tools and the editor
plugin (needs the export templates of the same Godot version; the Steam one has
them already):

```sh
godot --headless --path godot --export-release Windows ../build/CitizenBurgerDisorder.exe
```

Everybody who plays together needs the same one. It is not signed, so Windows
warns the first time (More info, Run anyway), and the host has to let it
through the firewall.

## Re-running the converter

```sh
git submodule update --init
cd tools
uv run --no-project --with pyyaml --with numpy --with pillow python -m unity2godot ../unity-original/Assets ../godot
```

Coordinates are converted from Unity's left-handed space by mirroring Z.

## Porting Unity scripts

Ports of Unity MonoBehaviours live in `godot/scripts/unity/<ScriptName>.gd`
and extend `UnityComponent`. When such a file exists, the converter attaches
it to every node that had that script in Unity; the original serialized
values stay available through `field("unityFieldName")`. After adding a new
port, re-run the converter.

Headless checks: `godot --headless --path godot --script res://tools/check_scenes.gd`
and `res://tools/test_cooking.gd`, `res://tools/test_burger.gd`, `res://tools/test_npc.gd`, `res://tools/test_crowd.gd`, `res://tools/test_group.gd`, `res://tools/test_seating.gd`, `res://tools/test_time_of_day.gd`, `res://tools/test_rats.gd`, `res://tools/test_rat_paths.gd`, `res://tools/test_rat_floor.gd` (`-- <scenario> ...` for some of them), `res://tools/test_fire.gd`, `res://tools/test_sizzle.gd`, `res://tools/test_delivery.gd`, `res://tools/test_arm_fire.gd`, `res://tools/test_debug.gd`, `res://tools/test_nav_walls.gd`, `res://tools/test_table_traffic.gd`, `res://tools/test_population.gd`, `res://tools/test_door.gd`, `res://tools/test_drawing.gd`, `res://tools/test_whiteboard.gd`, `res://tools/test_player.gd`, `res://tools/test_net.gd` (`-- parts`, `see`, `leave` or `end`), `res://tools/test_net_things.gd` (`-- carry`, `make` or `bad`), `res://tools/test_net_kitchen.gd` (`-- cook` or `order`), `res://tools/test_net_people.gd` (`-- eat` or `rats`), `res://tools/test_net_fire.gd` (`-- burn` or `water`), `res://tools/test_net_drawing.gd` (`-- pad`, `board`, `bad` or `bad_stall`) and `res://tools/test_net_chat.gd` (`-- talk`), each also over a simulated bad connection with `bad` or `awful` after the name; these start more games by themselves to play with (`net_test.gd`).

Rebake the NPC and rat navigation meshes after changing the level (headless, about 2 s): `godot --headless --path godot --script res://tools/bake_navmesh.gd`. See them from above (windowed): `godot --path godot --script res://tools/watch_navmesh.gd -- <screenshot dir>`.

Watch rats round the fire-extinguisher counter with a fixed camera (windowed): `godot --path godot --script res://tools/watch_rats.gd -- <screenshot dir> [seconds]`.

Watch things burn on the grill and the extinguisher put them out (windowed): `godot --path godot --script res://tools/watch_fire.gd -- <screenshot dir>`.

Watch the player spray the fire extinguisher, drop it and let go (windowed): `godot --path godot --script res://tools/watch_spray.gd -- <screenshot dir>`.

Watch soap bubbles rise when things drop into the sink (windowed): `godot --path godot --script res://tools/watch_sink.gd -- <screenshot dir>`.

Watch the kitchen monitor and a delivery truck arriving (windowed): `godot --path godot --script res://tools/watch_monitor.gd -- <screenshot dir>`.

Look at the Multiplayer page and at another player in the restaurant (windowed): `godot --path godot --script res://tools/watch_net.gd -- <screenshot dir>`.

Look at the main menu, its options and the pause menu (windowed): `godot --path godot --script res://tools/watch_menus.gd -- <screenshot dir>`.

Draw on the notepad and tear pages off (windowed): `godot --path godot --script res://tools/watch_drawing.gd -- <screenshot dir>`.

Draw on the whiteboard (windowed): `godot --path godot --script res://tools/watch_whiteboard.gd -- <screenshot dir>`.

Watch the main menu camera fly-through at 4x speed (windowed): `godot --path godot --script res://tools/watch_menu_camera.gd -- <screenshot dir> [seconds]`.

Watch a whole game day at 8x speed (windowed): `godot --path godot --script res://tools/fast_day.gd -- <screenshot dir>`.

Physics layers follow Unity: Unity layer N is Godot physics layer N + 1, and each
body's mask is its row of Unity's layer collision matrix (so NPCs walk through
invisible walls, players and each other, as in the original).
