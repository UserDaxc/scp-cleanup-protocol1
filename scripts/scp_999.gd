extends CharacterBody3D
## Безобидный автономный SCP-999: перемещается по комнате и слегка покачивается.

@export var move_speed: float = 1.25
@export var roam_radius: float = 6.5
@export var pause_min: float = 1.0
@export var pause_max: float = 3.5
@export var floor_y: float = 0.82

@onready var visual: Node3D = $Visual
@onready var navigation_timer: Timer = $NavigationTimer

var target_position: Vector3
var is_paused := false
var pause_left := 0.0
var wobble_time := 0.0
var base_scale := Vector3.ONE

func _ready() -> void:
	randomize()
	base_scale = visual.scale
	global_position.y = floor_y
	_choose_destination()

func _physics_process(delta: float) -> void:
	wobble_time += delta
	if is_paused:
		pause_left = max(0.0, pause_left - delta)
		_animate_blob(delta, false)
		if pause_left <= 0.0:
			is_paused = false
			_choose_destination()
		return

	var flat_target := Vector3(target_position.x, global_position.y, target_position.z)
	var direction := flat_target - global_position
	direction.y = 0.0

	if direction.length() < 0.35:
		is_paused = true
		pause_left = randf_range(pause_min, pause_max)
		_animate_blob(delta, false)
		return

	direction = direction.normalized()
	velocity.x = direction.x * move_speed
	velocity.z = direction.z * move_speed
	velocity.y = 0.0
	move_and_slide()

	var look_target := global_position + direction
	visual.look_at(look_target, Vector3.UP)
	_animate_blob(delta, true)

func _choose_destination() -> void:
	var angle := randf() * TAU
	var distance := randf_range(2.0, roam_radius)
	target_position = Vector3(cos(angle) * distance, floor_y, sin(angle) * distance)

func _animate_blob(delta: float, moving: bool) -> void:
	var pulse := sin(wobble_time * (7.0 if moving else 2.4))
	var amount := 0.045 if moving else 0.018
	visual.scale = base_scale * Vector3(1.0 + pulse * amount, 1.0 - pulse * amount * 0.7, 1.0 + pulse * amount)
	# Добавляем легкуюVertical oscillation для реалистичности
	visual.position.y = 0.82 + (absf(pulse) * 0.07 if moving else absf(pulse) * 0.025)