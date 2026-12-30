extends Control

## Меню улучшений инструментов

@onready var currency_label: Label = $CurrencyLabel
@onready var tool_list: VBoxContainer = $ScrollContainer/ToolList
@onready var back_button: Button = $BackButton

var tool_buttons: Dictionary = {}

func _ready() -> void:
	back_button.pressed.connect(_on_back_pressed)
	GameData.currency_changed.connect(_update_currency)
	GameData.tool_upgraded.connect(_on_tool_upgraded)
	
	_update_currency(GameData.currency)
	_build_tool_list()

func _update_currency(amount: int) -> void:
	currency_label.text = "Кредиты Фонда: %d" % amount

func _build_tool_list() -> void:
	for child in tool_list.get_children():
		child.queue_free()
	tool_buttons.clear()
	
	for tool_id in GameData.tools:
		var tool = GameData.tools[tool_id]
		var panel = _create_tool_panel(tool_id, tool)
		tool_list.add_child(panel)

func _create_tool_panel(tool_id: String, tool: Dictionary) -> PanelContainer:
	var panel = PanelContainer.new()
	
	var hbox = HBoxContainer.new()
	panel.add_child(hbox)
	
	var info = VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(info)
	
	var name_label = Label.new()
	name_label.text = tool.name
	name_label.add_theme_font_size_override("font_size", 20)
	info.add_child(name_label)
	
	var level_label = Label.new()
	if tool.level == 0:
		level_label.text = "Заблокирован"
	else:
		level_label.text = "Уровень: %d | Скорость: %.1f | Радиус: %.1f" % [tool.level, tool.speed, tool.radius]
	info.add_child(level_label)
	
	var button = Button.new()
	if tool.level == 0:
		button.text = "Купить — %d" % tool.cost_next
	else:
		button.text = "Улучшить — %d" % tool.cost_next
	
	button.disabled = not GameData.can_upgrade_tool(tool_id)
	button.pressed.connect(_on_upgrade_pressed.bind(tool_id))
	hbox.add_child(button)
	
	tool_buttons[tool_id] = button
	return panel

func _on_upgrade_pressed(tool_id: String) -> void:
	if GameData.upgrade_tool(tool_id):
		_build_tool_list()  # Перестроить список

func _on_tool_upgraded(_tool_id: String, _level: int) -> void:
	_build_tool_list()

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
