class_name CashRegister
extends UnityComponent
## Port of CashRegister.cs: tips dropped on the register add $2 to the
## display; the tip object is removed.

const TIP_VALUE := 2.0

var money := 100.0
var _display: Label3D


func _ready() -> void:
	money = float(field("money", 100.0))
	var area := trigger_area()
	var register := game_object().get_parent()
	_display = register.get_node_or_null("Display") as Label3D
	if area:
		area.body_entered.connect(_on_body_entered)


func look() -> Variant:
	return money


func show_look(what: Variant) -> void:
	money = what
	refresh_display()


func refresh_display(change := 0.0) -> void:
	money += change
	if _display:
		# Unity printed "$" + money: whole amounts without decimals.
		_display.text = "$%d" % int(money) if is_equal_approx(money, roundf(money)) else "$%.2f" % money


func _on_body_entered(b: Node3D) -> void:
	if b.name.contains("Tip") and not b.has_meta("held_by"):
		refresh_display(TIP_VALUE)
		b.queue_free()
