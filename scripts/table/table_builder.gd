class_name TableBuilder
extends Node3D

## Procedural 3D poker table: elliptical felt, wooden rail with brass inlay,
## pedestal, chairs, cards, chips and the dealer button.

const TABLE_TOP_Y := 0.76
const FELT_A := 1.58
const FELT_B := 0.96
const RAIL_A := 1.80
const RAIL_B := 1.18
const SEAT_A := 2.12
const SEAT_B := 1.46
const CARD_W := 0.150
const CARD_H := 0.210
const BOARD_Z := -0.10
const POT_Z := -0.52
const SEGMENTS := 128

const CHIP_DENOMS: Array[int] = [1000, 500, 100, 25, 5]
const CHIP_COLORS := {
	1000: [Color("cfa03d"), Color("17191e"), Color("fcf9f1")],
	500: [Color("5a2b7e"), Color("efce88"), Color("faf7ef")],
	100: [Color("191d23"), Color("e2b459"), Color("f9f6ee")],
	25: [Color("0d6b44"), Color("f5f1e6"), Color("faf7ef")],
	5: [Color("b32026"), Color("f7f3e9"), Color("faf7ef")],
}

var card_art: CardArt
var board_root: Node3D
var pot_root: Node3D
var seats_root: Node3D
var seat_top_anchors: Array[Vector3] = []
var seat_floor_positions: Array[Vector3] = []
var seat_angles: Array[float] = []

var _card_mesh: PlaneMesh
var _card_materials: Dictionary = {}     # card_id -> StandardMaterial3D
var _back_material: StandardMaterial3D
var _chip_mesh: CylinderMesh
var _chip_materials: Dictionary = {}
var _felt_mat: StandardMaterial3D
var _wood_mat: StandardMaterial3D
var _brass_mat: StandardMaterial3D
var _leather_mat: StandardMaterial3D
var _noise_tex: NoiseTexture2D


func build() -> void:
	name = "Table"
	card_art = CardArt.new()
	add_child(card_art)
	_make_materials()
	_build_table()
	_build_floor()
	board_root = Node3D.new()
	board_root.name = "Board"
	board_root.position.y = TABLE_TOP_Y
	add_child(board_root)
	pot_root = Node3D.new()
	pot_root.name = "Pot"
	pot_root.position.y = TABLE_TOP_Y
	add_child(pot_root)
	seats_root = Node3D.new()
	seats_root.name = "Seats"
	seats_root.position.y = TABLE_TOP_Y
	add_child(seats_root)
	_compute_seats()


# ---------------------------------------------------------------------------
# Materials
# ---------------------------------------------------------------------------

func _make_materials() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.5
	_noise_tex = NoiseTexture2D.new()
	_noise_tex.width = 512
	_noise_tex.height = 512
	_noise_tex.seamless = true
	_noise_tex.generate_mipmaps = true
	_noise_tex.noise = noise
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.82, 0.82, 0.82))
	ramp.set_color(1, Color(1, 1, 1))
	_noise_tex.color_ramp = ramp

	_felt_mat = StandardMaterial3D.new()
	_felt_mat.albedo_color = Color("2f6b53")
	_felt_mat.albedo_texture = _noise_tex
	_felt_mat.uv1_scale = Vector3(26, 15, 1)
	_felt_mat.roughness = 0.95
	_felt_mat.metallic = 0.0
	_felt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_wood_mat = StandardMaterial3D.new()
	_wood_mat.albedo_color = Color("33241c")
	_wood_mat.albedo_texture = _noise_tex
	_wood_mat.uv1_scale = Vector3(2, 14, 1)
	_wood_mat.roughness = 0.5
	_wood_mat.metallic = 0.04
	_wood_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_brass_mat = StandardMaterial3D.new()
	_brass_mat.albedo_color = Color("d9b877")
	_brass_mat.metallic = 0.6
	_brass_mat.roughness = 0.32
	_brass_mat.emission_enabled = true
	_brass_mat.emission = Color("6b4d18")
	_brass_mat.emission_energy_multiplier = 0.35
	_brass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_leather_mat = StandardMaterial3D.new()
	_leather_mat.albedo_color = Color("171a1c")
	_leather_mat.roughness = 0.66
	_leather_mat.metallic = 0.0

	_card_mesh = PlaneMesh.new()
	_card_mesh.size = Vector2(CARD_W, CARD_H)
	_card_mesh.subdivide_width = 1
	_card_mesh.subdivide_depth = 1

	_back_material = StandardMaterial3D.new()
	_back_material.albedo_texture = card_art.back_texture()
	_back_material.roughness = 0.62
	_back_material.metallic = 0.0
	_back_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_back_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	_chip_mesh = CylinderMesh.new()
	_chip_mesh.top_radius = 0.029
	_chip_mesh.bottom_radius = 0.029
	_chip_mesh.height = 0.0072
	_chip_mesh.radial_segments = 32
	_chip_mesh.rings = 1
	_chip_mesh.cap_top = true
	_chip_mesh.cap_bottom = true


func _chip_material(denom: int) -> ShaderMaterial:
	if _chip_materials.has(denom):
		return _chip_materials[denom]
	var cols: Array = CHIP_COLORS[denom]
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/table/chip.gdshader")
	mat.set_shader_parameter("base_color", cols[0])
	mat.set_shader_parameter("stripe_color", cols[1])
	mat.set_shader_parameter("inlay_color", cols[2])
	_chip_materials[denom] = mat
	return mat


# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------

func _mesh_instance(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent != null else self).add_child(mi)
	return mi


## Builds a quad strip between consecutive elliptical rings.
## profile: Array of {a, b, y}. Normals point outward/up regardless of winding.
func _ring_surface(profile: Array, segments: int = SEGMENTS, uv_v: Array = []) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	for ring_i in profile.size() - 1:
		var r0: Dictionary = profile[ring_i]
		var r1: Dictionary = profile[ring_i + 1]
		var v0: float = float(ring_i) / float(profile.size() - 1)
		var v1: float = float(ring_i + 1) / float(profile.size() - 1)
		if uv_v.size() > ring_i + 1:
			v0 = uv_v[ring_i]
			v1 = uv_v[ring_i + 1]
		for i in segments:
			var t0 := TAU * float(i) / float(segments)
			var t1 := TAU * float(i + 1) / float(segments)
			var p00 := Vector3(r0["a"] * cos(t0), r0["y"], r0["b"] * sin(t0))
			var p01 := Vector3(r0["a"] * cos(t1), r0["y"], r0["b"] * sin(t1))
			var p10 := Vector3(r1["a"] * cos(t0), r1["y"], r1["b"] * sin(t0))
			var p11 := Vector3(r1["a"] * cos(t1), r1["y"], r1["b"] * sin(t1))

			var mid: Vector3 = (p00 + p10 + p11 + p01) * 0.25
			var n: Vector3 = (p10 - p00).cross(p11 - p00).normalized()
			var radial := Vector3(mid.x, 0.0, mid.z)
			if radial.length() > 0.001 and n.dot(radial) < 0.0:
				n = -n

			var base := verts.size()
			verts.append(p00); verts.append(p10); verts.append(p11)
			verts.append(p00); verts.append(p11); verts.append(p01)
			for k in 6:
				normals.append(n)
			uvs.append(Vector2(float(i) / float(segments) * 4.0, v0))
			uvs.append(Vector2(float(i) / float(segments) * 4.0, v1))
			uvs.append(Vector2(float(i + 1) / float(segments) * 4.0, v1))
			uvs.append(Vector2(float(i) / float(segments) * 4.0, v0))
			uvs.append(Vector2(float(i + 1) / float(segments) * 4.0, v1))
			uvs.append(Vector2(float(i + 1) / float(segments) * 4.0, v0))
			indices.append_array([base, base + 2, base + 1, base + 3, base + 5, base + 4])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _disc_surface(a: float, b: float, segments: int = SEGMENTS) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.append(Vector3.ZERO)
	normals.append(Vector3.UP)
	uvs.append(Vector2(0.5, 0.5))
	for i in segments + 1:
		var t := TAU * float(i) / float(segments)
		verts.append(Vector3(a * cos(t), 0.0, b * sin(t)))
		normals.append(Vector3.UP)
		uvs.append(Vector2(cos(t) * 0.5 + 0.5, sin(t) * 0.5 + 0.5))
	for i in segments:
		indices.append_array([0, i + 1, i + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_table() -> void:
	var surface := Node3D.new()
	surface.name = "Surface"
	surface.position = Vector3(0, TABLE_TOP_Y, 0)
	add_child(surface)

	# felt
	var felt := _mesh_instance(_disc_surface(FELT_A, FELT_B), _felt_mat, Vector3.ZERO, surface)
	felt.name = "Felt"
	felt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# inner betting line
	var line_profile := [
		{"a": FELT_A * 0.66, "b": FELT_B * 0.66, "y": 0.0006},
		{"a": FELT_A * 0.664, "b": FELT_B * 0.664, "y": 0.0006},
		{"a": FELT_A * 0.671, "b": FELT_B * 0.671, "y": 0.0006},
		{"a": FELT_A * 0.675, "b": FELT_B * 0.675, "y": 0.0006},
	]
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.83, 0.78, 0.58, 0.12)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	line_mat.roughness = 0.7
	line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_instance(_ring_surface(line_profile), line_mat, Vector3.ZERO, surface)

	# rail: felt edge -> bullnose -> outer skirt -> underside
	var rail_profile := [
		{"a": FELT_A, "b": FELT_B, "y": 0.0},
		{"a": FELT_A + 0.012, "b": FELT_B + 0.010, "y": 0.030},
		{"a": FELT_A + 0.040, "b": FELT_B + 0.030, "y": 0.048},
		{"a": RAIL_A - 0.030, "b": RAIL_B - 0.022, "y": 0.050},
		{"a": RAIL_A, "b": RAIL_B, "y": 0.030},
		{"a": RAIL_A, "b": RAIL_B, "y": -0.055},
		{"a": RAIL_A - 0.02, "b": RAIL_B - 0.015, "y": -0.075},
	]
	var rail := _mesh_instance(_ring_surface(rail_profile), _wood_mat, Vector3.ZERO, surface)
	rail.name = "Rail"

	# brass inlay on the rail crest
	var inlay_profile := [
		{"a": FELT_A + 0.048, "b": FELT_B + 0.036, "y": 0.0505},
		{"a": FELT_A + 0.058, "b": FELT_B + 0.043, "y": 0.0505},
	]
	_mesh_instance(_ring_surface(inlay_profile), _brass_mat, Vector3.ZERO, surface)

	# spade monogram on the felt
	var spade := Label3D.new()
	spade.text = "♠"
	spade.font = Design.sans(400)
	spade.font_size = 256
	spade.pixel_size = 0.00155
	spade.modulate = Color(0.92, 0.84, 0.64, 0.18)
	spade.shaded = false
	spade.double_sided = false
	spade.no_depth_test = false
	spade.rotation_degrees = Vector3(-90, 0, 0)
	spade.position = Vector3(0, 0.0012, -0.02)
	spade.outline_size = 0
	surface.add_child(spade)

	# pedestal + base
	var pedestal := _mesh_instance(_ring_surface([
		{"a": 0.62, "b": 0.62, "y": 0.0},
		{"a": 0.56, "b": 0.56, "y": -0.14},
		{"a": 0.34, "b": 0.34, "y": -0.36},
		{"a": 0.30, "b": 0.30, "y": -0.66},
		{"a": 0.52, "b": 0.52, "y": -0.72},
		{"a": 0.54, "b": 0.54, "y": -0.76},
	], 96), _wood_mat, Vector3(0, TABLE_TOP_Y - 0.075, 0))
	pedestal.name = "Pedestal"

	var under := _mesh_instance(_disc_surface(RAIL_A - 0.02, RAIL_B - 0.015, 96), _leather_mat, Vector3(0, TABLE_TOP_Y - 0.075, 0))
	under.rotation_degrees = Vector3(180, 0, 0)
	under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_floor() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(26, 26)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("0b0d0e")
	mat.roughness = 0.5
	mat.metallic = 0.08
	var floor_mi := _mesh_instance(plane, mat, Vector3(0, 0.0, 0))
	floor_mi.name = "Floor"
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# soft pool of light under the table
	var disc := _disc_surface(3.2, 3.2, 64)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.10, 0.11, 0.10, 0.20)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_instance(disc, glow, Vector3(0, 0.003, 0))


func _compute_seats() -> void:
	seat_top_anchors.clear()
	seat_floor_positions.clear()
	seat_angles.clear()
	for i in PokerEngine.MAX_SEATS:
		var angle := deg_to_rad(90.0 + 45.0 * i)
		seat_angles.append(angle)
		seat_top_anchors.append(Vector3(RAIL_A * 0.98 * cos(angle), TABLE_TOP_Y + 0.02, RAIL_B * 0.98 * sin(angle)))
		seat_floor_positions.append(Vector3(SEAT_A * cos(angle), 0.0, SEAT_B * sin(angle)))


# ---------------------------------------------------------------------------
# Cards
# ---------------------------------------------------------------------------

func _card_material(card_id: int) -> StandardMaterial3D:
	if _card_materials.has(card_id):
		return _card_materials[card_id]
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = card_art.face_texture(card_id)
	mat.roughness = 0.72
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_card_materials[card_id] = mat
	return mat


func make_card(card_id: int, face_up: bool, parent: Node3D = null) -> Node3D:
	var holder := Node3D.new()
	var face := MeshInstance3D.new()
	face.mesh = _card_mesh
	face.material_override = _card_material(card_id) if face_up else _back_material
	face.position = Vector3(0, 0.0016, 0)
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(face)
	holder.set_meta("card_id", card_id)
	holder.set_meta("face_up", face_up)
	holder.set_meta("face", face)
	(parent if parent != null else board_root).add_child(holder)
	return holder


func set_card_face(holder: Node3D, card_id: int, face_up: bool) -> void:
	holder.set_meta("card_id", card_id)
	holder.set_meta("face_up", face_up)
	var face: MeshInstance3D = holder.get_meta("face")
	face.material_override = _card_material(card_id) if face_up else _back_material


# ---------------------------------------------------------------------------
# Chips
# ---------------------------------------------------------------------------

func chip_value_stack(amount: int) -> Array:
	var out: Array = []
	var remaining := amount
	for denom in CHIP_DENOMS:
		while remaining >= denom and out.size() < 60:
			out.append(denom)
			remaining -= denom
	if remaining > 0:
		out.append(5)
	return out


func spawn_chips(amount: int, origin: Vector3, parent: Node3D, max_height: int = 9) -> Node3D:
	var root := Node3D.new()
	root.position = origin
	(parent if parent != null else pot_root).add_child(root)
	var chips := chip_value_stack(amount)
	if chips.is_empty():
		return root
	var stack_index := 0
	var y := 0
	for i in chips.size():
		var denom: int = chips[i]
		var level := i % max_height
		if i > 0 and level == 0:
			stack_index += 1
			y = 0
		y = level
		var mi := MeshInstance3D.new()
		mi.mesh = _chip_mesh
		mi.material_override = _chip_material(denom)
		var stack_col := stack_index % 3
		var stack_row := stack_index / 3
		var jitter := Vector3(sin(float(i) * 2.3) * 0.0012, 0.0, cos(float(i) * 1.7) * 0.0012)
		mi.position = Vector3(-0.062 * stack_col + 0.020 * stack_row, 0.0036 + y * 0.0075, 0.046 * stack_row) + jitter
		mi.rotation.y = float(i) * 0.7
		root.add_child(mi)
	return root


func make_dealer_button(parent: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "DealerButton"
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.033
	cyl.bottom_radius = 0.033
	cyl.height = 0.007
	cyl.radial_segments = 40
	mi.mesh = cyl
	mi.material_override = _brass_mat
	root.add_child(mi)
	var label := Label3D.new()
	label.text = "D"
	label.font = Design.serif(700)
	label.font_size = 96
	label.pixel_size = 0.00026
	label.modulate = Color("1a1509")
	label.shaded = false
	label.rotation_degrees = Vector3(-90, 0, 0)
	label.position = Vector3(0, 0.0042, 0)
	root.add_child(label)
	parent.add_child(root)
	return root


static func clear_children(node: Node3D) -> void:
	for child in node.get_children():
		child.queue_free()


# ---------------------------------------------------------------------------
# Board / pot / seat card layouts
# ---------------------------------------------------------------------------

func board_slot(index: int) -> Vector3:
	var x := (float(index) - 2.0) * 0.168
	return Vector3(x, 0.0, BOARD_Z + abs(float(index) - 2.0) * 0.005)


func seat_card_origin(seat: int) -> Vector3:
	var angle := seat_angles[seat]
	var r := 0.74
	return Vector3(1.58 * cos(angle) * r, 0.0, 0.96 * sin(angle) * r)


func seat_bet_origin(seat: int) -> Vector3:
	var angle := seat_angles[seat]
	return Vector3(1.58 * cos(angle) * 0.74, 0.0, 0.96 * sin(angle) * 0.74)

