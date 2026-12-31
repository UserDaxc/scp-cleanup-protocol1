extends Node

## Мерцание потолочной лампы: время от времени свет «проседает» на доли секунды.

var light: Light3D
var material: StandardMaterial3D
var base_energy: float = 1.0
var base_emission: float = 2.0
var amount: float = 0.5  # 0..1 — как часто лампа моргает
var flicker_pattern: int = 0  # 0 = случайное, 1 = регулярное, 2 = хаотичное

var _dim_left: float = 0.0
var _dim_level: float = 1.0
var _last_flicker := 0.0

func _process(delta: float) -> void:
	if light == null or not is_instance_valid(light):
		return
	
	# Выбор паттерна моргания
	var pattern := flicker_pattern
	if pattern == 0:
		# Случайное моргание (как раньше)
		if _dim_left > 0.0:
			_dim_left -= delta
			if _dim_left <= 0.0:
				_dim_level = 1.0
		elif randf() < amount * delta * 0.7:
			_dim_left = randf_range(0.04, 0.25)
			_dim_level = randf_range(0.0, 0.35)
	elif pattern == 1:
		# Регулярное моргание с периодичностью
		if _dim_left > 0.0:
			_dim_left -= delta
			if _dim_left <= 0.0:
				_dim_level = 1.0
		elif randf() < (amount * 0.5) * delta:
			_dim_left = 0.1
			_dim_level = 0.1
	elif pattern == 2:
		# Хаотичное с несколькими краткими просадками
		if _dim_left > 0.0:
			_dim_left -= delta
			if _dim_left <= 0.0:
				_dim_level = 1.0
		elif randf() < (amount * 1.2) * delta and _last_flicker < 0.1:
			_dim_left = randf_range(0.02, 0.15)
			_dim_level = randf_range(0.05, 0.2)
			_last_flicker = randf_range(0.3, 0.8)
		if _last_flicker > 0.0:
			_last_flicker -= delta
	
	light.light_energy = base_energy * _dim_level
	if material:
		material.emission_energy_multiplier = base_emission * _dim_level
