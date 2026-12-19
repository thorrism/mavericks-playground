class_name Looks
## Makes the school look real instead of blocky - two things, both optional:
##
## 1. REAL SURFACES. A folder in textures/ (say textures/plaster/) holding a photo-scanned material:
##      albedo.jpg     the colours           (needed)
##      normal.jpg     the bumps and cracks  (OpenGL style - "NormalGL" on ambientCG, "nor_gl" on Poly Haven)
##      roughness.jpg  shiny vs. dull        (optional)
##    The texture is wrapped round each wall/floor by WORLD position, so neighbouring wall tiles join up
##    with no seams - the whole room reads as one smooth plastered wall. Get new ones with
##    tools/get_textures.py.  Which surface goes where: "surfaces" in kinder.gd THEMES.
##
## 2. REAL PROPS. A .glb in props/ (made in Meshy, shrunk by tools/build_prop.py) replaces the blocks
##    for that thing. props/<theme>/<name>.glb wins over props/<name>.glb, so the library can have
##    bookcases while the hallway has lockers in the same "shelf" slot. The game scales each model
##    to fit its tile, so the size it came out of Meshy doesn't matter. Collisions stay the
##    simple invisible boxes they always were. Also: blocks (spilt toys), cupboard-door, grass, street-lamp, hedge (playground walls), button, door, exit-door, lamp, and toy (or
##    toy1 ... toy6 for a different one each).
##
## 3. PICTURES. pictures/poster1.png, poster2.png ... hang on the walls and lie on the floor as kids'
##    drawings. Blood handprints and puddles are painted on from textures/decals/.
##
## Anything missing falls back to the old coloured blocks, so nothing breaks.

## How many metres one copy of each texture covers before it repeats. Not listed = 2 m.
const TEXTURE_METRES := {
	"plaster": 2.5, "linoleum": 2.0, "ceiling_tiles": 2.4, "wood_floor": 2.5, "concrete": 3.0,
	"grass": 3.0, "hedge": 2.0, "wood": 1.2, "metal": 1.5,
}

static var _materials: Dictionary = {}   # "plaster|<tint>" -> StandardMaterial3D (shared: cheap on the iPhone)
static var _props: Dictionary = {}
static var _pictures: Dictionary = {}     # "res://pictures/poster" -> ["...poster1.png", ...]       # "classroom/table" -> PackedScene or null


static func has_surface(surface: String) -> bool:
	return surface != "" and ResourceLoader.exists("res://textures/%s/albedo.jpg" % surface)


## A real-looking material for `surface`, tinted `tint` (white = the photo's own colours).
## null if that texture isn't there - the caller keeps its flat colour.
static func surface(surface: String, tint := Color.WHITE) -> StandardMaterial3D:
	if not has_surface(surface):
		return null
	var key := "%s|%s" % [surface, tint.to_html()]
	if _materials.has(key):
		return _materials[key]
	var dir := "res://textures/%s/" % surface
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(dir + "albedo.jpg")
	mat.albedo_color = tint
	if ResourceLoader.exists(dir + "normal.jpg"):
		mat.normal_enabled = true
		mat.normal_texture = load(dir + "normal.jpg")
		mat.normal_scale = 1.0
	if ResourceLoader.exists(dir + "roughness.jpg"):
		mat.roughness_texture = load(dir + "roughness.jpg")
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
		mat.roughness = 1.0
	else:
		mat.roughness = 0.85
	# wrap by world position: one continuous surface across every box it's on
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_triplanar_sharpness = 8.0
	mat.uv1_scale = Vector3.ONE / float(TEXTURE_METRES.get(surface, 2.0))
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[key] = mat
	return mat


## The model for prop `name` in this theme, or null if nobody has made one yet.
static func prop_scene(theme_name: String, name: String) -> PackedScene:
	var key := "%s/%s" % [theme_name, name]
	if _props.has(key):
		return _props[key]
	var scene: PackedScene = null
	for path in ["res://props/%s/%s.glb" % [theme_name, name], "res://props/%s.glb" % name]:
		if ResourceLoader.exists(path):
			scene = load(path)
			break
	_props[key] = scene
	return scene


## Put prop `name` under `parent` at `pos`, turned `yaw`, scaled to fit inside `fit` (width x height x
## depth, metres) and standing on the floor. `stretch` fills `fit` exactly instead of keeping the model's
## shape (for doors, which must fill their doorway). Returns the model, or null if there isn't one.
## `sink` pushes that share of its height below the floor (tree roots).
static func place_prop(parent: Node3D, theme_name: String, name: String, pos: Vector3, fit: Vector3, yaw := 0.0, stretch := false, sink := 0.0) -> Node3D:
	var scene := prop_scene(theme_name, name)
	if scene == null:
		return null
	var model: Node3D = scene.instantiate()
	var box := _bounds(model, Transform3D.IDENTITY)
	if box.size.x <= 0.0001 or box.size.y <= 0.0001:
		model.queue_free()
		return null
	var s3 := Vector3(fit.x / maxf(box.size.x, 0.0001), fit.y / box.size.y, fit.z / maxf(box.size.z, 0.0001))
	var s := minf(s3.y, minf(s3.x, s3.z))
	if not stretch:
		s3 = Vector3.ONE * s
	var holder := Node3D.new()
	holder.name = "Prop_" + name
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)
	model.scale = s3
	# centre it on the spot, feet on the floor
	var centre := box.get_center()
	model.position = Vector3(-centre.x * s3.x, -box.position.y * s3.y - sink * box.size.y * s3.y, -centre.z * s3.z)
	holder.add_child(model)
	return model


## The pictures called <prefix>1.png, <prefix>2.png ... (or .jpg) in `folder` - posters are made in
## Meshy's Image tab and dropped in pictures/. Empty if there are none.
static func pictures(prefix: String, folder := "res://pictures/") -> Array[String]:
	var key := folder + prefix
	if _pictures.has(key):
		return _pictures[key]
	var found: Array[String] = []
	for i in range(1, 21):
		for ext in ["png", "jpg"]:
			var path := "%s%s%d.%s" % [folder, prefix, i, ext]
			if ResourceLoader.exists(path):
				found.append(path)
	_pictures[key] = found
	return found


## A flat picture facing +Z, `size` metres, under `parent`. `see_through` for blood and puddles
## (painted on, glossy), not for paper.
static func picture(parent: Node3D, path: String, size: Vector2, see_through: bool, offset := Vector3.ZERO) -> MeshInstance3D:
	var key := path + ("|t" if see_through else "")
	var mat: StandardMaterial3D = _materials.get(key)
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_texture = load(path)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED   # walls face both ways; this way it shows on either
		if see_through:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			mat.roughness = 0.25
			mat.metallic_specular = 0.7
		else:
			mat.roughness = 0.95
		_materials[key] = mat
	var quad := QuadMesh.new()
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = mat
	mi.position = offset
	parent.add_child(mi)
	return mi


## Tint every mesh in `model` by multiplying its colours with `color` (doors take their button's colour).
static func tint(model: Node, color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = mat
	if model is MeshInstance3D:
		(model as MeshInstance3D).material_overlay = mat


## Size of everything visible in `node` (and below), in the space of whoever holds it.
static func _bounds(node: Node, xform: Transform3D) -> AABB:
	var t := xform
	if node is Node3D:
		t = xform * (node as Node3D).transform
	var box := AABB()
	var first := true
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		box = t * (node as MeshInstance3D).mesh.get_aabb()
		first = false
	for child in node.get_children():
		var b := _bounds(child, t)
		if b.size == Vector3.ZERO:
			continue
		box = b if first else box.merge(b)
		first = false
	return box
