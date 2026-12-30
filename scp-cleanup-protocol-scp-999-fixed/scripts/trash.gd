extends RigidBody3D

## Объект мусора / отходов

@export var trash_type: String = "organic"
@export var base_health: float = 100.0
@export var reward: int = 5

var current_health: float
var is_cleaned: bool = false
var _base_scale: float = 1.0

@onready var model: Node3D = get_node_or_null("Model")

signal cleaned(trash_ref)

func _ready() -> void:
	current_health = base_health
	add_to_group("trash")
	
	# Случайный небольшой поворот и масштаб.
	# Масштабируем только модель: RigidBody3D масштабировать нельзя.
	rotation.y = randf() * TAU
	_base_scale = randf_range(0.85, 1.25)
	if model:
		model.scale = Vector3.ONE * _base_scale
	
	_ensure_collider()

## Без коллайдера луч игрока не может «увидеть» мусор.
## В сцене CollisionShape3D существовали, но без формы — исправляем здесь.
func _ensure_collider() -> void:
	for child in get_children():
		if child is CollisionShape3D:
			if child.shape == null:
				remove_child(child)
				child.queue_free()
			else:
				return
	
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.35, 0.7) * _base_scale
	shape_node.shape = box
	shape_node.position.y = 0.175 * _base_scale
	add_child(shape_node)

func clean(efficiency: float = 1.0) -> void:
	if is_cleaned:
		return
	
	current_health -= 45.0 * efficiency
	
	# Мусор заметно уменьшается с каждым проходом инструмента
	if model and current_health > 0.0:
		var ratio := clampf(current_health / base_health, 0.0, 1.0)
		var target_scale := Vector3.ONE * _base_scale * lerpf(0.35, 1.0, ratio)
		create_tween().tween_property(model, "scale", target_scale, 0.25)
	
	if current_health <= 0:
		_finish_cleaning()

func _finish_cleaning() -> void:
	is_cleaned = true
	# Больше не цель для луча игрока
	remove_from_group("trash")
	collision_layer = 0
	cleaned.emit(self)
	
	GameData.add_currency(reward)
	GameData.add_experience(max(1, reward / 2))
	_spawn_dust_puff()
	
	var tween = create_tween()
	if model:
		tween.tween_property(model, "scale", Vector3.ZERO, 0.35)
	else:
		tween.tween_interval(0.35)
	tween.tween_callback(queue_free)

## Облачко пыли в момент, когда мусор убран
func _spawn_dust_puff() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var puff := GPUParticles3D.new()
	puff.one_shot = true
	puff.amount = 24
	puff.lifetime = 1.2
	puff.explosiveness = 0.95
	puff.local_coords = false
	puff.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 4, 6))

	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 70.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0.0, -0.15, 0.0)
	pm.damping_min = 0.8
	pm.damping_max = 1.4
	pm.scale_min = 0.6
	pm.scale_max = 1.8
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	puff.process_material = pm

	var dot_grad := Gradient.new()
	dot_grad.offsets = PackedFloat32Array([0.0, 1.0])
	dot_grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var dot := GradientTexture2D.new()
	dot.gradient = dot_grad
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.width = 64
	dot.height = 64

	var quad := QuadMesh.new()
	quad.size = Vector2(0.24, 0.24)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = dot
	mat.albedo_color = Color(0.78, 0.74, 0.66, 0.4)
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	puff.draw_pass_1 = quad

	scene.add_child(puff)
	puff.global_position = global_position + Vector3(0.0, 0.2, 0.0)
	puff.emitting = true
	get_tree().create_timer(2.5).timeout.connect(puff.queue_free)
