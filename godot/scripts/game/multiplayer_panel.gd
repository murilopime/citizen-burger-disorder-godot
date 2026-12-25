class_name MultiplayerPanel
extends VBoxContainer
## The Multiplayer page of the main menu: host a game, or join a friend's by
## address (the Create page and the server list of menu.cs).

signal closed
signal entered  ## hosting, or let into somebody's game

var username := ""

var _address: LineEdit
var _port: LineEdit
var _host: Button
var _join: Button
var _status: Label


func _init() -> void:
	add_theme_constant_override("separation", 12)
	_host = UIStyle.button("Host a Game", 460)
	_host.pressed.connect(_on_host)
	add_child(_host)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_address = _edit("Host's address", 60, 330)
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.text_submitted.connect(func(_t): _on_join())
	row.add_child(_address)
	_join = UIStyle.button("Join", 120)
	_join.pressed.connect(_on_join)
	row.add_child(_join)
	add_child(row)

	var port_row := HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 10)
	port_row.add_child(UIStyle.shadow_label("Port:", 22))
	_port = _edit(str(Net.PORT), 5, 120)
	port_row.add_child(_port)
	add_child(port_row)

	var back := UIStyle.button("Back", 460)
	back.pressed.connect(_on_back)
	add_child(back)

	_status = UIStyle.shadow_label("", 20)
	_status.custom_minimum_size = Vector2(460, 60)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)


func _edit(hint: String, longest: int, width: float) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = hint
	edit.max_length = longest
	edit.custom_minimum_size = Vector2(width, 48)
	return edit


func _exit_tree() -> void:
	if is_instance_valid(Net.me) and Net.me.joined.is_connected(_on_joined):
		Net.me.joined.disconnect(_on_joined)
		Net.me.ended.disconnect(_on_ended)


func open(status := "") -> void:
	GameSettings.ensure_loaded()
	_address.text = GameSettings.address
	_port.text = str(GameSettings.port)
	_status.text = status
	_set_busy(false)
	visible = true
	var net := Net.of(get_tree())
	if not net.joined.is_connected(_on_joined):
		net.joined.connect(_on_joined)
		net.ended.connect(_on_ended)


func _on_host() -> void:
	_save()
	var problem := Net.of(get_tree()).host(username, GameSettings.port)
	if problem != "":
		_status.text = problem
	else:
		entered.emit()


func _on_join() -> void:
	_save()
	var problem := Net.of(get_tree()).join(username, _address.text, GameSettings.port)
	_status.text = problem if problem != "" else "Joinin'..."
	_set_busy(problem == "")


func _on_joined() -> void:
	entered.emit()


func _on_ended(why: String) -> void:
	_status.text = why
	_set_busy(false)


func _on_back() -> void:
	Net.of(get_tree()).leave()
	closed.emit()


func _save() -> void:
	var port := _port.text.to_int()
	GameSettings.port = port if port >= 1 and port <= 65535 else Net.PORT
	_port.text = str(GameSettings.port)
	GameSettings.address = _address.text.strip_edges()
	GameSettings.save_settings()


func _set_busy(on: bool) -> void:
	for control in [_host, _join]:
		control.disabled = on
	for edit in [_address, _port]:
		edit.editable = not on
