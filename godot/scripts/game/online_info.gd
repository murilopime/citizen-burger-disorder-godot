class_name OnlineInfo
extends VBoxContainer
## The part of the pause menu that only shows online: who is in, and for the
## host the addresses friends can join by.


func _init() -> void:
	add_theme_constant_override("separation", 8)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _ready() -> void:
	visible = Net.online()
	visibility_changed.connect(_fill)
	if Net.online():
		Net.me.roster_changed.connect(_fill)
		if Net.me.router:
			Net.me.router.changed.connect(_fill)
	_fill()


func _fill() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if not Net.online() or not is_visible_in_tree():
		return
	var net := Net.me
	_line("Players (%d of %d)" % [net.roster.size(), Net.MAX_PLAYERS], 24)
	for id in net.roster:
		_line("%s%s" % [net.roster[id]["name"], " (host)" if id == 1 else ""], 20)
	if not Net.hosting():
		return
	_line(" ", 8)
	_line("Friends join by this address:", 24)
	for entry in net.addresses():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var label := UIStyle.shadow_label("%s: %s" % entry, 20)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var copy := Button.new()
		copy.text = "Copy"
		copy.add_theme_font_size_override("font_size", 16)
		copy.pressed.connect(func():
			DisplayServer.clipboard_set(entry[1])
			copy.text = "Copied")
		row.add_child(copy)
		add_child(row)
	var router := net.router
	if router == null or router.state == RouterPort.State.OPEN:
		return
	if router.state == RouterPort.State.ASKING:
		_line("Asking the router for an internet address...", 16)
	else:
		_line("%s Over the internet, use Radmin VPN or Hamachi, or open UDP port %d on the router." % [router.problem, net.port], 16)


func _line(text: String, size: int) -> void:
	var label := UIStyle.shadow_label(text, size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(420, 0)
	add_child(label)
