extends Node3D

## SCP-096:
##  DOCILE — сидит, idle-звук камеры
##  GETUP  — встаёт
##  PANIC  — дрожит
##  CHASE  — бежит, крик погони; закрытую дверь камеры выбивает

const FACE_VIEW_DOT := 0.88
const FACE_MAX_DIST := 4.5
const FACE_HEIGHT := 1.85
const PANIC_HOLD := 6.0
const CHASE_SPEED := 10.5
const CHASE_ACCEL := 28.0
const KILL_DISTANCE := 1.4
const DOOR_INTERACT_DIST := 2.8
const DOOR_BASH_DIST := 2.2
const CHAMBER_AUDIO_DIST := 9.0  # слышно у камеры 096

enum State { DOCILE, GETUP, PANIC, CHASING, KILLED }

var model: Node3D
var player: Node3D
var door: Node3D
var door_closed_yaw: float = 0.0
var door_open := false
var door_broken := false
var _state: int = State.DOCILE
var _panic_left: float = 0.0
var _chase_speed: float = 0.0
var _sfx_idle: AudioStreamPlayer3D
var _sfx_getup: AudioStreamPlayer3D
var _sfx_panic: AudioStreamPlayer3D
var _sfx_chase: AudioStreamPlayer3D
var _sfx_bash: AudioStreamPlayer3D
var _sfx_chase_2d: AudioStreamPlayer
var _ambient_allowed := true
var _door_prompt: Label3D
var _anim: AnimationPlayer
var _anims: Dictionary = {}
var _e_prev := false


func setup(target_model: Node3D, target_player: Node3D, containment_door: Node3D = null) -> void:
	model = target_model
	player = target_player
	door = containment_door
	if door:
		door_closed_yaw = door.rotation.y
		_build_door_prompt()
		_find_anim()
		_build_audio()
		_play("sit", true)
		_ambient_allowed = true
	# Остановка idle при завершении уборки комнаты
	var rm := get_parent()
	if rm and rm.has_signal("room_cleaned"):
		if not rm.room_cleaned.is_connected(_on_room_cleaned_stop_ambient):
			rm.room_cleaned.connect(_on_room_cleaned_stop_ambient)


func _find_anim() -> void:
	if model == null:
		return
	var players := model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_warning("SCP-096: AnimationPlayer не найден")
		return
	_anim = players[0] as AnimationPlayer
	for full in _anim.get_animation_list():
		var short := String(full).get_slice("|", String(full).get_slice_count("|") - 1).to_lower()
		_anims[short] = String(full)
		var a := _anim.get_animation(full)
		if short in ["sit", "idle", "walk", "panic", "running", "attackrun"]:
			a.loop_mode = Animation.LOOP_LINEAR
		else:
			a.loop_mode = Animation.LOOP_NONE
	print("SCP-096 анимации: ", _anims.keys())


func _play(short: String, force := false) -> void:
	if _anim == null or not _anims.has(short):
		return
	var full: String = _anims[short]
	if not force and _anim.current_animation == full:
		return
	_anim.play(full)


func _sfx_extra() -> float:
	if GameData.has_method("sfx_db"):
		return GameData.sfx_db()
	return 0.0


func _make_player3d(player_name: String, path: String, vol: float, loop: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = player_name
	p.max_distance = 80.0
	p.unit_size = 12.0
	p.attenuation_filter_cutoff_hz = 20500.0
	p.emission_angle_enabled = false
	var stream = load(path)
	if stream == null:
		push_warning("SCP-096: не загружен звук %s" % path)
	else:
		stream = stream.duplicate()
		if loop:
			if stream is AudioStreamWAV:
				(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			elif stream is AudioStreamMP3:
				(stream as AudioStreamMP3).loop = true
	p.stream = stream
	p.volume_db = vol + _sfx_extra()
	# Вешаем на модель, чтобы 3D-звук ехал вместе со скромником
	if model:
		model.add_child(p)
	else:
		add_child(p)
	return p


func _build_audio() -> void:
	_sfx_idle = _make_player3d("SfxIdle", "res://assets/audio/scp-096-skromnik-3.mp3", -4.0, true)
	_sfx_getup = _make_player3d("SfxGetup", "res://assets/audio/scp096_whimper.wav", 0.0, true)
	_sfx_panic = _make_player3d("SfxPanic", "res://assets/audio/scp096_rage.wav", 3.0, false)
	# 3D + 2D дубль: 2D гарантирует, что крик погони слышен
	_sfx_chase = _make_player3d("SfxChase", "res://assets/audio/scp-096-chasing.mp3", 8.0, true)
	_sfx_bash = _make_player3d("SfxBash", "res://assets/audio/door_bash.wav", 8.0, false)

	_sfx_chase_2d = AudioStreamPlayer.new()
	_sfx_chase_2d.name = "SfxChase2D"
	_sfx_chase_2d.bus = "Master"
	var chase_stream = load("res://assets/audio/scp-096-chasing.mp3")
	if chase_stream:
		chase_stream = chase_stream.duplicate()
		if chase_stream is AudioStreamMP3:
			(chase_stream as AudioStreamMP3).loop = true
		_sfx_chase_2d.stream = chase_stream
	_sfx_chase_2d.volume_db = 6.0 + _sfx_extra()
	add_child(_sfx_chase_2d)
	print("SCP-096 audio ready. chase_stream=", _sfx_chase.stream != null, " 2d=", _sfx_chase_2d.stream != null)


func _stop_all_sfx() -> void:
	for p in [_sfx_idle, _sfx_getup, _sfx_panic, _sfx_chase]:
		if p and p.playing:
			p.stop()
	if _sfx_chase_2d and _sfx_chase_2d.playing:
		_sfx_chase_2d.stop()


func _build_door_prompt() -> void:
	_door_prompt = Label3D.new()
	_door_prompt.name = "DoorPrompt"
	_door_prompt.text = "[E] Открыть дверь камеры"
	_door_prompt.font_size = 48
	_door_prompt.modulate = Color(0.9, 0.95, 1.0, 0.95)
	_door_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_door_prompt.position = Vector3(0.0, 1.6, 0.55)
	_door_prompt.visible = false
	door.add_child(_door_prompt)


func _physics_process(delta: float) -> void:
	if model == null or not is_instance_valid(model):
		return
	if player == null or not is_instance_valid(player):
		return

	_update_door_prompt()
	_try_door_interact()

	match _state:
		State.DOCILE:
			_update_chamber_ambient()
			if _is_face_viewed():
				_enter_getup()
		State.GETUP:
			_face_player_slowly(delta)
		State.PANIC:
			_face_player_slowly(delta)
			if _panic_left > 0.0:
				_panic_left -= delta
				if _panic_left <= 0.0:
					_enter_chase()
		State.CHASING:
			_chase(delta)
		State.KILLED:
			pass


func _on_room_cleaned_stop_ambient() -> void:
	_ambient_allowed = false
	if _sfx_idle and _sfx_idle.playing:
		_sfx_idle.stop()
	print("SCP-096: idle камеры выключен (комната очищена)")


## Звук камеры только рядом с containment, пока не увидели лицо и не закончили уборку
func _update_chamber_ambient() -> void:
	if _sfx_idle == null or _sfx_idle.stream == null:
		return
	if not _ambient_allowed or _state != State.DOCILE:
		if _sfx_idle.playing:
			_sfx_idle.stop()
		return
	var origin: Vector3
	if door and is_instance_valid(door):
		origin = door.global_position
	elif model and is_instance_valid(model):
		origin = model.global_position
	else:
		return
	var dist := player.global_position.distance_to(origin)
	if dist <= CHAMBER_AUDIO_DIST:
		if not _sfx_idle.playing:
			_sfx_idle.play()
		var t := 1.0 - clampf(dist / CHAMBER_AUDIO_DIST, 0.0, 1.0)
		_sfx_idle.volume_db = lerpf(-18.0, -2.0, t) + _sfx_extra()
	else:
		if _sfx_idle.playing:
			_sfx_idle.stop()


func _is_face_viewed() -> bool:
	var cam := player.get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return false
	var face_pos := model.global_position + Vector3(0.0, FACE_HEIGHT, 0.0)
	var to_face := face_pos - cam.global_position
	var dist := to_face.length()
	if dist > FACE_MAX_DIST or dist < 0.05:
		return false
	var forward := -cam.global_transform.basis.z.normalized()
	if forward.dot(to_face / dist) < FACE_VIEW_DOT:
		return false
	var space := get_world_3d().direct_space_state
	var excluded: Array[RID] = []
	if player is CollisionObject3D:
		excluded.append((player as CollisionObject3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(cam.global_position, face_pos, 1, excluded)
	var hit := space.intersect_ray(query)
	if not hit.is_empty() and hit["position"].distance_to(cam.global_position) < dist - 0.25:
		return false
	return true


func _enter_getup() -> void:
	_state = State.GETUP
	_stop_all_sfx()
	if _sfx_getup and _sfx_getup.stream:
		_sfx_getup.play()
	if _anims.has("getup"):
		_play("getup", true)
	else:
		_enter_panic()
		return
	if _anim and not _anim.animation_finished.is_connected(_on_anim_finished):
		_anim.animation_finished.connect(_on_anim_finished)
	print("SCP-096: GETUP")


func _enter_panic() -> void:
	_state = State.PANIC
	_panic_left = 0.0
	if _sfx_getup:
		_sfx_getup.stop()
	if _sfx_panic and _sfx_panic.stream:
		_sfx_panic.play()
	if _anims.has("panicstart"):
		_play("panicstart", true)
	elif _anims.has("panic"):
		_play("panic", true)
		_panic_left = PANIC_HOLD
	else:
		_enter_chase()
	print("SCP-096: PANIC")


func _enter_chase() -> void:
	_state = State.CHASING
	_chase_speed = 0.0
	if _sfx_getup:
		_sfx_getup.stop()
	if _sfx_panic:
		_sfx_panic.stop()
	if _sfx_idle:
		_sfx_idle.stop()
	if _sfx_chase and _sfx_chase.stream:
		_sfx_chase.play()
	if _sfx_chase_2d and _sfx_chase_2d.stream:
		_sfx_chase_2d.play()
		print("SCP-096: CHASE SCREAM PLAYING")
	if _anims.has("attackrunstart"):
		_play("attackrunstart", true)
	elif _anims.has("attackrun"):
		_play("attackrun", true)
	elif _anims.has("running"):
		_play("running", true)
	print("SCP-096: CHASE")


func _on_anim_finished(anim_name: StringName) -> void:
	var short := String(anim_name).get_slice("|", String(anim_name).get_slice_count("|") - 1).to_lower()
	match _state:
		State.GETUP:
			if short == "getup":
				_enter_panic()
		State.PANIC:
			if short == "panicstart":
				_play("panic", true)
				_panic_left = PANIC_HOLD
		State.CHASING:
			if short == "attackrunstart":
				if _anims.has("attackrun"):
					_play("attackrun", true)
				elif _anims.has("running"):
					_play("running", true)


func _chase(delta: float) -> void:
	if _anim and not _anim.is_playing():
		if _anims.has("attackrun"):
			_play("attackrun", true)
		elif _anims.has("running"):
			_play("running", true)
	if _sfx_chase and _sfx_chase.stream and not _sfx_chase.playing:
		_sfx_chase.play()
	if _sfx_chase_2d and _sfx_chase_2d.stream and not _sfx_chase_2d.playing:
		_sfx_chase_2d.play()

	# Выбивает закрытую дверь камеры
	_try_bash_door()

	var to_player: Vector3 = player.global_position - model.global_position
	to_player.y = 0.0
	var dist := to_player.length()
	if dist > 0.01:
		_chase_speed = minf(_chase_speed + CHASE_ACCEL * delta, CHASE_SPEED)
		var dir := to_player / dist
		model.global_position += dir * minf(dist, _chase_speed * delta)
		var target_yaw := atan2(dir.x, dir.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, clampf(16.0 * delta, 0.0, 1.0))

	if dist <= KILL_DISTANCE:
		_kill_player()


## Если дверь ещё закрыта — выбивает её на бегу
func _try_bash_door() -> void:
	if door == null or door_broken:
		return
	if door_open:
		return
	var dist := model.global_position.distance_to(door.global_position)
	if dist > DOOR_BASH_DIST:
		return
	_bash_door()


func _bash_door() -> void:
	door_broken = true
	door_open = true
	if _sfx_bash and _sfx_bash.stream:
		# Звук удара у двери (на модели / в мире)
		if model:
			_sfx_bash.global_position = door.global_position
		_sfx_bash.play()

	# Выбивает: дверь падает на пол и отлетает вперёд
	for child in door.get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = true
	if _door_prompt:
		_door_prompt.visible = false

	var start_pos := door.position
	var start_rot := door.rotation
	# Вперёд от камеры (дверь спереди — +Z локально) + вниз
	var fly := Vector3(0.4, -1.35, 1.6)
	var end_pos := start_pos + fly
	# Лежит на боку / на полу
	var end_rot := Vector3(deg_to_rad(88.0), start_rot.y + deg_to_rad(-25.0), deg_to_rad(12.0))

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(door, "position", end_pos, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(door, "rotation", end_rot, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	print("SCP-096: дверь выбита и упала на пол")


func _kill_player() -> void:
	if _state == State.KILLED:
		return
	_state = State.KILLED
	_stop_all_sfx()
	_play("idle")
	if player.has_method("die_by_scp096"):
		player.call("die_by_scp096")
	elif player.has_method("die_by_scp173"):
		player.call("die_by_scp173")


func _face_player_slowly(delta: float) -> void:
	var to_player: Vector3 = player.global_position - model.global_position
	to_player.y = 0.0
	if to_player.length_squared() < 0.001:
		return
	var dir := to_player.normalized()
	var target_yaw := atan2(dir.x, dir.z)
	model.rotation.y = lerp_angle(model.rotation.y, target_yaw, clampf(2.5 * delta, 0.0, 1.0))


func _update_door_prompt() -> void:
	if _door_prompt == null or door == null or door_broken:
		if _door_prompt:
			_door_prompt.visible = false
		return
	var dist := player.global_position.distance_to(door.global_position)
	_door_prompt.visible = dist <= DOOR_INTERACT_DIST
	if _door_prompt.visible:
		_door_prompt.text = ("[E] Закрыть дверь" if door_open else "[E] Открыть дверь камеры")


func _try_door_interact() -> void:
	if door == null or door_broken:
		return
	var pressed := Input.is_action_just_pressed("interact")
	var e_now := Input.is_physical_key_pressed(KEY_E)
	var e_edge := e_now and not _e_prev
	_e_prev = e_now
	if not pressed and not e_edge:
		return
	if player.global_position.distance_to(door.global_position) > DOOR_INTERACT_DIST:
		return
	_toggle_door()


func _toggle_door() -> void:
	door_open = not door_open
	var target_yaw := door_closed_yaw + (deg_to_rad(-95.0) if door_open else 0.0)
	var tw := create_tween()
	tw.tween_property(door, "rotation:y", target_yaw, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for child in door.get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = door_open