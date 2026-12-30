extends Control

## Экран выбора комнаты SCP

@onready var room_list: VBoxContainer = $ScrollContainer/RoomList
@onready var back_button: Button = $BackButton

func _ready() -> void:
	back_button.pressed.connect(_on_back_pressed)
	_build_room_list()

func _build_room_list() -> void:
	for child in room_list.get_children():
		child.queue_free()
	
	# Группировка по классам
	var classes = ["Safe", "Euclid", "Keter"]
	
	for scp_class in classes:
		var header = Label.new()
		header.text = "— Класс %s —" % scp_class
		header.add_theme_font_size_override("font_size", 22)
		header.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		room_list.add_child(header)
		
		for room_id in GameData.rooms:
			var data = GameData.rooms[room_id]
			if data.class != scp_class:
				continue
			
			var button = Button.new()
			button.custom_minimum_size = Vector2(0, 48)
			
			var status = ""
			if data.completed:
				status = " [ОЧИЩЕНО]"
			elif not data.unlocked:
				status = " [ЗАБЛОКИРОВАНО]"
			
			button.text = "%s%s  |  Отходов: %d" % [room_id.to_upper(), status, data.trash_count]
			button.disabled = not data.unlocked
			
			if data.unlocked:
				button.pressed.connect(_on_room_selected.bind(room_id))
			
			room_list.add_child(button)

func _on_room_selected(room_id: String) -> void:
	# Пока используем одну тестовую сцену комнаты.
	# Позже можно делать отдельные сцены для каждого SCP.
	# Передаём room_id через GameData или autoload.
	GameData.set_meta("current_room_id", room_id)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/game/test_room.tscn")

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
