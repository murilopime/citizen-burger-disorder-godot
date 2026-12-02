class_name BurgerMenu
## Port of the static Menu class (menu.cs): the burgers customers can order,
## and how a served burger is checked and scored against an order.

const T := Food.Type

## Ingredients from the bottom bun up; each recipe ends with the top bun.
const RECIPES := {
	"Citizen": [T.PATTY, T.CHEESE, T.LETTUCE, T.TOP_BUN],
	"Family": [T.PATTY, T.CHEESE, T.BUN, T.PATTY, T.CHEESE, T.LETTUCE, T.TOP_BUN],
	"Worker": [T.PATTY, T.CHEESE, T.PATTY, T.CHEESE, T.TOP_BUN],
	"President": [T.CHEESE, T.PATTY, T.LETTUCE, T.TOMATO, T.TOMATO, T.TOP_BUN],
	"Mayor": [T.PATTY, T.LETTUCE, T.TOMATO, T.TOMATO, T.BACON, T.BACON, T.TOP_BUN],
	"Boss": [T.PATTY, T.CHEESE, T.PATTY, T.BACON, T.BACON, T.TOP_BUN],
}
const ITEM_NAMES: Array[String] = ["Citizen", "Family", "Worker", "President", "Mayor", "Boss"]
const MAX_SCORE := {"Citizen": 4, "Family": 8, "Worker": 6, "President": 5, "Mayor": 5, "Boss": 6}

## Speech-bubble picture of each order.
const ORDER_MATERIAL := "res://assets/Resources/ui/materials/%s.tres"


static func random_order() -> String:
	return ITEM_NAMES[randi() % ITEM_NAMES.size()]


static func _stack_of(food: Food) -> Array[Food]:
	if food == null or not is_instance_valid(food):
		return []
	var stack := BurgerStacking.of(food.body)
	return stack.food_on_burger if stack else []


## Menu.CompareAgainstFood: the burger is exactly the recipe, in order.
static func matches(order: String, food: Food) -> bool:
	if food == null or food.type != Food.Type.BUN or not RECIPES.has(order):
		return false
	var stack := _stack_of(food)
	var recipe: Array = RECIPES[order]
	if stack.size() != recipe.size():
		return false
	for i in stack.size():
		if not is_instance_valid(stack[i]) or stack[i].type != recipe[i]:
			return false
	return true


## Menu.ScoreFood: points for each wanted ingredient (cooked meat, fresh
## veg), minus one for each ingredient that does not belong.
static func score(order: String, food: Food) -> float:
	var stack := _stack_of(food)
	if stack.is_empty():
		return 0.0
	var wanted: Array = (RECIPES.get(order, RECIPES["Citizen"]) as Array).slice(0, -1)
	var left: Array = stack.duplicate()
	var s := 0.0
	for idx in range(left.size() - 1, -1, -1):
		var f: Food = left[idx]
		if not is_instance_valid(f):
			continue
		var k := wanted.find(f.type)
		if k == -1:
			continue
		wanted[k] = -1  # used up
		match f.type:
			Food.Type.BACON:
				s += 0.5
				if f.cooked < 0.8:
					s *= f.cooked
				s *= 1.0 - f.overcooked
			Food.Type.TOMATO:
				s += 0.5
				s *= 1.0 - f.cooked
				s *= 1.0 - f.overcooked
			Food.Type.PATTY:
				s += 2.0
				if f.cooked < 0.8:
					s *= f.cooked
				s *= 1.0 - f.overcooked
			_:
				s += 1.0
				s *= 1.0 - f.cooked
				s *= 1.0 - f.overcooked
		left.remove_at(idx)
	for f in left:
		if is_instance_valid(f) and f.type != Food.Type.TOP_BUN:
			s -= 1.0
	return roundf(s)
