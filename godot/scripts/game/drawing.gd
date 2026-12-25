class_name Drawing
extends RefCounted
## A picture that is drawn on with the mouse: the page of the notepad, a page
## torn off it, the whiteboard. Online, what the player here draws shows at
## once, and SharedWorld tells the others, who draw the same strokes.

const WIPE := -1  ## in place of an ink: everything goes white
const MOST_POINTS := 1000  ## in one stroke that is told

var on: Node  ## the thing it is on, or the whiteboard
var image: Image
var texture: ImageTexture
var inks: Array[Ink] = []

var _is_shown := true


## Something to draw with: at each point it colours `rows` of pixels around it.
class Ink:
	var color: Color
	var rows: Array[Rect2i] = []
	var step: float  ## pixels between the points of a line

	static func square(of_color: Color, size: int, line_step: float) -> Ink:
		var ink := Ink.new()
		ink.color = of_color
		ink.rows.append(Rect2i(0, 0, size, size))
		ink.step = line_step
		return ink

	static func disc(of_color: Color, radius: int) -> Ink:
		var ink := Ink.new()
		ink.color = of_color
		for y in range(-radius, radius + 1):
			var half := int(sqrt(float(radius * radius - y * y)))
			ink.rows.append(Rect2i(-half, y, half * 2 + 1, 1))
		ink.step = radius * 0.5
		return ink


func _init(is_on: Node, size: Vector2i, with_inks: Array[Ink]) -> void:
	on = is_on
	inks = with_inks
	image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	texture = ImageTexture.create_from_image(image)


## The player here draws a line, or a dot where `from` is `to`.
func draw(ink: int, from: Vector2i, to: Vector2i) -> void:
	from = _inside(from)
	to = _inside(to)
	_line(inks[ink], from, to)
	SharedWorld.drew(self, ink, from, to)


## Draws what somebody drew: a line through `points` (see to_int).
func stroke(ink: int, points: PackedInt32Array) -> void:
	if ink == WIPE:
		wipe()
		return
	var from := to_point(points[0])
	for point in points:
		_line(inks[ink], from, to_point(point))
		from = to_point(point)


## A clean white page.
func wipe() -> void:
	image.fill(Color.WHITE)
	_show_soon()


## Takes over what is in `part` of another drawing.
func copy(other: Drawing, part: Rect2i) -> void:
	image.blit_rect(other.image, part, Vector2i.ZERO)
	_show_soon()


## The whole picture in few bytes, for who comes in later.
func packed() -> PackedByteArray:
	return image.get_data().compress(FileAccess.COMPRESSION_ZSTD)


func unpack(bytes: PackedByteArray) -> void:
	var data := bytes.decompress(image.get_data_size(), FileAccess.COMPRESSION_ZSTD)
	if data.size() == image.get_data_size():
		image.set_data(image.get_width(), image.get_height(), false, image.get_format(), data)
		_show_soon()


## A point as it is told: both numbers in one.
static func to_int(point: Vector2i) -> int:
	return point.x | point.y << 16


func to_point(told: int) -> Vector2i:
	return _inside(Vector2i(told & 0xFFFF, told >> 16))


func _inside(point: Vector2i) -> Vector2i:
	return point.clamp(Vector2i.ZERO, image.get_size() - Vector2i.ONE)


## Both ends are always drawn, so that the same strokes make the same picture
## however they were cut in pieces.
func _line(ink: Ink, from: Vector2i, to: Vector2i) -> void:
	var all := Rect2i(Vector2i.ZERO, image.get_size())
	var steps := maxi(ceili(Vector2(to - from).length() / ink.step), 1) if from != to else 0
	for i in steps + 1:
		var at := Vector2i(Vector2(from).lerp(Vector2(to), float(i) / maxi(steps, 1)))
		for row in ink.rows:
			var pixels := Rect2i(row.position + at, row.size).intersection(all)
			if pixels.has_area():
				image.fill_rect(pixels, ink.color)
	_show_soon()


## (Once per frame, however much is drawn in it.)
func _show_soon() -> void:
	if _is_shown:
		_is_shown = false
		_show.call_deferred()


func _show() -> void:
	_is_shown = true
	texture.update(image)
