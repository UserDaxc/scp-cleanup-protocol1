extends CanvasLayer

## HUD во время уборки

@onready var trash_label: Label = $TrashLabel
@onready var tool_label: Label = $ToolLabel
@onready var currency_label: Label = $CurrencyLabel
@onready var message_label: Label = $MessageLabel

var _flash_tween: Tween

func _ready() -> void:
	message_label.visible = false
	# Подписи HUD не должны перехватывать мышь / блокировать FPS-ввод
	for label in [trash_label, tool_label, currency_label, message_label]:
		if label:
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameData.currency_changed.connect(_on_currency_changed)
	GameData.tool_changed.connect(_on_tool_changed)
	GameData.tool_upgraded.connect(_on_tool_upgraded)
	GameData.tool_selection_failed.connect(_on_tool_selection_failed)
	_on_currency_changed(GameData.currency)
	_update_tool_label()
	_build_crosshair()
	
	# Автоподключение к RoomManager в сцене
	await get_tree().process_frame
	var room_manager = get_tree().current_scene.get_node_or_null("RoomManager")
	if room_manager:
		setup(room_manager)

func setup(room_manager: Node) -> void:
	if room_manager.has_signal("trash_count_changed"):
		room_manager.trash_count_changed.connect(_on_trash_count_changed)
		# Сигнал мог уйти раньше, чем HUD подключился — подтягиваем текущее значение
		if "trash_remaining" in room_manager and "total_trash" in room_manager:
			_on_trash_count_changed(room_manager.trash_remaining, room_manager.total_trash)
	if room_manager.has_signal("room_cleaned"):
		room_manager.room_cleaned.connect(_on_room_cleaned)

func _build_crosshair() -> void:
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.8)
	dot.custom_minimum_size = Vector2(5, 5)
	dot.size = Vector2(5, 5)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.offset_left = -2.5
	dot.offset_top = -2.5
	dot.offset_right = 2.5
	dot.offset_bottom = 2.5
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dot)

func _on_trash_count_changed(remaining: int, total: int) -> void:
	trash_label.text = "Осталось отходов: %d / %d" % [remaining, total]

func _on_currency_changed(amount: int) -> void:
	currency_label.text = "Кредиты: %d" % amount

func _update_tool_label() -> void:
	var tool = GameData.get_tool_data(GameData.current_tool)
	tool_label.text = "Инструмент: %s (ур. %d)" % [tool.get("name", "—"), tool.get("level", 0)]

func _on_tool_changed(_tool_id: String) -> void:
	_update_tool_label()

func _on_tool_upgraded(_tool_id: String, _level: int) -> void:
	_update_tool_label()

func _on_tool_selection_failed(tool_id: String) -> void:
	var tool = GameData.get_tool_data(tool_id)
	_flash_message("«%s» ещё не куплен — меню улучшений" % tool.get("name", tool_id), 1.8)

func _flash_message(text: String, hold: float) -> void:
	message_label.text = text
	message_label.visible = true
	message_label.modulate.a = 1.0
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween()
	_flash_tween.tween_property(message_label, "modulate:a", 0.0, 0.6).set_delay(hold)
	_flash_tween.tween_callback(func(): message_label.visible = false)

func _on_room_cleaned() -> void:
	_flash_message("КОМНАТА ОЧИЩЕНА", 1.5)
	
	await get_tree().create_timer(3.0).timeout
	get_tree().change_scene_to_file("res://scenes/game/room_select.tscn")
