# How to Test

## Checks

Headless checks: `godot --headless --path godot --script res://tools/check_scenes.gd`
and `res://tools/test_cooking.gd`, `res://tools/test_burger.gd`, `res://tools/test_npc.gd`, `res://tools/test_payment.gd` (`-- judge`, `serve`, `rat` or `register`), `res://tools/test_crowd.gd`, `res://tools/test_group.gd`, `res://tools/test_seating.gd`, `res://tools/test_time_of_day.gd`, `res://tools/test_rats.gd`, `res://tools/test_rat_paths.gd`, `res://tools/test_rat_floor.gd` (`-- <scenario> ...` for some of them), `res://tools/test_fire.gd`, `res://tools/test_sizzle.gd`, `res://tools/test_delivery.gd`, `res://tools/test_arm_fire.gd`, `res://tools/test_debug.gd`, `res://tools/test_options.gd`, `res://tools/test_nav_walls.gd`, `res://tools/test_table_traffic.gd`, `res://tools/test_population.gd`, `res://tools/test_door.gd`, `res://tools/test_drawing.gd`, `res://tools/test_whiteboard.gd`, `res://tools/test_sink.gd`, `res://tools/test_player.gd`, `res://tools/test_net.gd` (`-- parts`, `see`, `three`, `eight`, `kick`, `leave` or `end`), `res://tools/test_net_things.gd` (`-- carry`, `make` or `bad`), `res://tools/test_net_kitchen.gd` (`-- cook` or `order`), `res://tools/test_net_people.gd` (`-- eat`, `rats` or `pay`), `res://tools/test_net_fire.gd` (`-- burn` or `water`), `res://tools/test_net_drawing.gd` (`-- pad`, `board`, `pens`, `bad` or `bad_stall`) and `res://tools/test_net_chat.gd` (`-- talk`), each also over a simulated bad connection with `bad` or `awful` after the name; these start more games by themselves to play with (`net_test.gd`).

## Navigation meshes

Rebake the NPC and rat navigation meshes after changing the level (headless, about 2 s): `godot --headless --path godot --script res://tools/bake_navmesh.gd`. See them from above (windowed): `godot --path godot --script res://tools/watch_navmesh.gd -- <screenshot dir>`.

## Watch it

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
