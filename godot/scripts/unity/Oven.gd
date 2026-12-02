extends HeatSource
## Port of Oven.cs: cooking with a 0.5 speed modifier.


func _init() -> void:
	speed_modifier = 0.5
	sound_field = "sfxOvenCooking"
