extends Node3D

const RoomTheme = preload("res://scripts/room_theme.gd")
const SCP173 = preload("res://scripts/scp_173.gd")
const SCP096 = preload("res://scripts/scp_096.gd")

## Менеджер комнаты SCP

## Модели SCP, которые появляются в комнатах. Ключ = room_id из GameData.rooms.
## path      — .glb модель
## size      — во сколько метров вписать самую большую сторону модели
## position  — где поставить модель (по центру, на полу)
## yaw_offset — доп. поворот в радианах, если модель смотрит не на игрока
## idle      — анимация, которая крутится по кругу ("" = без анимации)
## events    — анимации, которые время от времени проигрываются один раз
const SCP_MODELS := {
	"scp_096": {
		"path": "res://assets/models/scp/scp-096.glb",
		"size": 2.4,
		"position": Vector3(0.0, 0.0, -6.2),  # внутри стальной камеры
		"yaw_offset": 0.0,
		"idle": "sit",
		"events": [],
		"face_behavior": true,
		"containment": true,
	},
	"scp_173": {
		"path": "res://assets/models/scp/scp-173.glb",
		"size": 2.2,
		"position": Vector3(0.0, 0.0, -5.5),
		"yaw_offset": 0.0,
		"idle": "",  # в файле нет анимаций — статуя
		"events": [],
		"gaze_behavior": true,
	},
	"scp_086": {
		"path": "res://assets/models/scp/scp-086.glb",
		"size": 1.8,
		"position": Vector3(0.0, 0.0, -5.5),
		"yaw_offset": 0.0,
		"idle": "bubble",
		"events": [],
	},
	"scp_682": {
		"path": "res://assets/models/scp/scp-682.glb",
		"size": 4.5,
		"position": Vector3(0.0, 0.0, -6.0),
		"yaw_offset": 0.0,
		"idle": "idle",
		"events": ["roar"],
	},
}

@export var room_id: String = "scp_999"
@export var trash_scene: PackedScene
@export var spawn_points_path: NodePath = "SpawnPoints"

var trash_remaining: int = 0
var total_trash: int = 0
var is_completed: bool = false

@onready var spawn_points: Node3D = get_node_or_null(spawn_points_path)

signal room_cleaned
signal trash_count_changed(remaining: int, total: int)

func _ready() -> void:
	if GameData.has_meta("current_room_id"):
		room_id = GameData.get_meta("current_room_id")
	
	_spawn_scp.call_deferred()

	# Оформление комнаты (материалы, свет, реквизит, пыль, цветокоррекция).
	# Отложено, потому что в _ready нельзя добавлять детей в родителя, пока он «занят».
	_apply_theme.call_deferred()

	if not trash_scene:
		push_warning("Trash scene not assigned")
		return
	
	_spawn_trash()

func _apply_theme() -> void:
	var scene_root := get_parent() as Node3D
	if scene_root == null:
		return
	var scp_pos := Vector3.ZERO
	var radius := 1.7
	var has_scp := false
	if room_id == "scp_999":
		has_scp = true
	elif SCP_MODELS.has(room_id):
		var cfg: Dictionary = SCP_MODELS[room_id]
		scp_pos = cfg["position"]
		radius = clampf(float(cfg["size"]) * 0.5 + 0.9, 1.6, 3.8)
		has_scp = true
	RoomTheme.apply(scene_root, room_id, scp_pos, radius, has_scp)

func _spawn_trash() -> void:
	if not spawn_points:
		push_error("SpawnPoints not found")
		return
	
	var room_data = GameData.rooms.get(room_id, {"trash_count": 18, "class": "Euclid"})
	total_trash = room_data.get("trash_count", 18)
	trash_remaining = total_trash
	
	var points = spawn_points.get_children()
	if points.is_empty():
		push_error("No spawn points")
		return
	
	for i in range(total_trash):
		var point: Node3D = points[i % points.size()] as Node3D
		var trash = trash_scene.instantiate()

		var offset := Vector3(
			randf_range(-0.9, 0.9),
			0.05,
			randf_range(-0.9, 0.9)
		)
		# Отходов больше, чем точек спавна: каждый следующий «круг» разбрасываем шире
		if i >= points.size():
			offset.x = randf_range(-2.2, 2.2)
			offset.z = randf_range(-2.2, 2.2)

		add_child(trash)
		var pos := point.global_position + offset
		pos.x = clampf(pos.x, -7.4, 7.4)
		pos.z = clampf(pos.z, -7.4, 7.4)
		trash.global_position = pos
		trash.rotation.y = randf() * TAU
		
		match room_data.get("class", "Safe"):
			"Safe":
				trash.trash_type = "organic"
				trash.reward = 6
			"Euclid":
				trash.trash_type = "chemical"
				trash.reward = 12
			"Keter":
				trash.trash_type = "anomalous"
				trash.reward = 22
		
		trash.cleaned.connect(_on_trash_cleaned)
	
	trash_count_changed.emit(trash_remaining, total_trash)

func _on_trash_cleaned(_trash: Node3D) -> void:
	trash_remaining = max(0, trash_remaining - 1)
	trash_count_changed.emit(trash_remaining, total_trash)
	
	if trash_remaining <= 0 and not is_completed:
		is_completed = true
		_complete_room()

func _complete_room() -> void:
	GameData.complete_room(room_id)
	room_cleaned.emit()
	print("Комната ", room_id, " очищена!")


## Спавнит SCP, который принадлежит текущей комнате (и только его).
func _spawn_scp() -> void:
	if room_id == "scp_999":
		_spawn_scp_999()
	elif SCP_MODELS.has(room_id):
		_spawn_scp_model(SCP_MODELS[room_id])
	# для остальных комнат моделей пока нет — комната будет без SCP


func _spawn_scp_999() -> void:
	var npc_scene := load("res://scenes/game/scp_999.tscn") as PackedScene
	if npc_scene == null:
		push_error("Не удалось загрузить сцену SCP-999")
		return
	var npc := npc_scene.instantiate()
	add_child(npc)
	npc.position = Vector3(0.0, 0.82, 0.0)
	print("SCP-999 появился в комнате. room_id=", room_id)


func _spawn_scp_model(config: Dictionary) -> void:
	var scene := load(config["path"]) as PackedScene
	if scene == null:
		push_error("Не удалось загрузить модель: %s" % config["path"])
		return
	
	var model := scene.instantiate() as Node3D
	model.name = "SCP_Model"
	add_child(model)
	
	# Повернуть лицом к центру комнаты (glTF-модели смотрят в +Z)
	var to_center: Vector3 = -config["position"]
	model.rotation.y = atan2(to_center.x, to_center.z) + config["yaw_offset"]
	
	# Подогнать размер и поставить на пол
	_fit_model(model, config["size"], config["position"] + Vector3(0.0, 0.15, 0.0))
	
	_setup_scp_animation(model, config)

	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		player = get_tree().current_scene.get_node_or_null("Player") as Node3D

	# SCP-173: замирает под взглядом, рывком приближается, когда не смотрят
	if config.get("gaze_behavior", false):
		var behavior := SCP173.new()
		behavior.name = "SCP173_Behavior"
		add_child(behavior)
		behavior.setup(model, player)

	# SCP-096: камера + дверь + погоня после взгляда на лицо
	if config.get("face_behavior", false) or config.get("containment", false):
		var door := _build_096_containment(config["position"])
		var b096 := SCP096.new()
		b096.name = "SCP096_Behavior"
		add_child(b096)
		b096.setup(model, player, door)

	print("SCP-модель появилась в комнате. room_id=", room_id)


## Масштабирует модель так, чтобы её самая большая сторона была target_size,
## и ставит низ модели в точку target_pos.
func _fit_model(model: Node3D, target_size: float, target_pos: Vector3) -> void:
	var box := _get_world_aabb(model)
	var largest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	if largest <= 0.0001:
		push_warning("Не удалось определить размер модели SCP")
		model.global_position = target_pos
		return
	
	model.scale *= target_size / largest
	
	box = _get_world_aabb(model)
	var center := box.get_center()
	var bottom_center := Vector3(center.x, box.position.y, center.z)
	model.global_position += target_pos - bottom_center


func _get_world_aabb(root: Node) -> AABB:
	var result := AABB()
	var found := false
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		var box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
		if found:
			result = result.merge(box)
		else:
			result = box
			found = true
	return result


func _setup_scp_animation(model: Node, config: Dictionary) -> void:
	var idle_name: String = config["idle"]
	if idle_name.is_empty():
		return
	
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_warning("В модели нет AnimationPlayer: %s" % config["path"])
		return
	var player := players[0] as AnimationPlayer
	
	var idle := _find_animation(player, idle_name)
	if idle.is_empty():
		push_warning("Анимация '%s' не найдена. Доступные: %s" % [idle_name, player.get_animation_list()])
		return
	
	player.get_animation(idle).loop_mode = Animation.LOOP_LINEAR
	player.play(idle)
	
	# Разовые анимации (например, рык SCP-682) — раз в несколько секунд
	var events: Array[String] = []
	for event_name in config["events"]:
		var found := _find_animation(player, event_name)
		if found.is_empty():
			continue
		player.get_animation(found).loop_mode = Animation.LOOP_NONE
		events.append(found)
	
	if not events.is_empty():
		_run_scp_events(player, idle, events)


## Имена анимаций из .glb выглядят как "scp096_skeleton|idle" —
## ищем по короткому имени после "|".
func _find_animation(player: AnimationPlayer, short_name: String) -> String:
	for anim_name in player.get_animation_list():
		var full := String(anim_name)
		if full == short_name or full.get_slice("|", full.get_slice_count("|") - 1) == short_name:
			return full
	return ""


func _run_scp_events(player: AnimationPlayer, idle: String, events: Array[String]) -> void:
	while is_instance_valid(player):
		await get_tree().create_timer(randf_range(6.0, 12.0)).timeout
		if not is_instance_valid(player):
			return
		player.play(events.pick_random())
		await player.animation_finished
		if not is_instance_valid(player):
			return
		player.play(idle)


## Стальная камера 5×5×~3 м для SCP-096 с открываемой дверью спереди.
## Возвращает узел двери (StaticBody3D) для логики взаимодействия.
func _build_096_containment(scp_pos: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Containment096"
	add_child(root)

	# Центр камеры чуть сзади точки SCP
	var cx := scp_pos.x
	var cz := scp_pos.z - 0.2
	var half := 2.5          # 5 м / 2
	var wall_h := 3.2
	var wall_t := 0.12
	var y_mid := wall_h * 0.5

	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.28, 0.30, 0.33)
	metal.metallic = 0.92
	metal.roughness = 0.28
	metal.emission_enabled = true
	metal.emission = Color(0.08, 0.09, 0.1)
	metal.emission_energy_multiplier = 0.15

	var metal_dark := metal.duplicate() as StandardMaterial3D
	metal_dark.albedo_color = Color(0.14, 0.15, 0.17)

	# Пол камеры
	_box_static(root, Vector3(half * 2.0, 0.08, half * 2.0), Vector3(cx, 0.04, cz), metal_dark)
	# Потолок
	_box_static(root, Vector3(half * 2.0, 0.08, half * 2.0), Vector3(cx, wall_h, cz), metal_dark)
	# Задняя стена
	_box_static(root, Vector3(half * 2.0, wall_h, wall_t), Vector3(cx, y_mid, cz - half), metal)
	# Левая / правая
	_box_static(root, Vector3(wall_t, wall_h, half * 2.0), Vector3(cx - half, y_mid, cz), metal)
	_box_static(root, Vector3(wall_t, wall_h, half * 2.0), Vector3(cx + half, y_mid, cz), metal)
	# Передняя стена с проёмом: две панели по бокам + перемычка сверху
	var door_w := 1.35
	var door_h := 2.4
	var side_w := (half * 2.0 - door_w) * 0.5
	# левая панель переда
	_box_static(root, Vector3(side_w, wall_h, wall_t), Vector3(cx - half + side_w * 0.5, y_mid, cz + half), metal)
	# правая панель переда
	_box_static(root, Vector3(side_w, wall_h, wall_t), Vector3(cx + half - side_w * 0.5, y_mid, cz + half), metal)
	# перемычка над дверью
	var lintel_h := wall_h - door_h
	_box_static(root, Vector3(door_w, lintel_h, wall_t), Vector3(cx, door_h + lintel_h * 0.5, cz + half), metal)

	# Дверь (на петле слева от проёма)
	var door := StaticBody3D.new()
	door.name = "ContainmentDoor"
	door.collision_layer = 1
	door.collision_mask = 0
	root.add_child(door)
	# Петля у левого края проёма
	door.position = Vector3(cx - door_w * 0.5, 0.0, cz + half)

	var door_mesh := MeshInstance3D.new()
	var door_box := BoxMesh.new()
	door_box.size = Vector3(door_w, door_h, wall_t * 0.9)
	door_mesh.mesh = door_box
	door_mesh.material_override = metal_dark
	door_mesh.position = Vector3(door_w * 0.5, door_h * 0.5, 0.0)
	door.add_child(door_mesh)

	# Рамка / иллюминатор (заглушка — матовое стекло, лица не видно снаружи)
	var window := MeshInstance3D.new()
	var wmesh := BoxMesh.new()
	wmesh.size = Vector3(0.35, 0.22, 0.04)
	window.mesh = wmesh
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.05, 0.06, 0.07, 1.0)
	glass.metallic = 0.3
	glass.roughness = 0.15
	window.material_override = glass
	window.position = Vector3(door_w * 0.5, door_h * 0.62, wall_t * 0.5)
	door.add_child(window)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(door_w, door_h, wall_t * 0.9)
	col.shape = shape
	col.position = Vector3(door_w * 0.5, door_h * 0.5, 0.0)
	door.add_child(col)

	# Табличка
	var sign := Label3D.new()
	sign.text = "SCP-096\nНЕ СМОТРЕТЬ НА ЛИЦО"
	sign.font_size = 42
	sign.modulate = Color(0.95, 0.2, 0.15)
	sign.position = Vector3(cx + door_w * 0.55, 2.7, cz + half + 0.08)
	sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	root.add_child(sign)

	# Внутренний тусклый свет в камере
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.75, 0.8, 0.9)
	lamp.light_energy = 0.55
	lamp.omni_range = 6.0
	lamp.position = Vector3(cx, wall_h - 0.3, cz)
	root.add_child(lamp)

	return door


func _box_static(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> void:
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
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
