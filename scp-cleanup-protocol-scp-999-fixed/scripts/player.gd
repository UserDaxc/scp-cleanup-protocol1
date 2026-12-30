extends CharacterBody3D

## Игрок-уборщик

const ToolViewModel = preload("res://scripts/tool_viewmodel.gd")
const CleaningAudio = preload("res://scripts/cleaning_audio.gd")

const SPEED := 5.0
const ACCEL := 30.0
const FRICTION := 38.0
const AIR_CONTROL := 0.35
const JUMP_VELOCITY := 4.5
const MOUSE_SENSITIVITY := 0.002

## Фонарик (клавиша F)
const FLASHLIGHT_ENERGY := 6.0
const FLASHLIGHT_OFFSET := Vector3(0.16, -0.14, -0.30)  # относительно камеры
const FLASHLIGHT_FOLLOW := 16.0                          # чем больше, тем жёстче «привязка» к взгляду

## Порядок инструментов на клавишах 1–4 и на колесе мыши
const TOOL_ORDER := ["mop", "vacuum", "disinfectant", "anomalous_neutralizer"]

@onready var camera: Camera3D = $Camera3D
@onready var ray_cast: RayCast3D = $Camera3D/RayCast3D
@onready var clean_area: Area3D = $CleanArea
@onready var animation_player: AnimationPlayer = $AnimationPlayer

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var is_cleaning: bool = false
var current_target: Node3D = null
var view_model: Node3D
var cleaning_audio: Node

var flashlight_on: bool = true
var flashlight: SpotLight3D = null
var _flashlight_tween: Tween
var _dead := false
var _cleaning_token := 0


func _ready() -> void:
	_dead = false
	_cleaning_token = 0
	add_to_group("player")

	# Явная маска коллизий: слой пола/стен = 1
	collision_mask = 1
	up_direction = Vector3.UP
	floor_stop_on_slope = true
	floor_max_angle = deg_to_rad(50.0)
	safe_margin = 0.08

	_ensure_input_actions()

	# Захват мыши несколько раз — после смены сцены из UI окно может ещё не иметь фокус
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	call_deferred("_apply_mouse_mode")
	# Через 2 кадра ещё раз
	var t := get_tree().create_timer(0.05)
	t.timeout.connect(_apply_mouse_mode)

	if ray_cast:
		ray_cast.enabled = true

	var body_mesh := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if body_mesh:
		body_mesh.visible = false
		body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	cleaning_audio = CleaningAudio.new()
	cleaning_audio.name = "CleaningAudio"
	add_child(cleaning_audio)

	# ViewModel — дочерний узел камеры (FPS руки + инструмент)
	view_model = ToolViewModel.new()
	view_model.name = "ViewModel"
	# Чуть ближе к камере и крупнее, чтобы точно было видно
	view_model.position = Vector3(0.0, 0.0, 0.0)
	view_model.scale = Vector3(1.15, 1.15, 1.15)
	camera.add_child(view_model)
	camera.near = 0.05
	call_deferred("_set_initial_tool")
	print("Player: ViewModel добавлен к камере")
	if not GameData.tool_changed.is_connected(_on_tool_changed):
		GameData.tool_changed.connect(_on_tool_changed)

	_build_flashlight()
	_build_debug_hud()


func _apply_mouse_mode() -> void:
	if _dead or not is_inside_tree():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_debug_hud() -> void:
	# Временная отладка ввода: видно, доходят ли клавиши
	var layer := CanvasLayer.new()
	layer.name = "InputDebugLayer"
	layer.layer = 99
	add_child(layer)
	var label := Label.new()
	label.name = "InputDebug"
	label.position = Vector2(20, 160)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4, 1.0))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(label)
	set_meta("_debug_label", label)


## На случай если действия не успели прописаться в project.godot
func _ensure_input_actions() -> void:
	_ensure_key_action(&"jump", KEY_SPACE)
	_ensure_key_action(&"flashlight", KEY_F)
	_ensure_key_action(&"move_forward", KEY_W)
	_ensure_key_action(&"move_back", KEY_S)
	_ensure_key_action(&"move_left", KEY_A)
	_ensure_key_action(&"move_right", KEY_D)
	_ensure_key_action(&"interact", KEY_E)
	if not InputMap.has_action(&"clean"):
		InputMap.add_action(&"clean")
	var has_lmb := false
	for ev in InputMap.action_get_events(&"clean"):
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			has_lmb = true
		elif ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_SPACE:
			InputMap.action_erase_event(&"clean", ev)
	if not has_lmb:
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event(&"clean", mb)


func _ensure_key_action(action: StringName, keycode: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == keycode:
			return
	var new_ev := InputEventKey.new()
	new_ev.physical_keycode = keycode
	InputMap.action_add_event(action, new_ev)


func _on_tool_changed(tool_id: String) -> void:
	if view_model:
		view_model.set_tool(tool_id)
	if is_cleaning and cleaning_audio:
		cleaning_audio.stop_clean()


func _set_initial_tool() -> void:
	if view_model:
		view_model.set_tool(GameData.current_tool, false)


# ============================================================
#  Фонарик
# ============================================================

func _build_flashlight() -> void:
	flashlight = SpotLight3D.new()
	flashlight.name = "Flashlight"
	# top_level — чтобы луч плавно догонял взгляд, а не был жёстко приклеен к камере
	flashlight.top_level = true
	flashlight.light_color = Color(1.0, 0.94, 0.82)
	flashlight.light_energy = FLASHLIGHT_ENERGY
	flashlight.light_volumetric_fog_energy = 1.6
	flashlight.spot_range = 24.0
	flashlight.spot_angle = 27.0
	flashlight.spot_angle_attenuation = 0.75
	flashlight.shadow_enabled = true
	flashlight.shadow_bias = 0.03
	flashlight.shadow_blur = 1.6
	flashlight.visible = flashlight_on
	add_child(flashlight)
	_update_flashlight(1.0)


func _update_flashlight(weight: float) -> void:
	if flashlight == null or not flashlight.visible:
		return
	flashlight.global_position = camera.global_transform * FLASHLIGHT_OFFSET
	var current := Quaternion(flashlight.global_transform.basis.orthonormalized())
	var target := Quaternion(camera.global_transform.basis.orthonormalized())
	flashlight.global_transform.basis = Basis(current.slerp(target, clampf(weight, 0.0, 1.0)))


func toggle_flashlight() -> void:
	flashlight_on = not flashlight_on
	if flashlight == null:
		return
	if _flashlight_tween:
		_flashlight_tween.kill()
	flashlight.visible = flashlight_on
	if flashlight_on:
		_update_flashlight(1.0)
		# Короткое «моргание» при включении
		flashlight.light_energy = 0.0
		_flashlight_tween = create_tween()
		_flashlight_tween.tween_property(flashlight, "light_energy", FLASHLIGHT_ENERGY * 0.4, 0.04)
		_flashlight_tween.tween_property(flashlight, "light_energy", 0.0, 0.04)
		_flashlight_tween.tween_property(flashlight, "light_energy", FLASHLIGHT_ENERGY, 0.10)


# ============================================================
#  Ввод
# ============================================================

## _input (не _unhandled_input): движение мыши и клики должны доходить
## даже если HUD/Label перехватили событие как GUI.
## Ввод: _input ловит события раньше GUI
func _input(event: InputEvent) -> void:
	if _dead:
		return

	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle_tool(-1)
			get_viewport().set_input_as_handled()
			return
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle_tool(1)
			get_viewport().set_input_as_handled()
			return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		camera.rotate_x(-event.relative.y * MOUSE_SENSITIVITY)
		camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-80), deg_to_rad(80))
		if view_model:
			view_model.add_look(event.relative)
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("flashlight"):
		toggle_flashlight()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var index := int(event.physical_keycode) - int(KEY_1)
		if index >= 0 and index < TOOL_ORDER.size():
			GameData.select_tool(TOOL_ORDER[index])
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("ui_cancel"):
		_return_to_menu()
		get_viewport().set_input_as_handled()


## Переключает на следующий (или предыдущий) купленный инструмент
func _cycle_tool(direction: int) -> void:
	var start_idx := TOOL_ORDER.find(GameData.current_tool)
	for step in range(1, TOOL_ORDER.size() + 1):
		var idx := posmod(start_idx + direction * step, TOOL_ORDER.size())
		var tool_id: String = TOOL_ORDER[idx]
		if GameData.get_tool_data(tool_id).get("level", 0) > 0:
			GameData.select_tool(tool_id)
			return


# ============================================================
#  Движение
# ============================================================

func _physics_process(delta: float) -> void:
	if _dead:
		return

	if not is_on_floor():
		velocity.y -= gravity * delta

	# Прыжок (Пробел)
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	# WASD — сначала InputMap, потом жёсткий fallback по физическим клавишам
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input_dir.length_squared() < 0.0001:
		input_dir = Vector2.ZERO
		if Input.is_physical_key_pressed(KEY_W):
			input_dir.y -= 1.0
		if Input.is_physical_key_pressed(KEY_S):
			input_dir.y += 1.0
		if Input.is_physical_key_pressed(KEY_A):
			input_dir.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D):
			input_dir.x += 1.0
		if input_dir.length_squared() > 0.0001:
			input_dir = input_dir.normalized()

	var direction := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y))
	direction.y = 0.0
	if direction.length_squared() > 0.0001:
		direction = direction.normalized()
	else:
		direction = Vector3.ZERO

	var target := direction * SPEED
	var rate := ACCEL if direction != Vector3.ZERO else FRICTION
	if not is_on_floor():
		rate *= AIR_CONTROL
	velocity.x = move_toward(velocity.x, target.x, rate * delta)
	velocity.z = move_toward(velocity.z, target.z, rate * delta)

	move_and_slide()

	if view_model:
		view_model.update_motion(Vector2(velocity.x, velocity.z).length())

	_check_clean_target()
	_update_debug_hud(input_dir)


func _update_debug_hud(input_dir: Vector2) -> void:
	if not has_meta("_debug_label"):
		return
	var label: Label = get_meta("_debug_label")
	if label == null or not is_instance_valid(label):
		return
	var keys := []
	if Input.is_physical_key_pressed(KEY_W): keys.append("W")
	if Input.is_physical_key_pressed(KEY_A): keys.append("A")
	if Input.is_physical_key_pressed(KEY_S): keys.append("S")
	if Input.is_physical_key_pressed(KEY_D): keys.append("D")
	if Input.is_physical_key_pressed(KEY_SPACE): keys.append("SPACE")
	var mode := "CAPTURED" if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else "VISIBLE"
	label.text = "DEBUG keys:[%s] dir:%s vel:%.1f mode:%s floor:%s" % [
		",".join(keys),
		str(input_dir),
		Vector2(velocity.x, velocity.z).length(),
		mode,
		str(is_on_floor()),
	]


func _check_clean_target() -> void:
	if ray_cast and ray_cast.is_colliding():
		var collider = ray_cast.get_collider()
		if collider and collider.is_in_group("trash"):
			current_target = collider
			return
	current_target = null


func _process(delta: float) -> void:
	if _dead:
		return
	_update_flashlight(delta * FLASHLIGHT_FOLLOW)

	if Input.is_action_pressed("clean") and not is_cleaning:
		if current_target:
			start_cleaning(current_target)
		else:
			# Держим звук инструмента, пока зажата кнопка (критично для пылесоса)
			if view_model and not view_model.is_swinging():
				view_model.play_idle_swing()
			if cleaning_audio:
				cleaning_audio.start_clean(GameData.current_tool, 1.2)
	elif cleaning_audio and not Input.is_action_pressed("clean") and not is_cleaning:
		cleaning_audio.stop_clean()


func start_cleaning(trash: Node3D) -> void:
	if is_cleaning or _dead:
		return

	var tool_id = GameData.current_tool
	var is_mop = tool_id == "mop"

	if is_mop and current_target != trash:
		if view_model:
			view_model.play_idle_swing()
		return

	is_cleaning = true
	var token := _cleaning_token + 1
	_cleaning_token = token
	var tool_data = GameData.get_tool_data(GameData.current_tool)
	var clean_time = 1.5 / tool_data.get("speed", 1.0)

	if view_model:
		view_model.play_clean(clean_time)
	if cleaning_audio:
		cleaning_audio.start_clean(tool_id, clean_time)

	if animation_player and animation_player.has_animation("clean"):
		animation_player.play("clean")

	await get_tree().create_timer(clean_time).timeout
	if _dead or _cleaning_token != token or not is_instance_valid(self):
		return

	if is_instance_valid(trash) and trash.has_method("clean"):
		trash.clean(tool_data.get("efficiency", 1.0))

	is_cleaning = false
	if cleaning_audio:
		cleaning_audio.stop_clean()


# ============================================================
#  Гибель от SCP-173
# ============================================================

func die_by_scp173() -> void:
	if _dead:
		return
	_dead = true
	_cleaning_token += 1
	is_cleaning = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Треск перелома и обрыв звука уборки
	if cleaning_audio:
		cleaning_audio.play_neck_snap()

	# Резкий запрокид головы (перелом шеи)
	var neck_tween := create_tween()
	neck_tween.tween_property(camera, "rotation:x", deg_to_rad(-38.0), 0.22)
	neck_tween.parallel().tween_property(camera, "rotation:z", deg_to_rad(18.0), 0.28)

	var layer := CanvasLayer.new()
	layer.name = "DeathLayer"
	layer.layer = 100
	add_child(layer)

	var red_bg := ColorRect.new()
	red_bg.name = "RedBackdrop"
	red_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	red_bg.color = Color(0.28, 0.0, 0.0, 1.0)
	red_bg.modulate.a = 0.0
	red_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(red_bg)

	var flash := ColorRect.new()
	flash.name = "RedFlash"
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color(1.0, 0.05, 0.05, 1.0)
	flash.modulate.a = 0.0
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(flash)

	var title := Label.new()
	title.name = "DeathTitle"
	title.text = "ВЫ ПОГИБЛИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 110)
	title.add_theme_color_override("font_color", Color(1.0, 0.12, 0.12, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 1.0))
	title.add_theme_constant_override("outline_size", 6)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.offset_top = -80.0
	title.offset_bottom = 60.0
	title.modulate.a = 0.0
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(title)

	var subtitle := Label.new()
	subtitle.name = "DeathSubtitle"
	subtitle.text = "SCP-173 переломил вашу шею: на него нельзя отводить взгляд ни на секунду"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 28)
	subtitle.add_theme_color_override("font_color", Color(1.0, 0.86, 0.86, 1.0))
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	subtitle.offset_top = 40.0
	subtitle.offset_bottom = 130.0
	subtitle.modulate.a = 0.0
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(subtitle)

	var black := ColorRect.new()
	black.name = "BlackFade"
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0, 0, 0, 1)
	black.modulate.a = 0.0
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)

	var tween := create_tween()
	tween.tween_property(flash, "modulate:a", 0.55, 0.06)
	tween.parallel().tween_property(red_bg, "modulate:a", 0.78, 0.35)
	tween.parallel().tween_property(title, "modulate:a", 1.0, 0.35)
	tween.parallel().tween_property(subtitle, "modulate:a", 1.0, 0.45)
	tween.tween_property(flash, "modulate:a", 0.0, 0.35)
	tween.tween_interval(2.0)
	tween.tween_property(black, "modulate:a", 1.0, 0.55)
	tween.tween_callback(_go_to_menu_after_death)


func _go_to_menu_after_death() -> void:
	GameData.set_meta("death_fact_kind", "scp_173")
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func die_by_scp096() -> void:
	if _dead:
		return
	_dead = true
	_cleaning_token += 1
	is_cleaning = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if cleaning_audio:
		cleaning_audio.stop_all()

	var layer := CanvasLayer.new()
	layer.name = "DeathLayer096"
	layer.layer = 100
	add_child(layer)

	var red_bg := ColorRect.new()
	red_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	red_bg.color = Color(0.15, 0.0, 0.02, 1.0)
	red_bg.modulate.a = 0.0
	red_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(red_bg)

	var title := Label.new()
	title.text = "ВЫ ПОГИБЛИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 110)
	title.add_theme_color_override("font_color", Color(1.0, 0.12, 0.12, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	title.add_theme_constant_override("outline_size", 6)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.offset_top = -80.0
	title.modulate.a = 0.0
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "SCP-096 догнал вас: взгляд на его лицо запускает погоню, которую нельзя остановить"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 26)
	subtitle.add_theme_color_override("font_color", Color(1.0, 0.85, 0.85, 1.0))
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	subtitle.offset_top = 50.0
	subtitle.modulate.a = 0.0
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(subtitle)

	var black := ColorRect.new()
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.color = Color(0, 0, 0, 1)
	black.modulate.a = 0.0
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)

	var tween := create_tween()
	tween.tween_property(red_bg, "modulate:a", 0.85, 0.35)
	tween.parallel().tween_property(title, "modulate:a", 1.0, 0.35)
	tween.parallel().tween_property(subtitle, "modulate:a", 1.0, 0.45)
	tween.tween_interval(2.2)
	tween.tween_property(black, "modulate:a", 1.0, 0.55)
	tween.tween_callback(func():
		GameData.set_meta("death_fact_kind", "scp_096")
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)


# ============================================================
#  Выход в главное меню по ESC
# ============================================================

var _leaving_to_menu := false

func _return_to_menu() -> void:
	if _leaving_to_menu:
		return
	_leaving_to_menu = true
	_cleaning_token += 1
	is_cleaning = false
	if cleaning_audio:
		cleaning_audio.stop_all()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var layer := CanvasLayer.new()
	layer.name = "MenuFadeLayer"
	layer.layer = 100
	add_child(layer)
	var fade := ColorRect.new()
	fade.name = "MenuFade"
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0, 0, 0, 1)
	fade.modulate.a = 0.0
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)

	var tween := create_tween()
	tween.tween_property(fade, "modulate:a", 1.0, 0.4)
	tween.tween_callback(_go_to_menu)

func _go_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
