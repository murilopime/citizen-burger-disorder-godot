class_name NameTag
extends Node3D
## Who another player is: the "HELLO, MY NAME IS" badge on the chest, as on
## the original's player.prefab, and the name over the head, to find each
## other from afar.

const BADGE_LETTERS := 6  ## what fits on the badge at the size of the original


func write(username: String) -> void:
	($Overhead as Label3D).text = username
	var on_badge := $Badge/Username as Label3D
	on_badge.text = username
	on_badge.font_size = int(on_badge.font_size * minf(1.0, float(BADGE_LETTERS) / maxi(username.length(), 1)))
