extends Node3D

## Моделька для главного меню:
## слева человек моет пол шваброй (движение строго вперёд-назад),
## справа спиной к нему сидит и плачет SCP-096 (анимация sit).
## Всё выполнено в виде чёрных силуэтов на чисто белом фоне.

const SCP_MODEL_PATH := "res://assets/models/scp/scp-096.glb"
const CAM_X := 2.0           # камера смещена вправо: слева на экране место под карточку-документ
const JANITOR_X := 1.1
const SCP_X := 4.6
const SCP_Z := -0.15
const SCP_SIT_HEIGHT := 1.55
const SCP_YAW_DEG := 95.0    # профиль к камере: видны сидящие ноги, спиной к уборщику
const GROUND_MARGIN := 0.06  # подъём над полом, чтобы ноги сидячей позы не «проваливались»

# Точки хвата на швабре в локальных координатах узла _mop
const GRIP_R := Vector3(0.0, 0.12, 0.13)
const GRIP_L := Vector3(0.0, -0.20, 0.00)
# Плечи в локальных координатах верхней части тела (начало — таз)
const SHOULDER_R := Vector3(0.22, 0.46, -0.03)
const SHOULDER_L := Vector3(-0.22, 0.46, -0.03)

var _mop: Node3D
var _mop_base := Vector3.ZERO
var _upper: Node3D
var _arm_r_up: MeshInstance3D
var _arm_r_lo: MeshInstance3D
var _arm_l_up: MeshInstance3D
var _arm_l_lo: MeshInstance3D
var _elbow_r: MeshInstance3D
var _elbow_l: MeshInstance3D
var _hand_r: MeshInstance3D
var _hand_l: MeshInstance3D
var _anim_time := 0.0
var _black: StandardMaterial3D


func _ready() -> void:
	_black = _unshaded_material(Color(0, 0, 0, 1))
	_build_scene()
	_build_janitor()
	_load_scp_096()


func _process(delta: float) -> void:
	if _mop == null:
		return
	# Швабра моет пол строго вперёд-назад (без размаха в бока)
	_anim_time += delta * 1.15
	_anim_time = fmod(_anim_time, 1.0)
	var swing := sin(_anim_time * PI)            # 0 -> 1 -> 0
	var env := smoothstep(0.0, 0.10, _anim_time) * (1.0 - smoothstep(0.90, 1.0, _anim_time))
	_mop.position = _mop_base + Vector3(0.0, -0.04, -0.26) * swing * env
	_mop.rotation.x = deg_to_rad(12.0) * swing * env

	# Корпус чуть наклоняется вместе с движением, руки следуют за ручкой
	_upper.rotation.x = deg_to_rad(-10.0) + deg_to_rad(-2.5) * swing * env
	var sh_r: Vector3 = _upper.transform * SHOULDER_R
	var sh_l: Vector3 = _upper.transform * SHOULDER_L
	var hand_r: Vector3 = _mop.position + (_mop.transform.basis * GRIP_R)
	var hand_l: Vector3 = _mop.position + (_mop.transform.basis * GRIP_L)
	_pose_arm(_arm_r_up, _arm_r_lo, _elbow_r, _hand_r, sh_r, hand_r, Vector3(0.13, -0.08, 0.04))
	_pose_arm(_arm_l_up, _arm_l_lo, _elbow_l, _hand_l, sh_l, hand_l, Vector3(-0.13, -0.08, 0.02))


func _unshaded_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


# ============================================================
#  Белый фон, камера
# ============================================================

func _build_scene() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1, 1, 1, 1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1, 1)
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.0
	env.adjustment_contrast = 1.0
	env.adjustment_brightness = 1.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 45.0
	camera.position = Vector3(CAM_X, 1.55, 8.6)
	add_child(camera)
	camera.look_at(Vector3(CAM_X, 0.90, 0.0), Vector3.UP)
	camera.current = true

	# Пол и стена — чисто белые (незатенённые), силуэты читаются без серых тонов
	var white := _unshaded_material(Color(1, 1, 1, 1))

	var floor_mesh := MeshInstance3D.new()
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(24, 0.2, 16)
	floor_mesh.mesh = floor_box
	floor_mesh.material_override = white
	floor_mesh.position = Vector3(0.0, -0.1, -1.0)
	add_child(floor_mesh)

	var wall_mesh := MeshInstance3D.new()
	var wall_box := BoxMesh.new()
	wall_box.size = Vector3(24, 8, 0.2)
	wall_mesh.mesh = wall_box
	wall_mesh.material_override = white
	wall_mesh.position = Vector3(0.0, 4.0, -5.0)
	add_child(wall_mesh)


# ============================================================
#  Уборщик слева: анатомичный чёрный силуэт со шваброй
# ============================================================

func _build_janitor() -> void:
	var janitor := Node3D.new()
	janitor.name = "Janitor"
	janitor.position = Vector3(JANITOR_X, 0.0, 0.30)
	janitor.rotation.y = deg_to_rad(18.0)
	add_child(janitor)

	# ---- Ноги: ступни, голени, колени, бёдра (лёгкий разнобой в стойке) ----
	_shoe(janitor, Vector3(-0.14, 0.045, -0.10))
	_shoe(janitor, Vector3(0.14, 0.045, 0.07))
	var knee_l := Vector3(-0.13, 0.50, -0.07)
	var knee_r := Vector3(0.13, 0.50, 0.04)
	var hip_l := Vector3(-0.12, 0.94, 0.0)
	var hip_r := Vector3(0.12, 0.94, 0.0)
	_limb(janitor, Vector3(-0.14, 0.09, -0.10), knee_l, 0.048, 0.072)
	_limb(janitor, Vector3(0.14, 0.09, 0.07), knee_r, 0.048, 0.072)
	_joint(janitor, knee_l, 0.073)
	_joint(janitor, knee_r, 0.073)
	_limb(janitor, knee_l, hip_l, 0.072, 0.105)
	_limb(janitor, knee_r, hip_r, 0.072, 0.105)

	# Таз и пояс
	_ellipsoid(janitor, 0.17, Vector3(0.0, 0.94, 0.0), Vector3(1.08, 0.72, 0.72))

	# ---- Верхняя часть тела (начинается в тазу, может слегка наклоняться) ----
	_upper = Node3D.new()
	_upper.name = "UpperBody"
	_upper.position = Vector3(0.0, 0.94, 0.0)
	janitor.add_child(_upper)

	# Талия, грудная клетка, плечи (шире талии — читается как человек)
	_limb(_upper, Vector3(0.0, 0.02, 0.0), Vector3(0.0, 0.28, -0.02), 0.135, 0.165)
	_ellipsoid(_upper, 0.20, Vector3(0.0, 0.36, -0.03), Vector3(1.22, 0.78, 0.72))
	_joint(_upper, SHOULDER_R, 0.095)
	_joint(_upper, SHOULDER_L, 0.095)

	# Шея и голова с кепкой
	_limb(_upper, Vector3(0.0, 0.49, -0.04), Vector3(0.0, 0.60, -0.07), 0.062, 0.056)
	_ellipsoid(_upper, 0.125, Vector3(0.0, 0.71, -0.10), Vector3(0.95, 1.15, 1.02))
	# Подбородок/линия челюсти, чтобы профиль головы не был просто шаром
	_ellipsoid(_upper, 0.075, Vector3(0.0, 0.64, -0.16), Vector3(0.95, 0.70, 1.05))
	# Кепка с козырьком
	var cap := CylinderMesh.new()
	cap.top_radius = 0.115
	cap.bottom_radius = 0.138
	cap.height = 0.085
	cap.radial_segments = 20
	_mi(_upper, cap, Vector3(0.0, 0.815, -0.10))
	_box(_upper, Vector3(0.24, 0.028, 0.18), Vector3(0.0, 0.79, -0.22))

	# Руки: плечо -> локоть -> кисть (обновляются каждый кадр вместе со шваброй)
	_arm_r_up = _dynamic_limb(janitor, 0.070, 0.056)
	_arm_r_lo = _dynamic_limb(janitor, 0.056, 0.042)
	_arm_l_up = _dynamic_limb(janitor, 0.070, 0.056)
	_arm_l_lo = _dynamic_limb(janitor, 0.056, 0.042)
	_elbow_r = _dynamic_joint(janitor, 0.052)
	_elbow_l = _dynamic_joint(janitor, 0.052)
	_hand_r = _dynamic_joint(janitor, 0.046)
	_hand_l = _dynamic_joint(janitor, 0.046)

	# ---- Швабра: древко, шарнир, держатель и мокрые пряди ----
	_mop = Node3D.new()
	_mop.name = "Mop"
	_mop.position = Vector3(0.0, 1.02, -0.42)
	_mop_base = _mop.position
	janitor.add_child(_mop)

	var top := Vector3(0.0, 0.28, 0.19)
	var dir := Vector3(0.0, -0.99, -0.30)   # ручка почти вертикально, как на пиктограмме
	_limb(_mop, top, dir, 0.024, 0.024)
	_limb(_mop, GRIP_R + Vector3(0.0, 0.05, 0.0), GRIP_L - Vector3(0.0, 0.05, 0.0), 0.028, 0.028)
	_ellipsoid(_mop, 0.032, top, Vector3.ONE)
	_ellipsoid(_mop, 0.038, dir, Vector3.ONE)
	# Головка швабры и пряди
	_box(_mop, Vector3(0.46, 0.06, 0.13), dir + Vector3(0.0, -0.03, -0.02))
	for i in 9:
		var strand := Vector3(-0.20 + 0.05 * float(i), -0.13 - 0.025 * sin(float(i) * 1.7), -0.02)
		_limb(_mop, dir + Vector3(strand.x, -0.05, -0.02), dir + strand, 0.016, 0.010)

	# Первый вызов, чтобы руки сразу встали на ручку
	_process(0.0)


func _mi(parent: Node, mesh: Mesh, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _black
	m.position = pos
	m.rotation_degrees = rot_deg
	parent.add_child(m)
	return m


func _box(parent: Node, size: Vector3, pos: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mi(parent, mesh, pos)


func _ellipsoid(parent: Node, radius: float, pos: Vector3, scale_mult: Vector3) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var m := _mi(parent, mesh, pos)
	m.scale = scale_mult


func _joint(parent: Node, pos: Vector3, radius: float) -> void:
	_ellipsoid(parent, radius, pos, Vector3.ONE)


func _dynamic_joint(parent: Node, radius: float) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return _mi(parent, mesh, Vector3.ZERO)


func _shoe(parent: Node, pos: Vector3) -> void:
	_box(parent, Vector3(0.115, 0.09, 0.26), pos)


## Сужающийся сегмент тела/конечности между точками a и b
func _limb(parent: Node, a: Vector3, b: Vector3, r0: float, r1: float) -> void:
	var m := _dynamic_limb(parent, r0, r1)
	_set_limb(m, a, b)


func _dynamic_limb(parent: Node, r0: float, r1: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r0
	mesh.top_radius = r1
	mesh.height = 1.0
	mesh.radial_segments = 14
	mesh.rings = 1
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _black
	parent.add_child(m)
	return m


func _set_limb(m: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var seg_len := maxf(d.length(), 0.01)
	var mesh := m.mesh as CylinderMesh
	mesh.height = seg_len
	m.transform = Transform3D(Basis(Quaternion(Vector3.UP, d / seg_len)), (a + b) * 0.5)


## Простая двухсуставная рука: локоть смещён наружу и чуть назад
func _pose_arm(upper: MeshInstance3D, lower: MeshInstance3D, elbow_node: MeshInstance3D, hand_node: MeshInstance3D,
		shoulder: Vector3, hand: Vector3, hint: Vector3) -> void:
	var mid := (shoulder + hand) * 0.5 + hint
	_set_limb(upper, shoulder, mid)
	_set_limb(lower, mid, hand)
	elbow_node.position = mid
	hand_node.position = hand


# ============================================================
#  SCP-096 справа: чёрный силуэт, сидит спиной к уборщику и плачет
# ============================================================

func _load_scp_096() -> void:
	var scene := load(SCP_MODEL_PATH) as PackedScene
	if scene == null:
		push_warning("menu_diorama: не удалось загрузить %s" % SCP_MODEL_PATH)
		return

	var scp := scene.instantiate() as Node3D
	scp.name = "SCP_096"
	add_child(scp)
	scp.rotation.y = deg_to_rad(SCP_YAW_DEG)

	# Красим всю модель в чистый чёрный силуэт
	for node in scp.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = _black

	var players := scp.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_warning("SCP-096: в модели нет AnimationPlayer")
		return
	var ap := players[0] as AnimationPlayer
	var sit_name := _find_animation(ap, "sit")
	if sit_name.is_empty():
		push_warning("SCP-096: анимация 'sit' не найдена")
		return
	ap.get_animation(sit_name).loop_mode = Animation.LOOP_LINEAR
	ap.play(sit_name)
	ap.seek(0.6, true)

	var skel := scp.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel:
		# Ждём один кадр: после seek позы костей обновляются на следующем
		# апдейте скелета, иначе размер посчитается по стоящей rest-позе
		await get_tree().process_frame
		_fit_sitting_scp(scp, skel, SCP_SIT_HEIGHT, Vector3(SCP_X, 0.0, SCP_Z))


func _find_animation(player: AnimationPlayer, short_name: String) -> String:
	for anim_name in player.get_animation_list():
		var full := String(anim_name)
		if full == short_name:
			return full
		if full.get_slice("|", full.get_slice_count("|") - 1) == short_name:
			return full
		if short_name.to_lower() in full.to_lower():
			return full
	return ""


## У скелетной модели AABB меша не отражает текущую позу,
## поэтому размер и посадку на пол считаем по костям в позе «сидя».
func _fit_sitting_scp(model: Node3D, skel: Skeleton3D, target_height: float, target_pos: Vector3) -> void:
	var box := _skeleton_aabb(skel)
	var height := maxf(box.size.y, 0.001)
	model.scale *= target_height / height
	box = _skeleton_aabb(skel)
	var bottom_center := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	model.global_position += target_pos - bottom_center + Vector3(0.0, GROUND_MARGIN, 0.0)


func _skeleton_aabb(skel: Skeleton3D) -> AABB:
	var result := AABB()
	var found := false
	for i in skel.get_bone_count():
		var p: Vector3 = skel.global_transform * skel.get_bone_global_pose(i).origin
		if found:
			result = result.expand(p)
		else:
			result = AABB(p, Vector3.ZERO)
			found = true
	return result
