extends Node

## Глобальные данные игры: прогресс, инструменты, валюта, открытые комнаты

signal currency_changed(new_amount: int)
signal tool_upgraded(tool_id: String, new_level: int)
signal room_unlocked(room_id: String)
signal tool_changed(tool_id: String)
signal tool_selection_failed(tool_id: String)

# Валюта и опыт
var currency: int = 0
var experience: int = 0
var player_level: int = 1

# Инструменты
var tools: Dictionary = {
	"mop": {
		"name": "Швабра",
		"level": 1,
		"speed": 1.0,
		"radius": 1.2,
		"efficiency": 1.0,
		"cost_next": 50
	},
	"vacuum": {
		"name": "Промышленный пылесос",
		"level": 0,  # 0 = заблокирован
		"speed": 1.8,
		"radius": 2.0,
		"efficiency": 1.3,
		"cost_next": 150
	},
	"disinfectant": {
		"name": "Дезинфектор",
		"level": 0,
		"speed": 2.2,
		"radius": 1.8,
		"efficiency": 1.6,
		"cost_next": 300
	},
	"anomalous_neutralizer": {
		"name": "Аномальный нейтрализатор",
		"level": 0,
		"speed": 3.0,
		"radius": 2.5,
		"efficiency": 2.2,
		"cost_next": 600
	}
}

var current_tool: String = "mop"

# Комнаты / SCP
var rooms: Dictionary = {
	# Safe
	"scp_999": {"class": "Safe", "unlocked": true, "completed": false, "trash_count": 12},
	"scp_131": {"class": "Safe", "unlocked": true, "completed": false, "trash_count": 15},
	"scp_2295": {"class": "Safe", "unlocked": false, "completed": false, "trash_count": 18},
	"scp_458": {"class": "Safe", "unlocked": false, "completed": false, "trash_count": 20},
	
	# Euclid
	"scp_008": {"class": "Euclid", "unlocked": false, "completed": false, "trash_count": 28},
	"scp_096": {"class": "Euclid", "unlocked": true, "completed": false, "trash_count": 35},
	"scp_173": {"class": "Euclid", "unlocked": false, "completed": false, "trash_count": 32},
	"scp_002": {"class": "Euclid", "unlocked": false, "completed": false, "trash_count": 40},
	
	# Keter
	"scp_939": {"class": "Keter", "unlocked": false, "completed": false, "trash_count": 55},
	"scp_106": {"class": "Keter", "unlocked": false, "completed": false, "trash_count": 60},
	"scp_610": {"class": "Keter", "unlocked": false, "completed": false, "trash_count": 70},
	"scp_682": {"class": "Keter", "unlocked": false, "completed": false, "trash_count": 90}
}

func _ready() -> void:
	load_progress()
	call_deferred("apply_settings")

func add_currency(amount: int) -> void:
	currency += amount
	currency_changed.emit(currency)
	save_progress()

func add_experience(amount: int) -> void:
	experience += amount
	# Простая система уровней
	var required = player_level * 100
	while experience >= required:
		experience -= required
		player_level += 1
		required = player_level * 100
	save_progress()

func can_upgrade_tool(tool_id: String) -> bool:
	if not tools.has(tool_id):
		return false
	var tool = tools[tool_id]
	if tool.level == 0 and tool_id != "mop":
		# Сначала нужно купить
		return currency >= tool.cost_next
	return currency >= tool.cost_next

func upgrade_tool(tool_id: String) -> bool:
	if not can_upgrade_tool(tool_id):
		return false
	
	var tool = tools[tool_id]
	currency -= tool.cost_next
	
	if tool.level == 0:
		tool.level = 1
	else:
		tool.level += 1
		tool.speed *= 1.15
		tool.radius *= 1.08
		tool.efficiency *= 1.12
		tool.cost_next = int(tool.cost_next * 1.6)
	
	tool_upgraded.emit(tool_id, tool.level)
	currency_changed.emit(currency)
	save_progress()
	return true

func unlock_room(room_id: String) -> void:
	if rooms.has(room_id) and not rooms[room_id].unlocked:
		rooms[room_id].unlocked = true
		room_unlocked.emit(room_id)
		save_progress()

func complete_room(room_id: String) -> void:
	if rooms.has(room_id):
		rooms[room_id].completed = true
		# Награда
		var base_reward = rooms[room_id].trash_count * 5
		match rooms[room_id].class:
			"Safe":
				add_currency(base_reward)
				add_experience(base_reward / 2)
			"Euclid":
				add_currency(base_reward * 2)
				add_experience(base_reward)
			"Keter":
				add_currency(base_reward * 4)
				add_experience(base_reward * 2)
		
		# Разблокировка следующих
		_check_unlocks()
		save_progress()

func _check_unlocks() -> void:
	# Простая логика: после 2 Safe открываем Euclid и т.д.
	var safe_completed = 0
	var euclid_completed = 0
	for id in rooms:
		if rooms[id].class == "Safe" and rooms[id].completed:
			safe_completed += 1
		elif rooms[id].class == "Euclid" and rooms[id].completed:
			euclid_completed += 1
	
	if safe_completed >= 2:
		for id in ["scp_008", "scp_096", "scp_173", "scp_002"]:
			unlock_room(id)
	
	if euclid_completed >= 2:
		for id in ["scp_939", "scp_106", "scp_610", "scp_682"]:
			unlock_room(id)

## Выбирает инструмент для уборки. Работает только для купленных (уровень > 0).
func select_tool(tool_id: String) -> bool:
	if not tools.has(tool_id):
		return false
	if tools[tool_id].level <= 0:
		tool_selection_failed.emit(tool_id)
		return false
	if current_tool == tool_id:
		return true
	current_tool = tool_id
	tool_changed.emit(tool_id)
	save_progress()
	return true

func get_tool_data(tool_id: String) -> Dictionary:
	return tools.get(tool_id, {})


# ===== Настройки =====
var master_volume: float = 1.0   # 0..1
var sfx_volume: float = 1.0
var graphics_quality: int = 2    # 0 Low, 1 Medium, 2 High, 3 Ultra

const QUALITY_NAMES := ["Низкое", "Среднее", "Высокое", "Ультра"]

func apply_settings() -> void:
	# Громкость Master
	var master_idx := AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		AudioServer.set_bus_volume_db(master_idx, linear_to_db(clampf(master_volume, 0.0001, 1.0)))
		AudioServer.set_bus_mute(master_idx, master_volume <= 0.001)
	# SFX — если нет отдельной шины, крутим Master относительно (сохраняем sfx как множитель для кода)
	_apply_graphics()

func _apply_graphics() -> void:
	var vp := get_tree().root if get_tree() else null
	if vp == null:
		return
	match graphics_quality:
		0:  # Low
			vp.msaa_3d = Viewport.MSAA_DISABLED
			ProjectSettings.set_setting("rendering/anti_aliasing/quality/msaa_3d", 0)
		1:  # Medium
			vp.msaa_3d = Viewport.MSAA_2X
		2:  # High
			vp.msaa_3d = Viewport.MSAA_4X
		3:  # Ultra
			vp.msaa_3d = Viewport.MSAA_8X
		_:
			vp.msaa_3d = Viewport.MSAA_4X

func sfx_db() -> float:
	# Множитель SFX поверх Master (для игроков AudioStreamPlayer)
	return linear_to_db(clampf(sfx_volume, 0.0001, 1.0))

func save_progress() -> void:
	var save_data = {
		"currency": currency,
		"experience": experience,
		"player_level": player_level,
		"tools": tools,
		"rooms": rooms,
		"current_tool": current_tool,
		"master_volume": master_volume,
		"sfx_volume": sfx_volume,
		"graphics_quality": graphics_quality,
	}
	var file = FileAccess.open("user://progress.save", FileAccess.WRITE)
	if file:
		file.store_var(save_data)
		file.close()

func load_progress() -> void:
	if FileAccess.file_exists("user://progress.save"):
		var file = FileAccess.open("user://progress.save", FileAccess.READ)
		if file:
			var data = file.get_var()
			file.close()
			if data is Dictionary:
				currency = data.get("currency", 0)
				experience = data.get("experience", 0)
				player_level = data.get("player_level", 1)
				tools = data.get("tools", tools)
				rooms = data.get("rooms", rooms)
				current_tool = data.get("current_tool", "mop")
				master_volume = float(data.get("master_volume", master_volume))
				sfx_volume = float(data.get("sfx_volume", sfx_volume))
				graphics_quality = int(data.get("graphics_quality", graphics_quality))
