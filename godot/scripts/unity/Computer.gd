class_name Computer
extends UnityComponent
## Port of Computer.cs (+ GScreen/GInterface/GElement/GButton): the kitchen
## monitor, a 800 x 450 screen drawn on the front of "!Monitor".
##
## ORDERS: one white card per table (1-4) with a picture of what each seat
##   ordered.
## DELIVERY: three suppliers. Ordering one costs $20 from the register and
##   sends the delivery truck with boxes of it; one truck a minute at most.
##
## Press a button like in the original: stretch out an arm (Q / E), point the
## hand at the button (up to 6 units away), press and let go of that hand's
## grab button.

const TRUCK := "res://assets/Resources/prefabs/npc/truck.tscn"
const ORDER_MATERIAL := "res://assets/Resources/ui/materials/%s.tres"
const TRUCK_COST := 20.0
const TRUCK_DELAY := 60.0  ## seconds between two trucks
const REACH := 6.0
const RES := Vector2i(800, 450)
const SUPPLIERS := ["Patt Paddington", "Seedy Cedric", "Green Grace"]
const SUPPLIER_TITLES := ["Meat!", "Bread!", "Produce! Cheese‽"]
const SUPPLIER_COLORS := [Color.RED, Color(32.0 / 51.0, 32.0 / 45.0, 0.0), Color(0.0, 32.0 / 51.0, 0.0)]
const SUPPLIER_FIELDS := ["mPat", "mCedric", "mGrace"]
const TABLE_SEATS := [2, 2, 2, 4]

static var computers: Array[Computer] = []

var monitor: Node3D
var cash_register: CashRegister
var tab := "ORDERS"
var _viewport: SubViewport
var _orders_view: Control
var _delivery_view: Control
var _buttons := {}  ## button text -> ColorRect
var _table_slots: Array = []  ## per table: Array[TextureRect]
var _screen: MeshInstance3D
var _screen_body: StaticBody3D
var _now := 0.0
var _last_truck_time := -INF
var _hover := {}  ## PlayerArm -> button text under its hand
var _pressed := {}  ## PlayerArm -> button text pressed and not yet let go
var _order_textures := {}


func _ready() -> void:
	monitor = game_object()
	_build_screen()
	_build_ui()
	computers.append(self)
	_find_register.call_deferred()


func _exit_tree() -> void:
	computers.erase(self)


func is_for_show() -> bool:
	return true


func look() -> Variant:
	return tab


func show_look(what: Variant) -> void:
	_open_tab(what)


func has_button(text: String) -> bool:
	return _buttons.has(text)


func _find_register() -> void:
	var root := get_tree().current_scene if get_tree().current_scene else get_tree().root
	var reg := root.find_child("!Register", true, false)
	if reg:
		cash_register = reg.find_child("CashRegister", true, false) as CashRegister


func _physics_process(delta: float) -> void:
	_now += delta
	_update_arms()
	_update_orders()
	_update_button_colors()


# --- pressing buttons --------------------------------------------------------

func _update_arms() -> void:
	if PauseMenu.is_open:
		_pressed.clear()  # the clicks are for the menu
		return
	var seen := {}
	for p in get_tree().get_nodes_in_group("Player"):
		if not (p is Player and p.is_local):
			continue
		for arm: PlayerArm in [p.left_arm, p.right_arm]:
			seen[arm] = true
			var grab := &"grab_left" if arm.side < 0 else &"grab_right"
			var over := _button_under(arm, p) if arm.visible else ""
			_hover[arm] = over
			if over != "" and Input.is_action_pressed(grab):
				_pressed[arm] = over
			elif _pressed.has(arm):
				if over == _pressed[arm] and not Input.is_action_pressed(grab):
					press(over)
				_pressed.erase(arm)
	for arm in _hover.keys():
		if not seen.has(arm):
			_hover.erase(arm)
			_pressed.erase(arm)


## The button the arm's hand points at, or "".
func _button_under(arm: PlayerArm, player: Player) -> String:
	var from := arm.hand.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + arm._hand_forward() * REACH)
	q.exclude = [player.get_rid()]
	if is_instance_valid(arm.held):
		q.exclude += [arm.held.get_rid()]
	var hit := monitor.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.collider != _screen_body:
		return ""
	return button_at(screen_pixel(hit.position))


## World point on the screen -> pixel on the 800 x 450 screen.
func screen_pixel(world: Vector3) -> Vector2:
	var local := _screen.global_transform.affine_inverse() * world
	return Vector2((local.x + 0.5) * RES.x, (0.5 - local.y) * RES.y)


func button_at(pixel: Vector2) -> String:
	for text in _buttons:
		var b: Control = _buttons[text]
		if b.is_visible_in_tree() and b.get_global_rect().has_point(pixel):
			return text
	return ""


## Computer.SetButtonDown + the button handling of Computer.Update.
func press(text: String) -> void:
	print_debug("Pressed '%s'" % text)
	if text == "ORDERS" or text == "DELIVERY":
		_open_tab(text)
	if Net.is_guest():
		SharedWorld.ask_press(self, text)
	elif SUPPLIERS.has(text):
		order_truck(SUPPLIERS.find(text))


func _open_tab(text: String) -> void:
	tab = text
	_orders_view.visible = text == "ORDERS"
	_delivery_view.visible = text == "DELIVERY"


## Sends a truck with boxes from supplier `contents` (Box.Contents), unless
## one was sent less than a minute ago. Returns the truck, or null.
func order_truck(contents: int) -> TruckDriving:
	if _last_truck_time > -INF and _now <= _last_truck_time + TRUCK_DELAY:
		return null
	var root := get_tree().current_scene if get_tree().current_scene else get_tree().root
	var spawn := root.find_child("!TruckSPAWN", true, false) as Node3D
	if spawn == null:
		push_warning("Computer: no !TruckSPAWN in the level")
		return null
	var truck: Node3D = load(TRUCK).instantiate()
	var driving := truck.get_node("TruckDriving") as TruckDriving
	# Unity: Quaternion.Euler(0, 270, 0); the port mirrors Z, so the yaw is -270.
	truck.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(-270.0)), spawn.global_position)
	root.add_child(truck, true)
	driving.contents = contents  # after _ready, which reads the prefab's 0
	if cash_register:
		cash_register.refresh_display(-TRUCK_COST)
	_last_truck_time = _now
	return driving


## Seconds until another truck can be ordered (0 = now).
func truck_cooldown() -> float:
	if _last_truck_time == -INF:
		return 0.0
	return maxf(0.0, _last_truck_time + TRUCK_DELAY - _now)


# --- ORDERS tab ----------------------------------------------------------------

## Computer.AddFoodToTable / ClearFoodFromTable: the cards follow what every
## seat of each table has ordered right now.
func _update_orders() -> void:
	var orders: Array = []
	for i in 4:
		orders.append([])
	var tables := get_tree().get_nodes_in_group("table_seat")
	tables.sort_custom(func(a, b): return a.get_instance_id() < b.get_instance_id())
	for t in tables:
		if t is Table and t.table_number >= 1 and t.table_number <= 4 and not t.food_order.is_empty():
			orders[t.table_number - 1].append(t.food_order[0])
	for i in 4:
		var slots: Array = _table_slots[i]
		for s in slots.size():
			var tex: TextureRect = slots[s]
			var order: String = orders[i][s] if s < orders[i].size() else ""
			tex.texture = _order_texture(order) if order != "" else null


func _order_texture(order: String) -> Texture2D:
	if not _order_textures.has(order):
		var path := ORDER_MATERIAL % order.to_lower()
		var mat := load(path) as BaseMaterial3D if ResourceLoader.exists(path) else null
		_order_textures[order] = mat.albedo_texture if mat else null
	return _order_textures[order]


# --- building the screen ---------------------------------------------------------

## GScreen: the screen is the face of the monitor cube that Unity's
## -transform.forward points to (local +Z here).
func _build_screen() -> void:
	_viewport = SubViewport.new()
	_viewport.size = RES
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_screen = MeshInstance3D.new()
	_screen.name = "Screen"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_screen.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _viewport.get_texture()
	_screen.material_override = mat
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_screen.position = Vector3(0, 0, 0.51)
	monitor.add_child.call_deferred(_screen)

	_screen_body = StaticBody3D.new()
	_screen_body.name = "ScreenBody"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 1, 0.02)
	shape.shape = box
	_screen_body.add_child(shape)
	_screen_body.position = Vector3(0, 0, 0.51)
	monitor.add_child.call_deferred(_screen_body)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.size = RES
	_viewport.add_child(bg)

	# ORDERS: menus[0] (black) with the four table cards.
	_orders_view = _rect(bg, Vector2(5, 5), Vector2(790, 360), Color.BLACK)
	for i in 4:
		var w := 149.0 if i < 3 else 298.0
		var card := _rect(_orders_view, Vector2(11 + i * 158, 0), Vector2(w, 351), Color.WHITE)
		var head := _rect(card, Vector2.ZERO, Vector2(w, 56), Color.BLUE)
		_label(head, str(i + 1), 40, Color.WHITE)
		var slots: Array = []
		for s in TABLE_SEATS[i]:
			var col := 1 if s >= 2 else 0
			var pos := Vector2(15 + col * 140, 70 + (s % 2) * 140)
			var slot := _rect(card, pos, Vector2(119, 123), Color(1.0, 0.92, 0.92))
			var tex := TextureRect.new()
			tex.size = slot.size
			tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			slot.add_child(tex)
			slots.append(tex)
		_table_slots.append(slots)

	# DELIVERY: menus[1] with the three suppliers.
	_delivery_view = _rect(bg, Vector2(5, 5), Vector2(790, 360), Color.BLACK)
	_delivery_view.visible = false
	for l in 3:
		var x := 28.0 * (l + 1) + 221.0 * l - 5.0
		var card := _rect(_delivery_view, Vector2(x, 20), Vector2(221, 252), Color.WHITE)
		var title := _label(card, SUPPLIER_TITLES[l], 22, SUPPLIER_COLORS[l])
		title.size = Vector2(221, 36)
		var tex := TextureRect.new()
		tex.position = Vector2(10, 40)
		tex.size = Vector2(201, 205)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var path := str(field(SUPPLIER_FIELDS[l], ""))
		if path.begins_with("res://") and ResourceLoader.exists(path):
			var m := load(path) as BaseMaterial3D
			if m:
				tex.texture = m.albedo_texture
		card.add_child(tex)
		_button(_delivery_view, SUPPLIERS[l], Vector2(x, 280), Vector2(221, 72), 24, Color(0.0, 0.569, 1.0))

	# navBar[0]: ORDERS / DELIVERY.
	var nav := _rect(bg, Vector2(5, 370), Vector2(790, 72), Color.BLACK)
	_button(nav, "ORDERS", Vector2(45, 7), Vector2(300, 58), 26, Color.BLACK)
	_button(nav, "DELIVERY", Vector2(425, 7), Vector2(300, 58), 26, Color.BLACK)


func _rect(parent: Node, pos: Vector2, size: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _label(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.size = parent.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, pos: Vector2, size: Vector2, font_size: int, text_color: Color) -> ColorRect:
	var b := _rect(parent, pos, size, Color.WHITE)
	_label(b, text, font_size, text_color)
	_buttons[text] = b
	return b


## GButton colours: a slow pulse when idle, brighter when a hand points at
## it, pink while pressed. Supplier buttons turn green (their highlight).
func _update_button_colors() -> void:
	var hovered := {}
	for arm in _hover:
		if _hover[arm] != "":
			hovered[_hover[arm]] = true
	var pressed := {}
	for arm in _pressed:
		pressed[_pressed[arm]] = true
	for text in _buttons:
		var b: ColorRect = _buttons[text]
		var highlight := Color(0.5, 1.0, 0.5) if SUPPLIERS.has(text) else Color(0.85, 0.85, 1.0)
		if pressed.has(text):
			b.color = Color(1.0, 0.7, 0.7)
		elif hovered.has(text):
			b.color = highlight
		else:
			var pulse := clampf(sin(_now * 2.0) + 0.3, 0.0, 1.0)
			b.color = Color.WHITE.lerp(highlight, 0.3 * pulse)
