extends RefCounted

## Оформление комнат SCP: материалы (процедурные текстуры), свет, реквизит,
## частицы пыли, цветокоррекция и пост-обработка. Все 12 комнат используют одну
## сцену test_room.tscn, а отличаются они темами из THEMES (по room_id).
##
## Использование: RoomTheme.apply(корень_сцены, room_id, позиция_scp, радиус_кольца, есть_ли_scp)

const SURFACE_SHADER := preload("res://shaders/facility_surface.gdshader")
const POST_SHADER := preload("res://shaders/post_grade.gdshader")
const FlickerScript := preload("res://scripts/light_flicker.gd")

const FLOOR_Y := 0.15   # верх пола
const HALF := 8.8       # внутренняя половина комнаты (грань стен)
const CEIL_Y := 4.45    # низ потолка

## Паттерны поверхности: 0 бетон, 1 плитка, 2 металл, 3 кирпич, 4 ковёр
const DEFAULT := {
	"wall_pat": 0, "wall_a": Color(0.46, 0.47, 0.49), "wall_b": Color(0.30, 0.31, 0.34),
	"floor_pat": 0, "floor_a": Color(0.30, 0.31, 0.33), "floor_b": Color(0.18, 0.19, 0.21),
	"grime_col": Color(0.03, 0.03, 0.035),
	"grime": 0.55, "wet": 0.0, "rough": 0.8, "metal": 0.0, "floor_metal": 0.0, "tile": 1.0,
	"lamp": Color(1.0, 0.95, 0.85), "lamp_energy": 2.4, "flicker": 0.0,
	"ambient": Color(0.28, 0.30, 0.36), "ambient_energy": 0.22,
	"fog": Color(0.55, 0.6, 0.7), "fog_density": 0.02,
	"exposure": 1.0, "brightness": 1.0, "contrast": 1.08, "saturation": 1.0,
	"g_low": Color(0.0, 0.012, 0.03), "g_high": Color(1.0, 0.98, 0.94),
	"vignette": 0.7, "grain": 0.03,
	"dust": 180, "dust_color": Color(1.0, 0.95, 0.85, 0.45),
	"ring": Color(0.0, 0.0, 0.0, 0.0),
	"puddle": Color(0.0, 0.0, 0.0, 0.0), "puddle_count": 0,
	"props": ["baseboard", "stripes", "vents", "pipes", "crates", "pillars"],
}

const THEMES := {
	# ---------------- Safe: светлые, тёплые, «жилые» ----------------
	"scp_999": {
		"wall_pat": 1, "wall_a": Color(0.92, 0.80, 0.66), "wall_b": Color(0.85, 0.70, 0.56),
		"floor_pat": 4, "floor_a": Color(0.72, 0.38, 0.22), "floor_b": Color(0.55, 0.26, 0.15),
		"grime": 0.18, "lamp": Color(1.0, 0.86, 0.66), "lamp_energy": 3.4,
		"ambient": Color(0.45, 0.35, 0.28), "ambient_energy": 0.35,
		"fog": Color(1.0, 0.85, 0.65), "fog_density": 0.015,
		"exposure": 1.1, "brightness": 1.03, "contrast": 1.05, "saturation": 1.18,
		"g_low": Color(0.025, 0.012, 0.0), "g_high": Color(1.0, 0.97, 0.9),
		"vignette": 0.5, "dust": 140, "dust_color": Color(1.0, 0.88, 0.7, 0.45),
		"ring": Color(1.0, 0.75, 0.3),
		"props": ["baseboard", "stripes", "crates", "pipes"],
	},
	"scp_131": {
		"wall_pat": 1, "wall_a": Color(0.45, 0.62, 0.55), "wall_b": Color(0.38, 0.52, 0.48),
		"floor_a": Color(0.38, 0.40, 0.36), "floor_b": Color(0.26, 0.28, 0.25),
		"grime": 0.3, "lamp": Color(0.9, 1.0, 0.9), "lamp_energy": 2.8,
		"fog": Color(0.6, 0.85, 0.7), "fog_density": 0.018, "saturation": 1.05,
		"g_low": Color(0.0, 0.025, 0.012),
		"ring": Color(0.4, 1.0, 0.6),
		"props": ["baseboard", "stripes", "vents", "crates", "pillars"],
	},
	"scp_2295": {
		"wall_pat": 2, "wall_a": Color(0.30, 0.38, 0.48), "wall_b": Color(0.20, 0.26, 0.34), "metal": 0.5,
		"floor_pat": 1, "floor_a": Color(0.25, 0.27, 0.30), "floor_b": Color(0.17, 0.19, 0.22),
		"grime": 0.4, "lamp": Color(0.8, 0.9, 1.0), "lamp_energy": 2.6,
		"fog": Color(0.5, 0.65, 0.9), "g_low": Color(0.0, 0.015, 0.045),
		"ring": Color(0.4, 0.7, 1.0),
		"props": ["baseboard", "stripes", "vents", "pipes", "crates"],
	},
	"scp_458": {
		"wall_pat": 1, "wall_a": Color(0.92, 0.90, 0.86), "wall_b": Color(0.80, 0.78, 0.74),
		"floor_pat": 1, "floor_a": Color(0.85, 0.15, 0.12), "floor_b": Color(0.92, 0.90, 0.85),
		"grime": 0.25, "lamp": Color(1.0, 0.9, 0.75), "lamp_energy": 3.0,
		"fog": Color(1.0, 0.9, 0.75), "saturation": 1.15,
		"g_low": Color(0.02, 0.008, 0.0),
		"ring": Color(1.0, 0.5, 0.2),
		"props": ["baseboard", "stripes", "pipes", "crates"],
	},

	# ---------------- Euclid: холодные, грязные, тревожные ----------------
	"scp_008": {
		"wall_pat": 1, "wall_a": Color(0.78, 0.86, 0.76), "wall_b": Color(0.55, 0.68, 0.55),
		"floor_pat": 1, "floor_a": Color(0.45, 0.55, 0.42), "floor_b": Color(0.30, 0.40, 0.28),
		"grime": 0.7, "grime_col": Color(0.05, 0.09, 0.02), "wet": 0.35,
		"lamp": Color(0.7, 1.0, 0.7), "lamp_energy": 2.2, "flicker": 0.25,
		"fog": Color(0.4, 0.7, 0.4), "fog_density": 0.03, "saturation": 0.9,
		"g_low": Color(0.0, 0.03, 0.0), "g_high": Color(0.95, 1.0, 0.9),
		"dust_color": Color(0.8, 1.0, 0.7, 0.4),
		"puddle": Color(0.2, 0.55, 0.15, 0.8), "puddle_count": 6,
		"ring": Color(0.3, 1.0, 0.3),
		"props": ["baseboard", "stripes", "pipes", "puddles", "alarm", "vents"],
	},
	"scp_096": {
		"wall_a": Color(0.62, 0.60, 0.58), "wall_b": Color(0.45, 0.44, 0.43),
		"floor_a": Color(0.22, 0.22, 0.23), "floor_b": Color(0.14, 0.14, 0.15),
		"grime": 0.6, "lamp": Color(1.0, 0.97, 0.9), "lamp_energy": 1.3, "flicker": 0.1,
		"ambient_energy": 0.12, "fog": Color(0.7, 0.7, 0.75), "fog_density": 0.035,
		"exposure": 0.95, "contrast": 1.2, "saturation": 0.7,
		"vignette": 0.95, "grain": 0.05,
		"ring": Color(0.9, 0.1, 0.1),
		"props": ["baseboard", "pillars", "cables", "vents"],
	},
	"scp_173": {
		"wall_a": Color(0.50, 0.47, 0.40), "wall_b": Color(0.33, 0.30, 0.25),
		"floor_a": Color(0.28, 0.25, 0.22), "floor_b": Color(0.17, 0.15, 0.13),
		"grime": 0.85, "grime_col": Color(0.12, 0.03, 0.02),
		"lamp": Color(1.0, 0.9, 0.7), "lamp_energy": 1.8, "flicker": 0.45,
		"fog": Color(0.6, 0.55, 0.45), "fog_density": 0.03,
		"contrast": 1.18, "saturation": 0.85, "vignette": 0.9,
		"g_low": Color(0.02, 0.01, 0.0),
		"puddle": Color(0.35, 0.02, 0.02, 0.85), "puddle_count": 4,
		"props": ["baseboard", "pillars", "crates", "cables", "stripes", "puddles"],
	},
	"scp_002": {
		"wall_pat": 4, "wall_a": Color(0.42, 0.12, 0.12), "wall_b": Color(0.30, 0.07, 0.08),
		"floor_pat": 1, "floor_a": Color(0.50, 0.38, 0.34), "floor_b": Color(0.35, 0.22, 0.20), "wet": 0.5,
		"grime": 0.5, "lamp": Color(1.0, 0.6, 0.45), "lamp_energy": 2.2,
		"fog": Color(0.8, 0.35, 0.3), "fog_density": 0.04, "saturation": 1.1,
		"g_low": Color(0.04, 0.0, 0.01),
		"dust_color": Color(1.0, 0.7, 0.6, 0.4),
		"puddle": Color(0.4, 0.03, 0.04, 0.8), "puddle_count": 5,
		"ring": Color(1.0, 0.3, 0.3),
		"props": ["baseboard", "crates", "pipes", "puddles"],
	},

	# ---------------- Keter: тёмные, мокрые, давящие ----------------
	"scp_939": {
		"wall_pat": 3, "wall_a": Color(0.38, 0.20, 0.16), "wall_b": Color(0.24, 0.12, 0.10),
		"floor_a": Color(0.20, 0.21, 0.22), "floor_b": Color(0.12, 0.13, 0.14), "wet": 0.4,
		"grime": 0.75, "lamp": Color(0.6, 0.8, 1.0), "lamp_energy": 1.6, "flicker": 0.35,
		"ambient_energy": 0.14, "fog": Color(0.3, 0.45, 0.5), "fog_density": 0.04,
		"saturation": 0.8, "g_low": Color(0.0, 0.03, 0.05),
		"vignette": 1.0, "dust_color": Color(0.7, 0.9, 1.0, 0.4),
		"puddle": Color(0.05, 0.12, 0.14, 0.85), "puddle_count": 5,
		"ring": Color(0.2, 0.8, 0.9),
		"props": ["baseboard", "pillars", "pipes", "puddles", "cables"],
	},
	"scp_106": {
		"wall_pat": 2, "wall_a": Color(0.28, 0.20, 0.14), "wall_b": Color(0.14, 0.12, 0.10), "metal": 0.5,
		"floor_a": Color(0.10, 0.11, 0.10), "floor_b": Color(0.05, 0.06, 0.05), "wet": 0.9,
		"grime": 0.9, "grime_col": Color(0.01, 0.015, 0.01),
		"lamp": Color(0.55, 0.8, 0.6), "lamp_energy": 1.2, "flicker": 0.6,
		"ambient_energy": 0.1, "fog": Color(0.1, 0.2, 0.15), "fog_density": 0.05,
		"exposure": 0.9, "contrast": 1.25, "saturation": 0.7,
		"g_low": Color(0.0, 0.025, 0.015), "g_high": Color(0.92, 1.0, 0.95),
		"vignette": 1.1, "grain": 0.06, "dust_color": Color(0.6, 0.9, 0.7, 0.35),
		"puddle": Color(0.01, 0.015, 0.012, 0.95), "puddle_count": 9,
		"ring": Color(0.4, 1.0, 0.7),
		"props": ["baseboard", "pipes", "cables", "puddles", "pillars"],
	},
	"scp_610": {
		"wall_pat": 3, "wall_a": Color(0.45, 0.12, 0.14), "wall_b": Color(0.30, 0.06, 0.08),
		"floor_pat": 1, "floor_a": Color(0.35, 0.14, 0.14), "floor_b": Color(0.22, 0.08, 0.09), "wet": 0.6,
		"grime": 0.8, "lamp": Color(1.0, 0.3, 0.25), "lamp_energy": 2.0, "flicker": 0.4,
		"fog": Color(0.7, 0.1, 0.1), "fog_density": 0.05,
		"contrast": 1.2, "saturation": 1.15, "g_low": Color(0.04, 0.0, 0.0),
		"dust_color": Color(1.0, 0.5, 0.45, 0.4),
		"puddle": Color(0.35, 0.02, 0.03, 0.9), "puddle_count": 8,
		"ring": Color(1.0, 0.2, 0.2),
		"props": ["baseboard", "pipes", "alarm", "puddles", "cables"],
	},
	"scp_682": {
		"wall_pat": 2, "wall_a": Color(0.30, 0.28, 0.27), "wall_b": Color(0.15, 0.14, 0.14),
		"metal": 0.8, "tile": 1.5,
		"floor_pat": 2, "floor_a": Color(0.17, 0.16, 0.16), "floor_b": Color(0.10, 0.10, 0.10), "floor_metal": 0.7,
		"lamp": Color(1.0, 0.5, 0.25), "lamp_energy": 2.6, "flicker": 0.2,
		"fog": Color(0.7, 0.3, 0.1), "fog_density": 0.035,
		"contrast": 1.25, "saturation": 1.05, "vignette": 0.95,
		"g_low": Color(0.03, 0.005, 0.0), "g_high": Color(1.0, 0.9, 0.8),
		"dust_color": Color(1.0, 0.6, 0.35, 0.4),
		"ring": Color(1.0, 0.4, 0.1),
		"props": ["baseboard", "pillars", "pipes", "alarm", "stripes", "cables", "crates"],
	},
}


static func apply(room: Node3D, room_id: String, scp_pos: Vector3 = Vector3.ZERO, ring_radius: float = 2.2, has_scp: bool = true) -> void:
	var th := _theme(room_id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(room_id)

	_apply_surfaces(room, th)
	_apply_lights(room, th)
	_apply_environment(room, th)

	var dress := Node3D.new()
	dress.name = "Dressing"
	room.add_child(dress)

	_build_lamps(dress, th)
	for prop in th["props"]:
		match String(prop):
			"baseboard": _build_baseboard(dress)
			"stripes": _build_stripes(dress)
			"vents": _build_vents(dress)
			"pipes": _build_pipes(dress, th)
			"pillars": _build_pillars(dress, th)
			"crates": _build_crates(dress, th, rng)
			"cables": _build_cables(dress, rng)
			"puddles": _build_puddles(dress, th, rng)
			"alarm": _build_alarm(room, dress)

	var ring: Color = th["ring"]
	if has_scp and ring.a > 0.0:
		_build_ring(dress, ring, scp_pos, ring_radius)

	_build_dust(room, th)
	_build_post(room, th)


static func _theme(room_id: String) -> Dictionary:
	var th: Dictionary = DEFAULT.duplicate(true)
	var override: Dictionary = THEMES.get(room_id, {})
	for key in override:
		th[key] = override[key]
	return th


# ============================================================
#  Материалы
# ============================================================

static func _surface(pattern: int, a: Color, b: Color, th: Dictionary, tile: float, metal: float, wet: float, grime_mul: float = 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE_SHADER
	m.set_shader_parameter("pattern", pattern)
	m.set_shader_parameter("color_a", a)
	m.set_shader_parameter("color_b", b)
	m.set_shader_parameter("grime_color", th["grime_col"])
	m.set_shader_parameter("grime_amount", clampf(float(th["grime"]) * grime_mul, 0.0, 1.0))
	m.set_shader_parameter("tile_size", tile)
	m.set_shader_parameter("base_roughness", th["rough"])
	m.set_shader_parameter("metallic_amount", metal)
	m.set_shader_parameter("wetness", wet)
	return m


static func _std(color: Color, rough: float = 0.7, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.5)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func _apply_surfaces(room: Node3D, th: Dictionary) -> void:
	var tile: float = th["tile"]
	var wall_a: Color = th["wall_a"]
	var wall_b: Color = th["wall_b"]
	var wet: float = th["wet"]
	var wall_mat := _surface(int(th["wall_pat"]), wall_a, wall_b, th, tile, float(th["metal"]), wet * 0.35)
	var floor_mat := _surface(int(th["floor_pat"]), th["floor_a"], th["floor_b"], th, tile, float(th["floor_metal"]), wet)
	var ceil_mat := _surface(0, wall_a.darkened(0.45), wall_b.darkened(0.45), th, 1.0, 0.0, 0.0, 1.3)

	_set_material(room, "Floor/MeshInstance3D", floor_mat)
	for wall in ["WallNorth", "WallSouth", "WallWest", "WallEast"]:
		_set_material(room, wall + "/Mesh", wall_mat)
	_set_material(room, "Ceiling", ceil_mat)


static func _set_material(room: Node, path: String, mat: Material) -> void:
	var mi := room.get_node_or_null(path) as MeshInstance3D
	if mi:
		mi.material_override = mat


# ============================================================
#  Свет и окружение
# ============================================================

static func _apply_lights(room: Node3D, th: Dictionary) -> void:
	# «Солнце» внутри закрытой комнаты не нужно — освещают потолочные лампы
	var sun := room.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if sun:
		sun.visible = false
	var fill := room.get_node_or_null("FillLight") as OmniLight3D
	if fill:
		fill.light_color = th["lamp"]
		fill.light_energy = 0.22 * float(th["lamp_energy"])


static func _apply_environment(room: Node3D, th: Dictionary) -> void:
	var we := room.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null:
		return
	var env := we.environment
	if env == null:
		env = Environment.new()
		we.environment = env

	var fog_col: Color = th["fog"]
	env.background_mode = Environment.BG_COLOR
	env.background_color = fog_col.darkened(0.85)

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = th["ambient"]
	env.ambient_light_energy = th["ambient_energy"]

	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = th["exposure"]

	# Свечение ламп (bloom)
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_strength = 1.0
	env.glow_bloom = 0.1
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN

	# Затемнение в углах и стыках
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6

	# Лёгкий туман по глубине + объёмный туман (в нём виден луч фонарика)
	env.fog_enabled = true
	env.fog_light_color = fog_col.darkened(0.6)
	env.fog_density = 0.006
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = th["fog_density"]
	env.volumetric_fog_albedo = fog_col
	env.volumetric_fog_length = 28.0
	env.volumetric_fog_anisotropy = 0.6

	# Цветокоррекция: общая + тонирование теней/светов через 1D-градиент
	env.adjustment_enabled = true
	env.adjustment_brightness = th["brightness"]
	env.adjustment_contrast = th["contrast"]
	env.adjustment_saturation = th["saturation"]
	env.adjustment_color_correction = _grade_texture(th)


static func _grade_texture(th: Dictionary) -> GradientTexture1D:
	var low: Color = th["g_low"]
	var high: Color = th["g_high"]
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([low, low.lerp(high, 0.5), high])
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t


# ============================================================
#  Потолочные лампы
# ============================================================

static func _build_lamps(parent: Node3D, th: Dictionary) -> void:
	var lamp: Color = th["lamp"]
	var energy: float = th["lamp_energy"]
	var flicker: float = th["flicker"]
	var housing_mat := _std(Color(0.08, 0.08, 0.09), 0.5, 0.4)

	var spots := [Vector2(-4.5, -4.5), Vector2(4.5, -4.5), Vector2(-4.5, 4.5), Vector2(4.5, 4.5)]
	for i in spots.size():
		var fixture := Node3D.new()
		fixture.name = "Lamp%d" % i
		fixture.position = Vector3(spots[i].x, CEIL_Y, spots[i].y)
		parent.add_child(fixture)

		var panel_mat := _emissive(lamp, 3.0)
		_visual_box(fixture, Vector3(1.8, 0.07, 0.6), Vector3(0.0, -0.035, 0.0), housing_mat)
		_visual_box(fixture, Vector3(1.6, 0.02, 0.42), Vector3(0.0, -0.075, 0.0), panel_mat)

		var light := SpotLight3D.new()
		light.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		light.position = Vector3(0.0, -0.15, 0.0)
		light.light_color = lamp
		light.light_energy = energy
		light.spot_range = 13.0
		light.spot_angle = 72.0
		light.spot_angle_attenuation = 0.9
		light.shadow_enabled = true
		light.light_volumetric_fog_energy = 0.6
		fixture.add_child(light)

		if flicker > 0.0:
			var f := Node.new()
			f.set_script(FlickerScript)
			f.set("light", light)
			f.set("material", panel_mat)
			f.set("base_energy", energy)
			f.set("base_emission", 3.0)
			f.set("amount", flicker)
			fixture.add_child(f)


# ============================================================
#  Реквизит
# ============================================================

static func _visual_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func _solid_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	parent.add_child(body)

	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	return body


static func _basis_from_y(y_dir: Vector3) -> Basis:
	var yy := y_dir.normalized()
	var ref := Vector3.RIGHT
	if absf(yy.dot(Vector3.RIGHT)) > 0.9:
		ref = Vector3.FORWARD
	var zz := ref.cross(yy).normalized()
	var xx := yy.cross(zz).normalized()
	return Basis(xx, yy, zz)


static func _cyl_between(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 12
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = Transform3D(_basis_from_y(b - a), (a + b) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _build_baseboard(parent: Node3D) -> void:
	var mat := _std(Color(0.07, 0.07, 0.08), 0.6, 0.3)
	var y := FLOOR_Y + 0.11
	var len := HALF * 2.0 - 0.1
	_visual_box(parent, Vector3(len, 0.22, 0.06), Vector3(0.0, y, -(HALF - 0.03)), mat)
	_visual_box(parent, Vector3(len, 0.22, 0.06), Vector3(0.0, y, HALF - 0.03), mat)
	_visual_box(parent, Vector3(0.06, 0.22, len), Vector3(-(HALF - 0.03), y, 0.0), mat)
	_visual_box(parent, Vector3(0.06, 0.22, len), Vector3(HALF - 0.03, y, 0.0), mat)


static func _build_stripes(parent: Node3D) -> void:
	var mat := _std(Color(0.95, 0.72, 0.05), 0.5, 0.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.05)
	mat.emission_energy_multiplier = 0.15
	var y := FLOOR_Y + 0.004
	var d := 7.2
	_visual_box(parent, Vector3(2.0 * d, 0.008, 0.12), Vector3(0.0, y, -d), mat)
	_visual_box(parent, Vector3(2.0 * d, 0.008, 0.12), Vector3(0.0, y, d), mat)
	_visual_box(parent, Vector3(0.12, 0.008, 2.0 * d), Vector3(-d, y, 0.0), mat)
	_visual_box(parent, Vector3(0.12, 0.008, 2.0 * d), Vector3(d, y, 0.0), mat)


static func _build_vents(parent: Node3D) -> void:
	var frame_mat := _std(Color(0.12, 0.12, 0.13), 0.5, 0.5)
	var slat_mat := _std(Color(0.03, 0.03, 0.035), 0.7, 0.3)
	var spots := [Vector3(-3.0, 3.3, -(HALF - 0.03)), Vector3(3.0, 3.3, -(HALF - 0.03)), Vector3(0.0, 3.3, HALF - 0.03)]
	for p in spots:
		var pos: Vector3 = p
		_visual_box(parent, Vector3(1.3, 0.8, 0.05), pos, frame_mat)
		for i in 6:
			_visual_box(parent, Vector3(1.1, 0.05, 0.07), pos + Vector3(0.0, -0.3 + 0.12 * float(i), 0.0), slat_mat)


static func _build_pipes(parent: Node3D, th: Dictionary) -> void:
	var wall_b: Color = th["wall_b"]
	var mat := _std(wall_b.darkened(0.3).lerp(Color(0.35, 0.25, 0.18), 0.4), 0.45, 0.7)
	var bracket_mat := _std(Color(0.08, 0.08, 0.09), 0.6, 0.5)
	var z := -(HALF - 0.2)
	_cyl_between(parent, Vector3(-HALF + 0.1, 3.95, z), Vector3(HALF - 0.1, 3.95, z), 0.12, mat)
	_cyl_between(parent, Vector3(-HALF + 0.1, 3.62, z), Vector3(HALF - 0.1, 3.62, z), 0.07, mat)
	var x := HALF - 0.2
	_cyl_between(parent, Vector3(x, 3.8, -HALF + 0.1), Vector3(x, 3.8, HALF - 0.1), 0.1, mat)
	_cyl_between(parent, Vector3(-(HALF - 0.2), FLOOR_Y, 2.0), Vector3(-(HALF - 0.2), CEIL_Y, 2.0), 0.1, mat)
	for i in 5:
		var bx := -7.0 + 3.5 * float(i)
		_visual_box(parent, Vector3(0.1, 0.5, 0.08), Vector3(bx, 3.8, z - 0.03), bracket_mat)
	for i in 5:
		var bz := -7.0 + 3.5 * float(i)
		_visual_box(parent, Vector3(0.08, 0.3, 0.1), Vector3(x + 0.03, 3.8, bz), bracket_mat)


static func _build_pillars(parent: Node3D, th: Dictionary) -> void:
	var wall_a: Color = th["wall_a"]
	var wall_b: Color = th["wall_b"]
	var mat := _surface(0, wall_a.darkened(0.15), wall_b.darkened(0.15), th, 1.0, 0.0, 0.0)
	var collar_mat := _std(Color(0.08, 0.08, 0.09), 0.5, 0.4)
	var h := CEIL_Y - FLOOR_Y
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := Vector3(sx * 8.25, FLOOR_Y + h * 0.5, sz * 8.25)
			_solid_box(parent, Vector3(0.9, h, 0.9), p, mat)
			_visual_box(parent, Vector3(0.98, 0.25, 0.98), Vector3(p.x, FLOOR_Y + 0.125, p.z), collar_mat)
			_visual_box(parent, Vector3(0.98, 0.18, 0.98), Vector3(p.x, CEIL_Y - 0.09, p.z), collar_mat)


static func _build_crates(parent: Node3D, th: Dictionary, rng: RandomNumberGenerator) -> void:
	var wall_a: Color = th["wall_a"]
	var crate_a := wall_a.darkened(0.45).lerp(Color(0.32, 0.34, 0.26), 0.5)
	var crate_b := crate_a.darkened(0.35)
	var mat := _surface(2, crate_a, crate_b, th, 0.55, 0.45, 0.0, 0.8)
	var spots := [
		Vector2(-7.9, -3.0), Vector2(-7.9, -1.8),
		Vector2(7.9, 3.5), Vector2(7.9, 4.7),
		Vector2(2.5, -8.0), Vector2(3.7, -8.0),
		Vector2(-3.0, 8.0),
	]
	for s in spots:
		var sp: Vector2 = s
		var size := 1.1
		var base := _solid_box(parent, Vector3(size, size, size), Vector3(sp.x, FLOOR_Y + size * 0.5, sp.y), mat)
		base.rotation.y = rng.randf_range(-0.12, 0.12)
		if rng.randf() < 0.5:
			var top_size := 0.85
			var top := _solid_box(parent, Vector3(top_size, top_size, top_size), Vector3(sp.x, FLOOR_Y + size + top_size * 0.5, sp.y), mat)
			top.rotation.y = rng.randf_range(-0.4, 0.4)


static func _build_cables(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var mat := _std(Color(0.02, 0.02, 0.025), 0.7, 0.1)
	for c in 3:
		var z := -(HALF - 0.45) + float(c) * 0.25
		var seg := 8
		var sag := rng.randf_range(0.3, 0.6)
		var prev := Vector3.ZERO
		for i in seg + 1:
			var u := float(i) / float(seg)
			var p := Vector3(-7.5 + 15.0 * u, 4.15 - sag * sin(u * PI), z)
			if i > 0:
				_cyl_between(parent, prev, p, 0.03, mat)
			prev = p
	# Свисающий пучок у стены
	for i in 3:
		var top := Vector3(HALF - 0.4, 4.4, -2.0 + float(i) * 0.15)
		var bottom := Vector3(HALF - 0.5, 2.2 + rng.randf_range(-0.3, 0.3), top.z)
		_cyl_between(parent, top, bottom, 0.025, mat)


static func _build_puddles(parent: Node3D, th: Dictionary, rng: RandomNumberGenerator) -> void:
	var col: Color = th["puddle"]
	var count: int = th["puddle_count"]
	if col.a <= 0.0 or count <= 0:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.04
	mat.metallic = 0.1
	mat.metallic_specular = 1.0
	for i in count:
		var mi := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.0
		mesh.bottom_radius = 1.0
		mesh.height = 0.004
		mesh.radial_segments = 28
		mesh.rings = 1
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(rng.randf_range(0.5, 1.4), 1.0, rng.randf_range(0.5, 1.4))
		mi.position = Vector3(rng.randf_range(-7.0, 7.0), FLOOR_Y + 0.01, rng.randf_range(-7.0, 7.0))
		mi.rotation.y = rng.randf() * TAU
		parent.add_child(mi)


static func _build_alarm(room: Node3D, parent: Node3D) -> void:
	var pivot := Node3D.new()
	pivot.name = "AlarmPivot"
	pivot.position = Vector3(7.6, 4.05, -7.6)
	parent.add_child(pivot)

	var housing := _std(Color(0.08, 0.08, 0.09), 0.5, 0.4)
	_visual_box(pivot, Vector3(0.3, 0.1, 0.3), Vector3(0.0, 0.22, 0.0), housing)
	_visual_box(pivot, Vector3(0.14, 0.14, 0.14), Vector3(0.0, 0.0, -0.1), _emissive(Color(1.0, 0.1, 0.05), 4.0))

	var spot := SpotLight3D.new()
	spot.rotation_degrees = Vector3(-14.0, 0.0, 0.0)
	spot.light_color = Color(1.0, 0.12, 0.08)
	spot.light_energy = 7.0
	spot.spot_range = 16.0
	spot.spot_angle = 32.0
	spot.light_volumetric_fog_energy = 2.0
	pivot.add_child(spot)

	var tween := room.create_tween().set_loops()
	tween.tween_property(pivot, "rotation:y", TAU, 2.4).from(0.0)


static func _build_ring(parent: Node3D, color: Color, pos: Vector3, radius: float) -> void:
	var base := Vector3(pos.x, FLOOR_Y, pos.z)

	# Тёмная площадка-основание
	var pad := MeshInstance3D.new()
	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = radius
	pad_mesh.bottom_radius = radius
	pad_mesh.height = 0.014
	pad_mesh.radial_segments = 56
	pad_mesh.rings = 1
	pad.mesh = pad_mesh
	pad.material_override = _std(Color(0.06, 0.06, 0.07), 0.35, 0.6)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.position = base + Vector3(0.0, 0.007, 0.0)
	parent.add_child(pad)

	# Светящиеся кольца
	var glow_mat := _emissive(color, 2.5)
	for spec in [[radius, 0.05], [radius * 0.88, 0.018]]:
		var r: float = spec[0]
		var tube: float = spec[1]
		var ring := MeshInstance3D.new()
		var mesh := TorusMesh.new()
		mesh.inner_radius = r - tube
		mesh.outer_radius = r + tube
		mesh.rings = 56
		mesh.ring_segments = 8
		ring.mesh = mesh
		ring.material_override = glow_mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = base + Vector3(0.0, 0.03, 0.0)
		parent.add_child(ring)

	var glow := OmniLight3D.new()
	glow.light_color = color
	glow.light_energy = 0.9
	glow.omni_range = radius * 2.4
	glow.position = base + Vector3(0.0, 0.4, 0.0)
	parent.add_child(glow)


# ============================================================
#  Частицы пыли
# ============================================================

static func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


static func _build_dust(room: Node3D, th: Dictionary) -> void:
	var p := GPUParticles3D.new()
	p.name = "DustParticles"
	p.amount = int(th["dust"])
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-10.0, -3.0, -10.0), Vector3(20.0, 8.0, 20.0))
	p.position = Vector3(0.0, 2.3, 0.0)

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(8.5, 2.1, 8.5)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.01
	pm.initial_velocity_max = 0.06
	pm.gravity = Vector3(0.0, -0.015, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.6
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.35
	pm.turbulence_noise_scale = 2.5
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.2

	# Плавное появление и исчезновение пылинок
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(0.05, 0.05)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = _soft_dot()
	mat.albedo_color = th["dust_color"]
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	p.draw_pass_1 = quad

	p.emitting = true
	room.add_child(p)


# ============================================================
#  Пост-обработка (виньетка, зерно)
# ============================================================

static func _build_post(room: Node3D, th: Dictionary) -> void:
	var layer := CanvasLayer.new()
	layer.name = "PostProcess"
	layer.layer = 0
	room.add_child(layer)

	var rect := ColorRect.new()
	rect.name = "Grade"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var m := ShaderMaterial.new()
	m.shader = POST_SHADER
	m.set_shader_parameter("vignette_strength", th["vignette"])
	m.set_shader_parameter("grain_amount", th["grain"])
	rect.material = m
