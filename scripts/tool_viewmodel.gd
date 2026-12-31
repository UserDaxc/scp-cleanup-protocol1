extends Node3D

## Вид от первого лица: руки в перчатках и инструменты уборщика.
## Всё построено из примитивов прямо в коде, внешние модели не нужны.
## Позы и размеры можно подправить в POSES и в функциях _build_*.

const ELBOW_R := Vector3(0.34, -0.70, 0.30)
const ELBOW_L := Vector3(-0.36, -0.72, 0.30)

## Жёсткость/демпфирование пружины viewmodel по инструментам:
## тяжёлая швабра «догоняет» движение плавно, распылитель — резко
const POSE_SPRING := {
	"mop": [110.0, 13.0],
	"vacuum": [150.0, 16.0],
	"disinfectant": [210.0, 19.0],
	"anomalous_neutralizer": [160.0, 15.0],
}

## pos — позиция инструмента относительно камеры
## rot — поворот в градусах
## reach — на каком расстоянии от стены инструмент начинает отъезжать назад
const POSES := {
	"mop": {"pos": Vector3(0.22, -0.18, -0.32), "rot": Vector3(-28.0, 10.0, 0.0), "reach": 1.3},
	"vacuum": {"pos": Vector3(0.20, -0.22, -0.38), "rot": Vector3(-24.0, 8.0, 0.0), "reach": 1.3},
	"disinfectant": {"pos": Vector3(0.20, -0.14, -0.35), "rot": Vector3(-4.0, 8.0, 0.0), "reach": 0.9},
	"anomalous_neutralizer": {"pos": Vector3(0.20, -0.14, -0.36), "rot": Vector3(-5.0, 7.0, 0.0), "reach": 1.3},
}

# Параметры пальцев: радиус, относительная длина, смещение вдоль рукояти
var _finger_r := PackedFloat32Array([0.0098, 0.0102, 0.0100, 0.0088])
var _finger_len := PackedFloat32Array([1.0, 1.06, 1.0, 0.84])
var _finger_z := PackedFloat32Array([-0.032, -0.0107, 0.0107, 0.032])

var _pivot: Node3D
var _tools: Dictionary = {}
var _grips: Dictionary = {}
var _fx: Dictionary = {}
var _hand_r: Node3D
var _hand_l: Node3D
var _arm_r: Node3D
var _arm_l: Node3D

var _current: String = ""
var _equip_drop: float = 0.0
var _equip_tween: Tween
var _swing_tween: Tween
var _swinging: bool = false
var _sw_pos: Vector3 = Vector3.ZERO
var _sw_rot: Vector3 = Vector3.ZERO
var _glow_boost: float = 0.0

var _speed: float = 0.0
var _bob_t: float = 0.0
var _time: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _retract: float = 0.0
var _retract_target: float = 0.0

# --- Реалистичная анимация: пружины, ритм, вторичное движение ---
var _rng := RandomNumberGenerator.new()
var _stroke_dur: float = 1.0        # длительность текущего цикла уборки
var _stroke_cycles: int = 2         # сколько рабочих движений в цикле
var _jit: float = 0.0               # случайный «человеческий» разброс на цикл
var _sp_pos := Vector3.ZERO         # фактическое смещение (пружина за целью)
var _sp_rot := Vector3.ZERO
var _sp_vel := Vector3.ZERO
var _sr_vel := Vector3.ZERO
var _slide_r := 0.0                 # скольжение кистей по рукояти швабры
var _slide_l := 0.0
var _slide_r_t := 0.0
var _slide_l_t := 0.0
var _grip_base_r := Transform3D.IDENTITY
var _grip_base_l := Transform3D.IDENTITY
var _liquid_level := 1.0            # уровень жидкости в баке дезинфектора

# Материалы
var _m_glove: StandardMaterial3D
var _m_pad: StandardMaterial3D
var _m_sleeve: StandardMaterial3D
var _m_band: StandardMaterial3D
var _m_stripe: StandardMaterial3D
var _m_alu: StandardMaterial3D
var _m_chrome: StandardMaterial3D
var _m_black: StandardMaterial3D
var _m_rubber: StandardMaterial3D
var _m_rubber_dark: StandardMaterial3D
var _m_yellow: StandardMaterial3D
var _m_blue: StandardMaterial3D
var _m_white: StandardMaterial3D
var _m_green: StandardMaterial3D
var _m_brass: StandardMaterial3D
var _m_glass: StandardMaterial3D
var _m_liquid: StandardMaterial3D
var _m_lens: StandardMaterial3D
var _m_mop: Array[StandardMaterial3D] = []
var _g_cyan: StandardMaterial3D
var _g_violet: StandardMaterial3D
var _g_green: StandardMaterial3D
var _g_red: StandardMaterial3D


func _ready() -> void:
	_pivot = Node3D.new()
	_pivot.name = "ToolPivot"
	add_child(_pivot)
	
	_make_materials()
	
	_tools["mop"] = _build_mop()
	_tools["vacuum"] = _build_vacuum()
	_tools["disinfectant"] = _build_sprayer()
	_tools["anomalous_neutralizer"] = _build_neutralizer()
	for id in _tools:
		var tool_node: Node3D = _tools[id]
		tool_node.visible = false
		_pivot.add_child(tool_node)
	
	_hand_r = Node3D.new()
	_hand_r.name = "HandRight"
	_hand_l = Node3D.new()
	_hand_l.name = "HandLeft"
	_arm_r = _build_arm()
	_arm_l = _build_arm()
	add_child(_arm_r)
	add_child(_arm_l)

	# Локальный свет для viewmodel
	var vm_light := OmniLight3D.new()
	vm_light.name = "ViewModelLight"
	vm_light.light_color = Color(1.0, 0.97, 0.9)
	vm_light.light_energy = 3.5
	vm_light.omni_range = 3.0
	vm_light.shadow_enabled = false
	vm_light.position = Vector3(0.12, 0.08, -0.2)
	add_child(vm_light)

	# Сразу экипируем швабру — не ждём player.gd
	if _tools.has("mop"):
		_equip_now("mop")
	print("ToolViewModel ready, tools=", _tools.keys(), " grips=", _grips.keys())


# ============================================================
#  Публичный интерфейс (вызывается из player.gd)
# ============================================================

func set_tool(tool_id: String, animate: bool = true) -> void:
	if not _tools.has(tool_id):
		push_warning("tool_viewmodel: неизвестный инструмент %s" % tool_id)
		return
	if tool_id == _current and _current != "":
		# Уже экипирован — всё равно убедимся, что виден
		if _tools.has(_current):
			(_tools[_current] as Node3D).visible = true
		return
	if not animate or _current == "":
		_equip_now(tool_id)
		return
	if _equip_tween:
		_equip_tween.kill()
	_equip_tween = create_tween()
	_equip_tween.tween_property(self, "_equip_drop", 0.45, 0.14)
	_equip_tween.tween_callback(_equip_now.bind(tool_id))
	_equip_tween.tween_property(self, "_equip_drop", 0.0, 0.2)


func play_clean(duration: float) -> void:
	if _current == "":
		return
	if _swing_tween:
		_swing_tween.kill()
	_swinging = true
	_set_emitting(true)
	# Живой ритм: длительность и число движений немного «плавают»,
	# как у человека, а не у метронома
	_jit = _rng.randf_range(-1.0, 1.0)
	_stroke_dur = maxf(duration, 0.1)
	match _current:
		"mop":
			_stroke_cycles = clampi(int(round(_stroke_dur / 0.85)), 1, 3)
		"vacuum":
			_stroke_cycles = clampi(int(round(_stroke_dur / 1.1)), 1, 2)
		"disinfectant":
			_stroke_cycles = clampi(int(round(_stroke_dur / 0.34)), 2, 6)
		_:
			_stroke_cycles = 1
	_swing_tween = create_tween()
	_swing_tween.tween_method(_on_swing, 0.0, 1.0, _stroke_dur)
	_swing_tween.tween_callback(_stop_swing)


func play_idle_swing() -> void:
	if not _swinging:
		play_clean(0.7)


func is_swinging() -> bool:
	return _swinging


func update_motion(horizontal_speed: float) -> void:
	_speed = horizontal_speed


func add_look(relative: Vector2) -> void:
	_sway += relative * 0.0007


# ============================================================
#  Обновление каждый кадр
# ============================================================

func _physics_process(_delta: float) -> void:
	# Если перед камерой стена — отодвигаем инструмент к игроку, чтобы не торчал сквозь неё
	var cam := get_parent() as Camera3D
	if cam == null or _current == "":
		return
	var pose: Dictionary = POSES[_current]
	var reach: float = pose["reach"]
	var from := cam.global_position
	var to := from + (-cam.global_transform.basis.z) * reach
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_retract_target = 0.0
	else:
		var hit_pos: Vector3 = hit["position"]
		_retract_target = clampf(reach - from.distance_to(hit_pos), 0.0, 0.5)


func _process(delta: float) -> void:
	_time += delta
	if _current == "":
		return
	
	var pose: Dictionary = POSES[_current]
	var rest_pos: Vector3 = pose["pos"]
	var rest_rot: Vector3 = pose["rot"]
	
	# Покачивание при ходьбе: «восьмёрка» корпуса + дыхание в покое
	var k := clampf(_speed / 5.0, 0.0, 1.0)
	_bob_t += delta * (4.0 + _speed * 1.6)
	var bob := Vector3(
		sin(_bob_t * 0.5) * 0.008,
		-absf(sin(_bob_t)) * 0.010,
		0.0
	) * k
	bob.y += sin(_time * 1.5) * 0.0018
	
	# Инерция при повороте мышью
	_sway = _sway.lerp(Vector2.ZERO, clampf(delta * 7.0, 0.0, 1.0))
	_retract = lerpf(_retract, _retract_target, clampf(delta * 14.0, 0.0, 1.0))
	
	# Микро-движение в простое: дыхание, тремор рук, перенос веса
	if not _swinging:
		_sw_pos = Vector3(
			sin(_time * 0.7) * 0.0035 + sin(_time * 2.9) * 0.0006,
			sin(_time * 1.5) * 0.0032,
			sin(_time * 0.5) * 0.0025
		)
		_sw_rot = Vector3(
			sin(_time * 0.9) * 0.010,
			sin(_time * 0.6 + 1.7) * 0.016,
			sin(_time * 0.75) * 0.006
		)
		_slide_r_t = 0.0
		_slide_l_t = 0.0
	
	# Пружинное следование: инструмент с массой, движение догоняет цель
	var sp: Array = POSE_SPRING.get(_current, [150.0, 16.0])
	var h := minf(delta, 1.0 / 30.0)
	var r := _spring3(_sp_pos, _sp_vel, _sw_pos, sp[0], sp[1], h)
	_sp_pos = r[0]
	_sp_vel = r[1]
	r = _spring3(_sp_rot, _sr_vel, _sw_rot, sp[0], sp[1] * 1.15, h)
	_sp_rot = r[0]
	_sr_vel = r[1]
	_slide_r = lerpf(_slide_r, _slide_r_t, clampf(delta * 12.0, 0.0, 1.0))
	_slide_l = lerpf(_slide_l, _slide_l_t, clampf(delta * 12.0, 0.0, 1.0))
	
	var euler := _rad(rest_rot) + _sp_rot
	euler.y += clampf(-_sway.x, -0.12, 0.12)
	euler.x += clampf(-_sway.y, -0.08, 0.08)
	# Крен при шаге — корпус балансирует инструмент
	euler.z += sin(_bob_t * 0.5) * 0.012 * k
	
	var pos := rest_pos + _sp_pos + bob + Vector3(0.0, -_equip_drop, _retract)
	_pivot.transform = Transform3D(Basis.from_euler(euler), pos)
	
	# Скольжение кистей по рукояти (швабра)
	if _hand_r:
		_hand_r.transform.origin = _grip_base_r.origin + Vector3(0.0, 0.0, _slide_r)
	if _hand_l:
		_hand_l.transform.origin = _grip_base_l.origin + Vector3(0.0, 0.0, _slide_l)
	
	_update_arm(_arm_r, _hand_r, ELBOW_R)
	_update_arm(_arm_l, _hand_l, ELBOW_L)
	_animate_fx(delta)


## Пружина (semi-implicit Euler) для Vector3: возвращает [позиция, скорость]
func _spring3(cur: Vector3, vel: Vector3, target: Vector3, stiff: float, damp: float, h: float) -> Array:
	vel += ((target - cur) * stiff - vel * damp) * h
	cur += vel * h
	return [cur, vel]


func _update_arm(arm: Node3D, hand: Node3D, elbow_local: Vector3) -> void:
	if arm == null or hand == null or not hand.is_inside_tree():
		return
	var wrist_local: Vector3 = hand.get_meta("wrist", Vector3.ZERO)
	var wrist := hand.to_global(wrist_local)
	var elbow := global_transform * elbow_local
	var dir := elbow - wrist
	var length := dir.length()
	if length < 0.02:
		return
	arm.global_transform = Transform3D(_basis_from_y(dir), wrist)
	var sleeve := arm.get_node("Sleeve") as MeshInstance3D
	(sleeve.mesh as CylinderMesh).height = length
	sleeve.position.y = length * 0.5


func _animate_fx(delta: float) -> void:
	var fx: Dictionary = _fx.get(_current, {})
	if fx.is_empty():
		return
	var glow_list: Array = fx.get("glow", [])
	for entry in glow_list:
		var mat := entry[0] as StandardMaterial3D
		var base: float = entry[1]
		mat.emission_energy_multiplier = base * (1.0 + 0.18 * sin(_time * 3.0) + _glow_boost * 1.5)
	var spin := fx.get("spin") as Node3D
	if spin:
		spin.rotate_z(delta * (1.5 + _glow_boost * 8.0))
	# Уровень жидкости в баке убывает во время распыления
	var liquid := fx.get("liquid") as MeshInstance3D
	if liquid and liquid.mesh is CylinderMesh:
		if _swinging and _current == "disinfectant":
			_liquid_level = maxf(0.25, _liquid_level - delta * 0.04)
		var lh: float = 0.12 * _liquid_level
		(liquid.mesh as CylinderMesh).height = lh
		liquid.position.y = -0.29 + lh * 0.5


# ============================================================
#  Экипировка и анимация взмаха
# ============================================================

func _equip_now(tool_id: String) -> void:
	if _current != "" and _tools.has(_current):
		(_tools[_current] as Node3D).visible = false
	_stop_swing()
	_current = tool_id
	var t: Node3D = _tools[tool_id]
	t.visible = true
	var g: Dictionary = _grips[tool_id]
	_grip_base_r = g["r"]
	_grip_base_l = g["l"]
	_slide_r = 0.0
	_slide_l = 0.0
	_slide_r_t = 0.0
	_slide_l_t = 0.0
	_sp_pos = Vector3.ZERO
	_sp_rot = Vector3.ZERO
	_sp_vel = Vector3.ZERO
	_sr_vel = Vector3.ZERO
	_attach_hand(_hand_r, t, g["r"], 1.0, g["pr_r"])
	_attach_hand(_hand_l, t, g["l"], -1.0, g["pr_l"])


func _attach_hand(hand: Node3D, tool_node: Node3D, xform: Transform3D, side: float, pole_radius: float) -> void:
	if hand.get_parent():
		hand.get_parent().remove_child(hand)
	tool_node.add_child(hand)
	hand.transform = xform
	_rebuild_hand(hand, side, pole_radius)


func _on_swing(t: float) -> void:
	match _current:
		"mop":
			_on_swing_mop(t)
		"vacuum":
			_on_swing_vacuum(t)
		"disinfectant":
			_on_swing_sprayer(t)
		_:
			_on_swing_neutralizer(t)


## Швабра: чередующиеся толчок и возврат. Толчок — с ускорением и
## замедлением у пола (голова прижимается к покрытию), возврат быстрее;
## кисть разворачивает голову в другую сторону, нижняя рука скользит по древку.
func _on_swing_mop(t: float) -> void:
	var env := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.94, 1.0, t))
	var ph := fmod(t * float(_stroke_cycles), 1.0)
	var forward: float
	if ph < 0.58:
		var p := ph / 0.58
		forward = 1.0 - pow(1.0 - p, 2.2)
	else:
		var p := (ph - 0.58) / 0.42
		forward = pow(1.0 - p, 1.6)
	var amp := 1.0 + _jit * 0.10 * sin(t * TAU)
	_sw_pos = Vector3(
		0.026 * sin(ph * TAU + _jit) * amp,
		-0.008 * forward + 0.004 * sin(ph * TAU * 2.0),
		-0.055 - 0.150 * forward * amp
	) * env
	# Чем дальше голова — тем плосче лежит древко; на возврате запястье доворачивает
	_sw_rot = Vector3(
		deg_to_rad(9.0 - 15.0 * forward) * env,
		deg_to_rad(3.0 * sin(ph * TAU)) * env,
		deg_to_rad(7.0 * sin(ph * TAU + 0.4)) * env
	)
	_slide_l_t = -0.10 * forward * env
	_slide_r_t = 0.025 * forward * env
	_glow_boost = 0.0
	_set_emitting(false)


## Пылесос: толкают с инерцией (масса корпуса), назад тянут медленнее;
## постоянная мелкая вибрация мотора, на смене хода насадка доворачивается.
func _on_swing_vacuum(t: float) -> void:
	var env := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.92, 1.0, t))
	var ph := fmod(t * float(_stroke_cycles), 1.0)
	var forward: float
	if ph < 0.52:
		var p := ph / 0.52
		forward = p * p * (3.0 - 2.0 * p)
	else:
		var p := (ph - 0.52) / 0.48
		forward = pow(1.0 - p, 1.7)
	var motor := sin(t * TAU * 34.0) * 0.0022 + sin(t * TAU * 51.0) * 0.0009
	_sw_pos = Vector3(
		motor,
		-0.004 * forward + absf(motor) * 0.5,
		-0.016 - 0.055 * forward
	) * env + Vector3(motor * 0.6, 0.0, 0.0)
	_sw_rot = Vector3(
		deg_to_rad(-2.0 - 4.0 * forward) * env,
		deg_to_rad(4.5 * sin(ph * TAU)) * env,
		deg_to_rad(1.0 * sin(t * TAU * 1.7)) * env
	)
	_slide_l_t = 0.0
	_slide_r_t = 0.0
	_glow_boost = 0.0
	_set_emitting(false)


## Дезинфектор: серия нажатий курка с живым неровным ритмом. Каждое
## нажатие — короткий прогиб кисти, отдача назад и вспышка дымки;
## между нажатиями рука чуть «гуляет».
func _on_swing_sprayer(t: float) -> void:
	var env := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.95, 1.0, t))
	var n := float(_stroke_cycles)
	var press := 0.0
	for i in _stroke_cycles:
		var center: float = (float(i) + 0.5) / n + _jit * 0.012
		var d: float = t - center
		if d >= 0.0 and d < 0.16:
			var u := d / 0.16
			press = maxf(press, sin(u * PI) * (1.0 - u * 0.25))
	var drift := sin(t * TAU * n * 0.5 + _jit) * 0.004
	_sw_pos = Vector3(
		drift * 0.6,
		-0.012 * press + drift * 0.3,
		-0.018 - 0.028 * press
	) * env
	_sw_rot = Vector3(
		(deg_to_rad(-3.0) - deg_to_rad(2.2) * press) * env,
		deg_to_rad(1.2 * sin(t * TAU * 1.3)) * env,
		deg_to_rad(0.8) * press * env
	)
	_glow_boost = press * 0.4
	_set_emitting(press > 0.25)


## Нейтрализатор: тяжёлый прибор — руки заметно дрожат; при зарядке
## человек замирает и стабилизирует ствол; разряд — резкая отдача
## с подбросом ствола и восстановлением через лёгкий перелёт.
func _on_swing_neutralizer(t: float) -> void:
	var charge := smoothstep(0.0, 0.55, t)
	var kick := exp(-pow((t - 0.66) * 14.0, 2.0))
	var recover := smoothstep(0.66, 0.90, t) * (1.0 - smoothstep(0.90, 1.0, t))
	var tremor := (sin(t * TAU * 8.3) * 0.0016 + sin(t * TAU * 3.1 + _jit) * 0.0012) * (1.0 - charge * 0.65)
	_sw_pos = Vector3(
		tremor * 1.4,
		0.010 * charge - 0.006 * kick + tremor,
		0.050 * charge - 0.045 * kick + 0.012 * recover
	)
	_sw_rot = Vector3(
		deg_to_rad(4.0) * charge - deg_to_rad(9.0) * kick + deg_to_rad(1.5) * recover,
		tremor * 8.0,
		tremor * 5.0
	)
	_glow_boost = charge * 0.7 + kick * 2.6
	_set_emitting(kick > 0.25)



func _stop_swing() -> void:
	if _swing_tween:
		_swing_tween.kill()
	_swinging = false
	_sw_pos = Vector3.ZERO
	_sw_rot = Vector3.ZERO
	_slide_r_t = 0.0
	_slide_l_t = 0.0
	_glow_boost = 0.0
	_set_emitting(false)


func _set_emitting(value: bool) -> void:
	var fx: Dictionary = _fx.get(_current, {})
	var particles := fx.get("particles") as CPUParticles3D
	if particles:
		particles.emitting = value


# ============================================================
#  Материалы
# ============================================================

func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	# UNSHADED — viewmodel всегда виден, не зависит от освещения комнаты
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = false
	return m


func _glow(color: Color, energy: float = 2.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(0.2)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	return m


func _glass(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _make_materials() -> void:
	_m_glove = _mat(Color(0.96, 0.78, 0.07), 0.0, 0.38)
	_m_pad = _mat(Color(0.08, 0.08, 0.09), 0.0, 0.9)
	_m_sleeve = _mat(Color(0.13, 0.16, 0.21), 0.0, 0.85)
	_m_band = _mat(Color(0.06, 0.06, 0.07), 0.0, 0.9)
	_m_stripe = _mat(Color(0.78, 0.8, 0.82), 0.4, 0.35)
	_m_alu = _mat(Color(0.74, 0.76, 0.79), 0.9, 0.3)
	_m_chrome = _mat(Color(0.88, 0.9, 0.93), 1.0, 0.16)
	_m_black = _mat(Color(0.07, 0.07, 0.08), 0.3, 0.55)
	_m_rubber = _mat(Color(0.1, 0.1, 0.11), 0.0, 0.92)
	_m_rubber_dark = _mat(Color(0.04, 0.04, 0.045), 0.0, 0.95)
	_m_yellow = _mat(Color(0.95, 0.72, 0.05), 0.1, 0.5)
	_m_blue = _mat(Color(0.12, 0.3, 0.7), 0.0, 0.45)
	_m_white = _mat(Color(0.92, 0.93, 0.95), 0.05, 0.35)
	_m_green = _mat(Color(0.1, 0.65, 0.3), 0.0, 0.45)
	_m_brass = _mat(Color(0.82, 0.62, 0.22), 0.9, 0.3)
	_m_glass = _glass(Color(0.75, 0.95, 0.85, 0.25))
	_m_liquid = _glow(Color(0.25, 0.95, 0.5), 0.9)
	_m_liquid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_m_liquid.albedo_color = Color(0.2, 0.8, 0.4, 0.7)
	_m_lens = _glass(Color(0.2, 0.3, 0.4, 0.45))
	_m_mop = [
		_mat(Color(0.88, 0.85, 0.76), 0.0, 0.95),
		_mat(Color(0.8, 0.79, 0.74), 0.0, 0.95),
		_mat(Color(0.68, 0.67, 0.64), 0.0, 0.95),
	]
	_g_cyan = _glow(Color(0.2, 0.9, 1.0), 3.0)
	_g_violet = _glow(Color(0.65, 0.3, 1.0), 2.5)
	_g_green = _glow(Color(0.2, 1.0, 0.4), 2.0)
	_g_red = _glow(Color(1.0, 0.15, 0.1), 2.0)


# ============================================================
#  Помощники построения геометрии
# ============================================================

func _rad(v: Vector3) -> Vector3:
	return Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z))


func _basis_from_y(y_dir: Vector3) -> Basis:
	var yy := y_dir.normalized()
	var ref := Vector3.RIGHT
	if absf(yy.dot(Vector3.RIGHT)) > 0.9:
		ref = Vector3.FORWARD
	var zz := ref.cross(yy).normalized()
	var xx := yy.cross(zz).normalized()
	return Basis(xx, yy, zz)


func _mi(mesh: Mesh, mat: Material, parent: Node, xform: Transform3D = Transform3D.IDENTITY) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.transform = xform
	parent.add_child(m)
	return m


func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mi(mesh, mat, parent, Transform3D(Basis.from_euler(_rad(rot_deg)), pos))


func _sphere(parent: Node, radius: float, pos: Vector3, mat: Material, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	return _mi(mesh, mat, parent, Transform3D(Basis.from_scale(scl), pos))


## Цилиндр вдоль оси Y; r0 — радиус снизу (y0), r1 — радиус сверху (y1)
func _cyl_y(parent: Node, y0: float, y1: float, r0: float, r1: float, mat: Material, pos_xz: Vector2 = Vector2.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r0
	mesh.top_radius = r1
	mesh.height = absf(y1 - y0)
	mesh.radial_segments = 20
	mesh.rings = 1
	return _mi(mesh, mat, parent, Transform3D(Basis.IDENTITY, Vector3(pos_xz.x, (y0 + y1) * 0.5, pos_xz.y)))


## Цилиндр вдоль оси Z; r0 — радиус на конце z0 (меньшее z), r1 — на конце z1
func _cyl_z(parent: Node, z0: float, z1: float, r0: float, r1: float, mat: Material, pos_xy: Vector2 = Vector2.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r0
	mesh.top_radius = r1
	mesh.height = absf(z1 - z0)
	mesh.radial_segments = 20
	mesh.rings = 1
	var b := Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0))
	return _mi(mesh, mat, parent, Transform3D(b, Vector3(pos_xy.x, pos_xy.y, (z0 + z1) * 0.5)))


## Цилиндр вдоль оси X
func _cyl_x(parent: Node, x0: float, x1: float, r: float, mat: Material, pos_yz: Vector2 = Vector2.ZERO) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = r
	mesh.top_radius = r
	mesh.height = absf(x1 - x0)
	mesh.radial_segments = 20
	mesh.rings = 1
	var b := Basis.from_euler(Vector3(0.0, 0.0, -PI * 0.5))
	return _mi(mesh, mat, parent, Transform3D(b, Vector3((x0 + x1) * 0.5, pos_yz.x, pos_yz.y)))


## Кольцо вокруг оси Y
func _torus_y(parent: Node, ring_r: float, tube_r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = ring_r - tube_r
	mesh.outer_radius = ring_r + tube_r
	mesh.rings = 24
	mesh.ring_segments = 8
	return _mi(mesh, mat, parent, Transform3D(Basis.IDENTITY, pos))


## Кольцо вокруг оси Z
func _torus_z(parent: Node, ring_r: float, tube_r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = ring_r - tube_r
	mesh.outer_radius = ring_r + tube_r
	mesh.rings = 24
	mesh.ring_segments = 8
	var b := Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0))
	return _mi(mesh, mat, parent, Transform3D(b, pos))


func _capsule_between(parent: Node, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = a.distance_to(b) + radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 4
	var basis := Basis.IDENTITY
	if a.distance_to(b) > 0.0001:
		basis = _basis_from_y(b - a)
	return _mi(mesh, mat, parent, Transform3D(basis, (a + b) * 0.5))


func _bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: float) -> Vector3:
	var w := 1.0 - u
	return p0 * (w * w * w) + p1 * (3.0 * w * w * u) + p2 * (3.0 * w * u * u) + p3 * (u * u * u)


func _make_particles(color: Color, amount: int, speed: float, spread_deg: float, grav: Vector3, size: float, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3(0.0, 0.0, -1.0)
	p.spread = spread_deg
	p.gravity = grav
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.local_coords = false
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	p.mesh = mesh
	return p


# ============================================================
#  Руки в перчатках
# ============================================================

func _build_arm() -> Node3D:
	var arm := Node3D.new()
	arm.name = "Arm"
	
	var sleeve_mesh := CylinderMesh.new()
	sleeve_mesh.bottom_radius = 0.039
	sleeve_mesh.top_radius = 0.058
	sleeve_mesh.height = 0.6
	sleeve_mesh.radial_segments = 20
	sleeve_mesh.rings = 1
	var sleeve := _mi(sleeve_mesh, _m_sleeve, arm)
	sleeve.name = "Sleeve"
	
	# Эластичная манжета у запястья
	var band_mesh := CylinderMesh.new()
	band_mesh.bottom_radius = 0.0415
	band_mesh.top_radius = 0.0415
	band_mesh.height = 0.03
	band_mesh.radial_segments = 20
	band_mesh.rings = 1
	_mi(band_mesh, _m_band, arm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.04, 0.0)))
	
	# Светоотражающая полоса
	var stripe_mesh := CylinderMesh.new()
	stripe_mesh.bottom_radius = 0.0475
	stripe_mesh.top_radius = 0.0475
	stripe_mesh.height = 0.022
	stripe_mesh.radial_segments = 20
	stripe_mesh.rings = 1
	_mi(stripe_mesh, _m_stripe, arm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.22, 0.0)))
	return arm


## Строит кисть в резиновой перчатке, обхватывающую стержень радиусом pole_radius.
## Ось рукояти — локальная Z. Запястье смотрит вниз (-Y).
func _rebuild_hand(hand: Node3D, side: float, pr: float) -> void:
	for c in hand.get_children():
		hand.remove_child(c)
		c.queue_free()
	
	var px := side * (pr + 0.014)
	
	# Ладонь: основание, линия костяшек и мякоть у запястья
	_box(hand, Vector3(0.028, 0.072, 0.084), Vector3(px, -0.044, 0.0), _m_glove)
	_capsule_between(hand, Vector3(px, -0.004, -0.040), Vector3(px, -0.004, 0.040), 0.0165, _m_glove)
	_sphere(hand, 0.030, Vector3(px, -0.072, 0.0), _m_glove, Vector3(0.55, 0.9, 1.45))
	
	# Четыре пальца: три фаланги, дуга вокруг рукояти
	for i in 4:
		var fr: float = _finger_r[i]
		var rf: float = pr + fr
		var total: float = minf(4.6, 0.105 * _finger_len[i] / rf)
		var pts: Array[Vector3] = []
		for s in 4:
			var th: float = total * float(s) / 3.0
			pts.append(Vector3(side * rf * cos(th), rf * sin(th), _finger_z[i]))
		for s in 3:
			var r: float = fr * (1.0 - 0.04 * float(s))
			_capsule_between(hand, pts[s], pts[s + 1], r, _m_glove)
		# Защитная накладка на костяшке
		var pad_r: float = rf + fr * 0.75
		var pad_pos := Vector3(side * pad_r * cos(0.55), pad_r * sin(0.55), _finger_z[i])
		_sphere(hand, 0.0075, pad_pos, _m_pad, Vector3(1.0, 0.55, 1.1))
	
	# Большой палец
	var t_a := Vector3(side * (pr + 0.016), -0.052, -0.040)
	var t_b := Vector3(side * (pr + 0.012), -0.016, -0.054)
	var t_c := Vector3(side * (pr * 0.9 + 0.010), 0.018, -0.050)
	_capsule_between(hand, t_a, t_b, 0.0115, _m_glove)
	_capsule_between(hand, t_b, t_c, 0.0105, _m_glove)
	
	# Манжета перчатки с резинкой
	_cyl_y(hand, -0.150, -0.082, 0.0345, 0.0345, _m_glove, Vector2(px, 0.0))
	_torus_y(hand, 0.0355, 0.0035, Vector3(px, -0.148, 0.0), _m_band)
	
	hand.set_meta("wrist", Vector3(px, -0.15, 0.0))


# ============================================================
#  ШВАБРА
# ============================================================

func _build_mop() -> Node3D:
	var t := Node3D.new()
	t.name = "Mop"
	
	# Алюминиевая ручка и прорезиненные накладки под руки
	_cyl_z(t, -1.0, 0.42, 0.0155, 0.0155, _m_alu)
	_cyl_z(t, -0.02, 0.38, 0.0195, 0.0195, _m_rubber)
	_cyl_z(t, -0.40, -0.16, 0.0190, 0.0190, _m_rubber)
	for i in 9:
		_torus_z(t, 0.0195, 0.0016, Vector3(0.0, 0.0, 0.0 + 0.04 * float(i)), _m_rubber_dark)
	for i in 5:
		_torus_z(t, 0.0190, 0.0016, Vector3(0.0, 0.0, -0.38 + 0.045 * float(i)), _m_rubber_dark)
	_sphere(t, 0.0215, Vector3(0.0, 0.0, 0.42), _m_rubber_dark, Vector3(1.0, 1.0, 0.7))
	
	# Жёлтая предупреждающая лента и хромированная муфта
	_cyl_z(t, -0.58, -0.53, 0.0165, 0.0165, _m_yellow)
	_cyl_z(t, -0.99, -0.92, 0.0215, 0.0215, _m_chrome)
	_torus_z(t, 0.0215, 0.002, Vector3(0.0, 0.0, -0.92), _m_black)
	
	# Шарнир и вилка крепления головы
	_sphere(t, 0.026, Vector3(0.0, 0.0, -1.03), _m_chrome)
	_box(t, Vector3(0.006, 0.05, 0.045), Vector3(0.023, -0.012, -1.06), _m_chrome)
	_box(t, Vector3(0.006, 0.05, 0.045), Vector3(-0.023, -0.012, -1.06), _m_chrome)
	_cyl_x(t, -0.032, 0.032, 0.006, _m_black, Vector2(-0.015, -1.06))
	
	# Голова: пластиковый держатель, металлическая скоба
	_box(t, Vector3(0.30, 0.018, 0.06), Vector3(0.0, -0.035, -1.06), _m_blue)
	_box(t, Vector3(0.31, 0.006, 0.066), Vector3(0.0, -0.047, -1.06), _m_chrome)
	_box(t, Vector3(0.012, 0.032, 0.056), Vector3(0.151, -0.035, -1.06), _m_blue)
	_box(t, Vector3(0.012, 0.032, 0.056), Vector3(-0.151, -0.035, -1.06), _m_blue)
	for i in 5:
		_box(t, Vector3(0.004, 0.012, 0.062), Vector3(-0.08 + 0.04 * float(i), -0.026, -1.06), _m_black)
	
	# Хлопковые пряди: три ряда по 15
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for row in 3:
		var zz := -1.082 + 0.022 * float(row)
		for i in 15:
			var u := float(i) / 14.0 * 2.0 - 1.0
			var length := rng.randf_range(0.15, 0.2)
			var tilt := u * 0.22 + rng.randf_range(-0.08, 0.08)
			var center := Vector3(
				u * 0.14 + sin(tilt) * length * 0.5,
				-0.047 - cos(tilt) * length * 0.5,
				zz
			)
			var mesh := CapsuleMesh.new()
			mesh.radius = 0.0065
			mesh.height = length
			mesh.radial_segments = 6
			mesh.rings = 2
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.1, 0.1), 0.0, tilt))
			_mi(mesh, _m_mop[rng.randi() % 3], t, Transform3D(b, center))
	
	_grips["mop"] = {
		"r": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.14)),
		"pr_r": 0.0195,
		"l": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.28)),
		"pr_l": 0.019,
	}
	return t


# ============================================================
#  ПРОМЫШЛЕННЫЙ ПЫЛЕСОС
# ============================================================

func _build_vacuum() -> Node3D:
	var t := Node3D.new()
	t.name = "Vacuum"
	
	# Корпус двигателя
	_box(t, Vector3(0.075, 0.085, 0.22), Vector3(0.0, 0.0, 0.10), _m_yellow)
	_box(t, Vector3(0.079, 0.018, 0.20), Vector3(0.0, -0.034, 0.10), _m_black)
	for i in 5:
		var vz := 0.03 + 0.025 * float(i)
		_box(t, Vector3(0.002, 0.045, 0.008), Vector3(0.0385, 0.005, vz), _m_black)
		_box(t, Vector3(0.002, 0.045, 0.008), Vector3(-0.0385, 0.005, vz), _m_black)
	# Предупреждающие полосы
	for i in 4:
		var sz := 0.02 + 0.045 * float(i)
		_box(t, Vector3(0.0022, 0.012, 0.016), Vector3(0.0381, 0.034, sz + 0.07), _m_black, Vector3(0.0, 0.0, 0.0))
		_box(t, Vector3(0.0022, 0.012, 0.016), Vector3(-0.0381, 0.034, sz + 0.07), _m_black, Vector3(0.0, 0.0, 0.0))
	var led := _box(t, Vector3(0.012, 0.004, 0.022), Vector3(0.0, 0.0435, 0.05), _g_green)
	led.name = "Led"
	
	# D-образная рукоять и курок
	_cyl_y(t, 0.04, 0.15, 0.017, 0.017, _m_rubber, Vector2(0.0, 0.16))
	_cyl_z(t, 0.04, 0.16, 0.017, 0.017, _m_rubber, Vector2(0.0, 0.15))
	_sphere(t, 0.019, Vector3(0.0, 0.15, 0.16), _m_rubber)
	for i in 3:
		_torus_y(t, 0.0172, 0.0015, Vector3(0.0, 0.07 + 0.03 * float(i), 0.16), _m_rubber_dark)
	_box(t, Vector3(0.012, 0.04, 0.014), Vector3(0.0, 0.065, 0.133), _m_black, Vector3(-12.0, 0.0, 0.0))
	
	# Хромированная труба с накладкой под левую руку
	_cyl_z(t, -0.86, 0.02, 0.021, 0.021, _m_chrome)
	_cyl_z(t, -0.43, -0.21, 0.0235, 0.0235, _m_rubber)
	for i in 4:
		_torus_z(t, 0.0235, 0.0016, Vector3(0.0, 0.0, -0.40 + 0.05 * float(i)), _m_rubber_dark)
	_cyl_z(t, -0.12, -0.08, 0.0245, 0.0245, _m_black)
	_cyl_z(t, -0.84, -0.80, 0.0245, 0.0245, _m_black)
	
	# Гофрированный шланг от корпуса назад и вниз
	var p0 := Vector3(0.0, 0.0, 0.215)
	var p1 := Vector3(0.0, -0.02, 0.42)
	var p2 := Vector3(0.10, -0.10, 0.62)
	var p3 := Vector3(0.26, -0.30, 0.82)
	_cyl_z(t, 0.20, 0.235, 0.034, 0.034, _m_black)
	var count := 18
	for i in count + 1:
		var u := float(i) / float(count)
		var pos := _bezier(p0, p1, p2, p3, u)
		var tangent := _bezier(p0, p1, p2, p3, minf(u + 0.02, 1.0)) - _bezier(p0, p1, p2, p3, maxf(u - 0.02, 0.0))
		var b := _basis_from_y(tangent)
		var ring := CylinderMesh.new()
		ring.top_radius = 0.037
		ring.bottom_radius = 0.037
		ring.height = 0.02
		ring.radial_segments = 14
		ring.rings = 1
		_mi(ring, _m_rubber_dark, t, Transform3D(b, pos))
		var valley := CylinderMesh.new()
		valley.top_radius = 0.031
		valley.bottom_radius = 0.031
		valley.height = 0.034
		valley.radial_segments = 14
		valley.rings = 1
		_mi(valley, _m_black, t, Transform3D(b, pos))
	
	# Напольная насадка
	_sphere(t, 0.03, Vector3(0.0, -0.005, -0.87), _m_black)
	_box(t, Vector3(0.34, 0.045, 0.13), Vector3(0.0, -0.045, -0.94), _m_yellow)
	_box(t, Vector3(0.28, 0.005, 0.09), Vector3(0.0, -0.0215, -0.94), _m_lens)
	_box(t, Vector3(0.345, 0.012, 0.135), Vector3(0.0, -0.075, -0.94), _m_black)
	_box(t, Vector3(0.34, 0.012, 0.012), Vector3(0.0, -0.082, -1.01), _m_rubber_dark)
	_box(t, Vector3(0.30, 0.01, 0.01), Vector3(0.0, -0.06, -1.008), _m_black)
	_cyl_x(t, 0.16, 0.18, 0.018, _m_black, Vector2(-0.065, -0.88))
	_cyl_x(t, -0.18, -0.16, 0.018, _m_black, Vector2(-0.065, -0.88))
	
	_grips["vacuum"] = {
		"r": Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3(0.0, 0.095, 0.16)),
		"pr_r": 0.017,
		"l": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.32)),
		"pr_l": 0.0235,
	}
	return t


# ============================================================
#  ДЕЗИНФЕКТОР
# ============================================================

func _build_sprayer() -> Node3D:
	var t := Node3D.new()
	t.name = "Disinfectant"
	
	# Корпус пистолета
	_cyl_z(t, -0.30, 0.12, 0.032, 0.032, _m_white)
	_sphere(t, 0.034, Vector3(0.0, 0.0, 0.12), _m_white, Vector3(1.0, 1.0, 0.6))
	for i in 3:
		_torus_z(t, 0.0325, 0.0022, Vector3(0.0, 0.0, -0.16 - 0.03 * float(i)), _m_green)
	
	# Рукоять, курок и скоба
	_cyl_y(t, -0.17, -0.03, 0.019, 0.022, _m_rubber, Vector2(0.0, 0.07))
	for i in 3:
		_torus_y(t, 0.0215, 0.0016, Vector3(0.0, -0.07 - 0.03 * float(i), 0.07), _m_rubber_dark)
	_box(t, Vector3(0.011, 0.045, 0.016), Vector3(0.0, -0.065, 0.022), _m_black, Vector3(15.0, 0.0, 0.0))
	_box(t, Vector3(0.011, 0.006, 0.07), Vector3(0.0, -0.098, 0.03), _m_white)
	_box(t, Vector3(0.011, 0.06, 0.006), Vector3(0.0, -0.066, -0.006), _m_white)
	
	# Бак: стекло, жидкость, обод, дно и риски уровня
	_cyl_y(t, -0.30, -0.05, 0.058, 0.058, _m_glass, Vector2(0.0, -0.12))
	var liquid := _cyl_y(t, -0.29, -0.17, 0.052, 0.052, _m_liquid, Vector2(0.0, -0.12))
	_cyl_y(t, -0.075, -0.05, 0.061, 0.061, _m_white, Vector2(0.0, -0.12))
	_cyl_y(t, -0.315, -0.295, 0.061, 0.061, _m_black, Vector2(0.0, -0.12))
	for i in 5:
		_box(t, Vector3(0.022, 0.0025, 0.004), Vector3(0.0, -0.11 - 0.03 * float(i), -0.062), _m_black)
	_cyl_y(t, -0.215, -0.20, 0.0595, 0.0595, _m_yellow, Vector2(0.0, -0.12))
	
	# Насос на верхней стороне
	_cyl_y(t, 0.03, 0.085, 0.007, 0.007, _m_chrome, Vector2(0.0, -0.20))
	_cyl_y(t, 0.085, 0.10, 0.02, 0.02, _m_black, Vector2(0.0, -0.20))
	
	# Сопло
	_cyl_z(t, -0.36, -0.30, 0.016, 0.032, _m_brass)
	_cyl_z(t, -0.385, -0.36, 0.010, 0.014, _m_black)
	_torus_z(t, 0.0165, 0.002, Vector3(0.0, 0.0, -0.355), _m_black)
	
	# Манометр на левом боку (его видно из-за плеча игрока)
	_cyl_x(t, -0.046, -0.032, 0.022, _m_chrome, Vector2(0.012, -0.08))
	_cyl_x(t, -0.0475, -0.0455, 0.019, _m_white, Vector2(0.012, -0.08))
	_box(t, Vector3(0.002, 0.014, 0.0015), Vector3(-0.0485, 0.016, -0.08), _g_red, Vector3(-35.0, 0.0, 0.0))
	
	var mist := _make_particles(Color(0.75, 1.0, 0.85, 0.45), 45, 2.0, 11.0, Vector3(0.0, -0.5, 0.0), 0.013, 0.7)
	mist.position = Vector3(0.0, 0.0, -0.39)
	t.add_child(mist)
	_fx["disinfectant"] = {"particles": mist, "glow": [[_m_liquid, 0.9]], "liquid": liquid}
	
	_grips["disinfectant"] = {
		"r": Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3(0.0, -0.095, 0.07)),
		"pr_r": 0.021,
		"l": Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3(0.0, -0.20, -0.12)),
		"pr_l": 0.058,
	}
	return t


# ============================================================
#  АНОМАЛЬНЫЙ НЕЙТРАЛИЗАТОР
# ============================================================

func _build_neutralizer() -> Node3D:
	var t := Node3D.new()
	t.name = "Neutralizer"
	
	# Корпус и боковые панели
	_box(t, Vector3(0.075, 0.085, 0.30), Vector3(0.0, 0.0, -0.02), _m_white)
	_box(t, Vector3(0.004, 0.06, 0.20), Vector3(0.0395, 0.0, -0.02), _m_black)
	_box(t, Vector3(0.004, 0.06, 0.20), Vector3(-0.0395, 0.0, -0.02), _m_black)
	_box(t, Vector3(0.003, 0.012, 0.09), Vector3(0.0415, 0.02, -0.02), _g_cyan)
	_box(t, Vector3(0.003, 0.012, 0.09), Vector3(-0.0415, 0.02, -0.02), _g_cyan)
	
	# Батарея сзади со светящимся кольцом
	_cyl_z(t, 0.13, 0.27, 0.04, 0.04, _m_black)
	_torus_z(t, 0.04, 0.003, Vector3(0.0, 0.0, 0.20), _g_cyan)
	_sphere(t, 0.04, Vector3(0.0, 0.0, 0.27), _m_black, Vector3(1.0, 1.0, 0.5))
	
	# Пистолетная и передняя рукояти
	_cyl_y(t, -0.17, -0.04, 0.020, 0.022, _m_rubber, Vector2(0.0, 0.05))
	for i in 3:
		_torus_y(t, 0.0215, 0.0016, Vector3(0.0, -0.08 - 0.03 * float(i), 0.05), _m_rubber_dark)
	_cyl_y(t, -0.15, -0.04, 0.02, 0.02, _m_black, Vector2(0.0, -0.20))
	for i in 3:
		_torus_y(t, 0.0205, 0.0016, Vector3(0.0, -0.07 - 0.03 * float(i), -0.20), _m_rubber_dark)
	_box(t, Vector3(0.01, 0.04, 0.014), Vector3(0.0, -0.062, -0.004), _m_black, Vector3(15.0, 0.0, 0.0))
	
	# Ствол с катушками
	_cyl_z(t, -0.64, -0.17, 0.028, 0.028, _m_black)
	for i in 5:
		var cz := -0.26 - 0.08 * float(i)
		_torus_z(t, 0.047, 0.0045, Vector3(0.0, 0.0, cz), _m_white)
		_torus_z(t, 0.040, 0.0025, Vector3(0.0, 0.0, cz), _g_cyan)
	
	# Вращающиеся фиолетовые сегменты вокруг ствола
	var spin := Node3D.new()
	spin.name = "Spin"
	spin.position = Vector3(0.0, 0.0, -0.40)
	t.add_child(spin)
	for i in 3:
		var ang := TAU * float(i) / 3.0
		_box(spin, Vector3(0.02, 0.02, 0.05), Vector3(cos(ang) * 0.06, sin(ang) * 0.06, 0.0), _g_violet, Vector3(0.0, 0.0, rad_to_deg(ang)))
	
	# Излучатель
	_cyl_z(t, -0.70, -0.62, 0.06, 0.03, _m_white)
	_cyl_z(t, -0.7035, -0.70, 0.05, 0.05, _g_cyan)
	_sphere(t, 0.02, Vector3(0.0, 0.0, -0.645), _g_violet)
	
	# Купол с ядром на корпусе
	_torus_y(t, 0.032, 0.004, Vector3(0.0, 0.043, -0.02), _m_black)
	_sphere(t, 0.03, Vector3(0.0, 0.045, -0.02), _m_glass, Vector3(1.0, 0.7, 1.0))
	_sphere(t, 0.018, Vector3(0.0, 0.048, -0.02), _g_cyan)
	
	# Экран на верхней стороне
	_box(t, Vector3(0.05, 0.004, 0.07), Vector3(0.0, 0.044, 0.09), _m_black)
	_box(t, Vector3(0.04, 0.002, 0.05), Vector3(0.0, 0.0465, 0.09), _g_cyan)
	for i in 3:
		_box(t, Vector3(0.032, 0.0025, 0.004), Vector3(0.0, 0.0475, 0.075 + 0.015 * float(i)), _m_black)
	
	var sparks := _make_particles(Color(0.4, 0.95, 1.0, 0.9), 40, 1.6, 38.0, Vector3.ZERO, 0.008, 0.45)
	sparks.position = Vector3(0.0, 0.0, -0.72)
	t.add_child(sparks)
	_fx["anomalous_neutralizer"] = {
		"particles": sparks,
		"spin": spin,
		"glow": [[_g_cyan, 3.0], [_g_violet, 2.5]],
	}
	
	_grips["anomalous_neutralizer"] = {
		"r": Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3(0.0, -0.105, 0.05)),
		"pr_r": 0.022,
		"l": Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0.0, 0.0)), Vector3(0.0, -0.095, -0.20)),
		"pr_l": 0.02,
	}
	return t


