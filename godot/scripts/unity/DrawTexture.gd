class_name DrawTexture
extends UnityComponent
## Port of DrawTexture.cs: something to draw on (the notepad) or a drawing
## (a page torn off it). The Unity "TextureDraw" shader multiplied the
## background texture by a "_Drawing" texture; here the drawing is the
## material's detail texture in multiply mode, a 512 x 512 image (256 x 256
## on a torn page) that the pencil paints black.
##
## While nobody has gone through the tutorial, the notepad shows instructions
## (which hand, use, tear) instead of the drawing; the first page torn off
## says "you can now draw". (In the original the tutorial images were in the
## materials' background slot, so the notepad would have shown none.)

const SIZE := 512
const BRUSH := 4  ## DrawOnTexture brushSize
const STEP := 3.0  ## gaps longer than this many pixels are filled in
## The page of the notepad, torn off as a 256 x 256 drawing
## (GetPixels(228, 15, 256, 256), Unity counting rows from the bottom).
const PAGE := Rect2i(228, SIZE - 15 - 256, 256, 256)
const PAPER_SCENE := "res://assets/Resources/prefabs/drawing/paper.tscn"
const DRAWABLE_LAYER := 21  ## Unity layer "Drawable" (the notepad)

var editable := true
var seen_tutorial := false
var image: Image

var _texture: ImageTexture
var _material: StandardMaterial3D
var _mesh: MeshInstance3D
var _faces := PackedVector3Array()  ## mesh triangles, for the UV under the pencil
var _uvs := PackedVector2Array()
var _last_pixel = null  ## Vector2i of the stroke in progress (FirstPersonControl.lastDrawPosition)
var _shown_tutorial := ""


func _ready() -> void:
	var body := game_object()
	body.set_meta("draw_texture", self)
	editable = bool(field("editable", 1))
	seen_tutorial = bool(field("seenTutorial", 0))
	_mesh = renderer()
	if _mesh == null:
		return
	var base := _mesh.get_surface_override_material(0)
	_material = (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
	_material.detail_enabled = true
	_material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	_material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
	_mesh.set_surface_override_material(0, _material)
	_read_faces()
	if bool(field("initNewTexOnStart", 0)) or editable:
		new_tex()
	else:
		set_image(_blank(SIZE))


static func of(node: Node) -> DrawTexture:
	if node and node.has_meta("draw_texture"):
		return node.get_meta("draw_texture") as DrawTexture
	return null


func _process(_delta: float) -> void:
	if not editable or seen_tutorial:
		return
	# Tutorial pages: what to do next, by hand and by state.
	var usable := ObjectUsable.of(game_object())
	var page := "generalTutorial"
	if usable and usable.holding_side != 0:
		var right := usable.holding_side > 0
		if usable.being_used:
			page = "usingRightHandTutorial" if right else "usingLeftHandTutorial"
		else:
			page = "rightHandTutorial" if right else "leftHandTutorial"
	_show_tutorial(page)


## Paints the stroke under `uv` (the point the pencil touches), joining it
## to the previous point of the same stroke.
func draw_at(uv: Vector2) -> void:
	if image == null:
		return
	var px := Vector2i(int(uv.x * image.get_width()), int(uv.y * image.get_height()))
	if _last_pixel != null:
		var from: Vector2i = _last_pixel
		var gap := Vector2(px - from).length()
		if gap > STEP:
			var steps := roundi(gap / STEP)
			for j in steps:
				var p := Vector2(from).lerp(Vector2(px), float(j) / steps)
				_stamp(Vector2i(p))
	_last_pixel = px
	_stamp(px)
	_texture.update(image)


## SetLastDraw(zero): the next point starts a new stroke.
func end_stroke() -> void:
	_last_pixel = null


func _stamp(p: Vector2i) -> void:
	image.fill_rect(Rect2i(p.x, p.y, BRUSH, BRUSH).intersection(Rect2i(0, 0, image.get_width(), image.get_height())), Color.BLACK)


## NewTex: a clean white page.
func new_tex() -> void:
	set_image(_blank(SIZE))
	end_stroke()


func set_image(img: Image) -> void:
	image = img
	_texture = ImageTexture.create_from_image(image)
	if _material:
		_material.detail_albedo = _texture
	_shown_tutorial = ""


static func _blank(size: int) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return img


func _show_tutorial(page: String) -> void:
	if page == _shown_tutorial or _material == null:
		return
	_shown_tutorial = page
	var mat_path: String = field(page, "")
	if mat_path.begins_with("res://") and ResourceLoader.exists(mat_path):
		var mat := load(mat_path) as StandardMaterial3D
		_material.detail_albedo = mat.albedo_texture
	else:
		_material.detail_albedo = _texture


## MoveNotePageToPaper: tears the page off into a new paper (in the world,
## at `xform`), and starts a clean page. Before the tutorial is done the
## paper says "you can now draw" instead.
func tear_page(xform: Transform3D) -> RigidBody3D:
	var paper := (load(PAPER_SCENE) as PackedScene).instantiate() as RigidBody3D
	spawn_in_world(paper)
	paper.global_transform = xform
	var drawing := DrawTexture.of(paper)
	if drawing:
		if seen_tutorial:
			drawing.set_image(image.get_region(PAGE))
		else:
			var tut := load(String(field("paperTutorial", ""))) as StandardMaterial3D
			drawing.set_image(tut.albedo_texture.get_image() if tut else _blank(256))
	seen_tutorial = true
	new_tex()
	return paper


# ------------------------------------------------------------ pencil UV ----

func _read_faces() -> void:
	var mdt := MeshDataTool.new()
	if mdt.create_from_surface(_mesh.mesh as ArrayMesh, 0) != OK:
		return
	for f in mdt.get_face_count():
		for k in 3:
			var v := mdt.get_face_vertex(f, k)
			_faces.append(mdt.get_vertex(v))
			_uvs.append(mdt.get_vertex_uv(v))


## Where the ray from `origin` along `dir` (world space) first meets the
## drawing's mesh: {"point": world position, "uv": texture coordinate
## (RaycastHit.textureCoord)}, or null.
func uv_on_ray(origin: Vector3, dir: Vector3) -> Variant:
	if _mesh == null or _faces.is_empty():
		return null
	var xf := _mesh.global_transform
	var inv := xf.affine_inverse()
	var o := inv * origin
	var d := inv.basis * dir
	var best_t := INF
	var best_uv = null
	var best_point := Vector3.ZERO
	for i in range(0, _faces.size(), 3):
		var a := _faces[i]
		var b := _faces[i + 1]
		var c := _faces[i + 2]
		var hit = Geometry3D.ray_intersects_triangle(o, d, a, b, c)
		if hit == null:
			hit = Geometry3D.ray_intersects_triangle(o, d, a, c, b)  # either winding
		if hit == null:
			continue
		var t := (hit as Vector3 - o).length()
		if t < best_t:
			best_t = t
			var w := Geometry3D.get_triangle_barycentric_coords(hit, a, b, c)
			best_uv = _uvs[i] * w.x + _uvs[i + 1] * w.y + _uvs[i + 2] * w.z
			best_point = xf * (hit as Vector3)
	if best_uv == null:
		return null
	return {"point": best_point, "uv": best_uv}
