# Project State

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
  - [x] Main menu (username, Play, Options, Quit) over the original menu scene and music, with its camera fly-through (`MovementAnimation`); pause menu (Resume, Options, Quit to Main Menu); options: mouse sensitivity 1-20, look inversion, how loud the music and the other sounds are, the button hints at the bottom of the screen and Debug Mode on or off, saved in `user://settings.cfg`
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
  - [x] The sun crosses the sky with the hours, from one end of the street to the other, and the light and shadows with it (in the original the light always came from straight above and the sun was painted on the sky)
  - [x] A mirror over the sink, where one sees one's own body too (`Mirror`), and soap bubbles as long as a hand is in the water
  - [x] Who falls off the edge of the level is back in the kitchen, with what they hold
  - [x] Customers pay a price for each order by how good the burger is (`BurgerMenu.judge`), in notes of $2, $10 and $50, and say over the table what they think of it (`Reaction`); big burgers pay more (in the original two to seven notes of $2 were thrown by chance, whatever was between the buns)
  - [x] Whiteboard on the kitchen wall (the original had one, never placed or usable): four pens, an eraser, and the camera comes up to it while drawing (`Whiteboard`)
- [x] Phase 7 — multiplayer, last so everything else is done first (Unity legacy networking → Godot high-level multiplayer, direct IP)
  - [x] Host a game or join one by address, for 2 to 8 players as the host chooses, also while it is going on; see the others walk, look and stretch out their arms, each in a uniform of their own, with the original's "HELLO, MY NAME IS" badge (`Net`, `PoseTrail`, `NameTag`, `RouterPort`)
  - [x] Objects: food, plates, boxes, tips, extinguishers and the notepad are the same for everybody: carry and drop them, open boxes, put burgers together and serve them; only one can hold a thing, and one's own hands do not wait for the connection (`SharedWorld`, `BodyTrail`)
  - [x] Kitchen: how done food is, dirty plates, the sink, the register, the monitor (with everybody's hands) and the delivery truck (`UnityComponent.look`)
  - [x] Customers, rats and the time of day; with four players or more the customers come faster, as in the original
  - [x] Fire: flames, smoke, big fires, burning arms, and the water of everybody's extinguisher
  - [x] Drawings: what anybody writes on the notepad, tears off it or draws on the whiteboard, several at a time, is the same for everybody, also for who joins later; what the others have in hand is seen where they point: their pens and erasers on the board, also two of the same colour, and the pencil on the notepad (`Drawing`)
  - [x] Chat, as in the original (Enter; the others read along word by word), except that typing no longer moves the player and what is in the hand stays there (`Chat`)
  - [x] The host can kick somebody out or ban them, as in the original, and let them back in (`Net`, `OnlineInfo`)
  - [x] Bad connections: others are shown a little later when their news comes in unevenly, so they still move smoothly (`Lag`); after an interruption of a few seconds everything catches up; who leaves is gone for everybody at once, who is not heard for 10 s as well

## Ported scripts

Each Unity MonoBehaviour became a child `Node` named after the script, with its
serialized field values stored in `metadata/unity_fields`. Ported so far: `Food`,
`Grill`, `Oven`, `BurgerStacking`, `Plate`, `Sink`, `CashRegister`, `NPC`, `SpawnNPC`, `TableGraph`, `TableNodes`, `Table`, `RotateToLookAtCamera`, `TimeOfDay`, `Rat`, `FloorTrigger`, `Flamable`, `FireAnimate`, `FollowGameObject`, `FireInputController`, `Computer`, `TruckDriving`, `TruckContents`, `Box` (see [How to Port a Script](porting.md)); the rest are still data only.
