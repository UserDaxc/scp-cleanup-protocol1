extends Node3D

## Поведение SCP-173 (каноничное):
## пока игрок смотрит на него — объект абсолютно неподвижен (статуя);
## стоит отвести взгляд или потерять видимость — рывком мчится к игроку;
## при контакте без визуального контроля переламывает игроку шею.

const DASH_SPEED := 11.0          # м/с — очень быстрый рывок
const ACCEL := 45.0               # мгновенный разгон из состояния статуи
const WATCH_DOT := 0.866          # косинус ~30°: достаточно смотреть в сторону объекта
const MAX_SIGHT_DISTANCE := 24.0
const KILL_DISTANCE := 1.25       # вплотную к игроку
const EYE_HEIGHT := 1.45          # точка «взгляда» статуи для проверки линии видимости

var model: Node3D
var player: Node3D
var _dead := false
var _dash_speed := 0.0
var _dash_sound: AudioStreamPlayer
var _dashing := false


func setup(target_model: Node3D, target_player: Node3D) -> void:
	model = target_model
	player = target_player

	var stream := load("res://assets/audio/scp173_dash.wav")
	if stream:
		_dash_sound = AudioStreamPlayer.new()
		_dash_sound.name = "DashSound"
		_dash_sound.stream = stream
		add_child(_dash_sound)


func _physics_process(delta: float) -> void:
	if _dead or model == null or not is_instance_valid(model):
		return
	if player == null or not is_instance_valid(player):
		return

	if _is_watched():
		# Под прямым взглядом SCP-173 замирает и сбрасывает разгон
		_dash_speed = 0.0
		_dashing = false
		return

	var to_player: Vector3 = player.global_position - model.global_position
	to_player.y = 0.0
	var dist := to_player.length()

	if dist > 0.01:
		_dash_speed = minf(_dash_speed + ACCEL * delta, DASH_SPEED)
		var dir := to_player / dist
		model.global_position += dir * minf(dist, _dash_speed * delta)
		# Статуя разворачивается лицом к игроку: стоит обернуться —_face уже на виду
		var target_yaw := atan2(dir.x, dir.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, clampf(12.0 * delta, 0.0, 1.0))
		if not _dashing:
			_dashing = true
			if _dash_sound:
				_dash_sound.pitch_scale = randf_range(0.92, 1.08)
				_dash_sound.play()

	if dist <= KILL_DISTANCE:
		_dead = true
		if player.has_method("die_by_scp173"):
			player.call("die_by_scp173")


## Игрок «смотрит», если объект в центре его поля зрения и между ними нет стены
func _is_watched() -> bool:
	var cam := player.get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return false
	var eye := cam.global_position
	var aim_point := model.global_position + Vector3(0.0, EYE_HEIGHT, 0.0)
	var to_target := aim_point - eye
	var dist := to_target.length()
	if dist > MAX_SIGHT_DISTANCE or dist < 0.001:
		return false

	var forward: Vector3 = -cam.global_transform.basis.z.normalized()
	if forward.dot(to_target / dist) < WATCH_DOT:
		return false

	# Стены rooms находятся на слое 1; проверяем, что взгляд не проходит сквозь них
	var space := get_world_3d().direct_space_state
	var excluded: Array[RID] = []
	if player is CollisionObject3D:
		excluded.append((player as CollisionObject3D).get_rid())
	var query := PhysicsRayQueryParameters3D.create(eye, aim_point, 1, excluded)
	var hit := space.intersect_ray(query)
	if not hit.is_empty() and hit["position"].distance_to(eye) < dist - 0.35:
		return false
	return true