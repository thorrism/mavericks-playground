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
##    simple invisible boxes they always were.
##
## Anything missing falls back to the old coloured blocks, so nothing breaks.

## How many metres one copy of each texture covers before it repeats. Not listed = 2 m.
const TEXTURE_METRES := {
	"plaster": 2.5, "linoleum": 2.0, "ceiling_tiles": 2.4, "wood_floor": 2.5, "concrete": 3.0,
	"grass": 3.0, "hedge": 2.0, "wood": 1.2, "metal": 1.5,
}

static var _materials: Dictionary = {}   # "plaster|<tint>" -> StandardMaterial3D (shared: cheap on the iPhone)
static var _props: Dictionary = {}       # "classroom/table" -> PackedScene or null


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
## depth, metres) and standing on the floor. Returns the model, or null if there isn't one.
static func place_prop(parent: Node3D, theme_name: String, name: String, pos: Vector3, fit: Vector3, yaw := 0.0) -> Node3D:
	var scene := prop_scene(theme_name, name)
	if scene == null:
		return null
	var model: Node3D = scene.instantiate()
	var box := _bounds(model, Transform3D.IDENTITY)
	if box.size.x <= 0.0001 or box.size.y <= 0.0001:
		model.queue_free()
		return null
	var s := minf(fit.y / box.size.y, minf(fit.x / maxf(box.size.x, 0.0001), fit.z / maxf(box.size.z, 0.0001)))
	var holder := Node3D.new()
	holder.name = "Prop_" + name
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)
	model.scale = Vector3.ONE * s
	# centre it on the spot, feet on the floor
	var centre := box.get_center()
	model.position = Vector3(-centre.x * s, -box.position.y * s, -centre.z * s)
	holder.add_child(model)
	return model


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
