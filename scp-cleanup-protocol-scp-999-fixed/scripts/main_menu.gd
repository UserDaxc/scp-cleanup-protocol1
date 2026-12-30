extends Control

## Главное меню — строго чёрно-белая стилистика: всё белое, человечки чёрные.
## 3D-сцена-моделька (уборщик со шваброй + сидящий SCP-096) подключается
## через SubViewportContainer + SubViewport: обычный Viewport в .tscn
## в Godot 4.8 не переживает инстанцирование.
## После гибели от SCP-173 показывается экран загрузки с фактами о выживании.

const MENU_DIORAMA := preload("res://scenes/menu/menu_diorama.tscn")

const SCP173_FACTS := [
	"Не отводите взгляд от SCP-173 ни на секунду. Пока на него смотрят — это просто бетонная статуя.",
	"В момент, когда объект вне поля зрения, он передвигается рывками со скоростью до 20 м/с. Моргнуть — значит дать ему подойти.",
	"Контакт без визуального контроля заканчивается мгновенным переломом шеи. Бежать от него бесполезно.",
	"По протоколу SCP-173 за объектом должны непрерывно наблюдать минимум двое; смену караула проводят только после подтверждения.",
	"На камерах наблюдения SCP-173 кажется неподвижным: он успевает переместиться в интервале между кадрами.",
	"Если вы убираете комнату в одиночку — работайте спиной к выходу, сделайте короткий рывок к двери и не оборачивайтесь на бегу.",
]

@onready var start_button: Button = $VBoxContainer/StartButton
@onready var upgrades_button: Button = $VBoxContainer/UpgradesButton
@onready var settings_button: Button = $VBoxContainer/SettingsButton
@onready var quit_button: Button = $VBoxContainer/QuitButton
@onready var title_label: Label = $TitleLabel
@onready var subtitle_label: Label = $SubtitleLabel
@onready var footer_label: Label = $Footer
@onready var fade_rect: ColorRect = $FadeRect
@onready var white_backdrop: ColorRect = $WhiteBackdrop

var _leaving := false
var _facts_overlay: Control
var _has_shown_death_facts := false


func _ready() -> void:
	_apply_black_white_theme()
	start_button.pressed.connect(_on_start_pressed)
	upgrades_button.pressed.connect(_on_upgrades_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	_build_backdrop()

	# Плавное появление меню
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.6)

	# Факт смерти устанавливается в player.gd перед изменением сцены,
	# поэтому здесь проверяем и сразу удаляем мета, чтобы избежать дублирования overlay
	if GameData.has_meta("death_fact_kind") and GameData.get_meta("death_fact_kind") == "scp_173":
		GameData.remove_meta("death_fact_kind")
		# Мета уже обработано player.gd, просто инициализируем состояние меню
		_has_shown_death_facts = true


# ============================================================
#  Тема: белый фон, чёрный текст и рамки
# ============================================================

func _apply_black_white_theme() -> void:
	var black := Color(0, 0, 0, 1)
	var white := Color(1, 1, 1, 1)

	white_backdrop.color = white
	white_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	move_child(white_backdrop, 0)

	title_label.add_theme_color_override("font_color", black)
	subtitle_label.add_theme_color_override("font_color", black)
	footer_label.add_theme_color_override("font_color", black)

	for button in [start_button, upgrades_button, settings_button, quit_button]:
		button.add_theme_stylebox_override("normal", _btn_style(white, black))
		button.add_theme_stylebox_override("hover", _btn_style(black, black))
		button.add_theme_stylebox_override("pressed", _btn_style(black, black))
		button.add_theme_stylebox_override("focus", _btn_style(white, black))
		button.add_theme_stylebox_override("disabled", _btn_style(white, Color(0, 0, 0, 0.35)))

		button.add_theme_color_override("font_color", black)
		button.add_theme_color_override("font_focus_color", black)
		button.add_theme_color_override("font_hover_color", white)
		button.add_theme_color_override("font_pressed_color", white)
		button.add_theme_color_override("font_hover_pressed_color", white)
		button.add_theme_color_override("font_disabled_color", Color(0, 0, 0, 0.35))
		button.mouse_filter = Control.MOUSE_FILTER_STOP

	# ВАЖНО: прозрачный FadeRect не должен перехватывать клики по кнопкам
	fade_rect.color = black
	fade_rect.modulate.a = 0.0
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 24.0
	sb.content_margin_right = 24.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb


# ============================================================
#  3D-фон: SubViewportContainer + SubViewport + моделька
# ============================================================

func _build_backdrop() -> void:
	var backdrop := SubViewportContainer.new()
	backdrop.name = "Backdrop"
	backdrop.stretch = true
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(backdrop, 1)

	var viewport := SubViewport.new()
	viewport.name = "WorldViewport"
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	backdrop.add_child(viewport)

	viewport.add_child(MENU_DIORAMA.instantiate())


# ============================================================
#  Экран загрузки с фактами после гибели от SCP-173
# ============================================================

func _build_death_facts() -> void:
	_facts_overlay = Control.new()
	_facts_overlay.name = "DeathFactsOverlay"
	_facts_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_facts_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_facts_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_facts_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_facts_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _btn_style(Color(1, 1, 1, 1), Color(0, 0, 0, 1)))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "ЗАГРУЗКА · ПРОТОКОЛ SCP-173"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.65, 0.0, 0.0, 1.0))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Как не погибнуть во время уборки"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 21)
	subtitle.add_theme_color_override("font_color", Color(0.25, 0.25, 0.25, 1.0))
	vbox.add_child(subtitle)

	var fact_label := Label.new()
	fact_label.name = "FactLabel"
	fact_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fact_label.custom_minimum_size = Vector2(760, 110)
	fact_label.add_theme_font_size_override("font_size", 25)
	fact_label.add_theme_color_override("font_color", Color(0, 0, 0, 1))
	vbox.add_child(fact_label)

	var counter := Label.new()
	counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	counter.add_theme_font_size_override("font_size", 17)
	counter.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4, 1.0))
	vbox.add_child(counter)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	vbox.add_child(buttons)

	var next_button := Button.new()
	next_button.text = "СЛЕДУЮЩИЙ ФАКТ"
	next_button.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 1), Color(0, 0, 0, 1)))
	next_button.add_theme_stylebox_override("hover", _btn_style(Color(0, 0, 0, 1), Color(0, 0, 0, 1)))
	next_button.add_theme_color_override("font_color", Color(0, 0, 0, 1))
	next_button.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	buttons.add_child(next_button)

	var close_button := Button.new()
	close_button.name = "CloseButton"
	close_button.text = "ПОНЯТНО"
	close_button.add_theme_stylebox_override("normal", _btn_style(Color(0, 0, 0, 1), Color(0, 0, 0, 1)))
	close_button.add_theme_stylebox_override("hover", _btn_style(Color(0.2, 0.2, 0.2, 1), Color(0, 0, 0, 1)))
	close_button.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	buttons.add_child(close_button)

	var state := {"index": -1}
	var show_next := func():
		state["index"] = int(posmod(int(state["index"]) + 1, SCP173_FACTS.size()))
		var idx := int(state["index"])
		fact_label.text = SCP173_FACTS[idx]
		counter.text = "Факт %d / %d" % [idx + 1, SCP173_FACTS.size()]

	show_next.call()
	next_button.pressed.connect(show_next)
	close_button.pressed.connect(_close_death_facts)

	# Автопереключение фактов, пока игрок читает экран загрузки
	var timer := Timer.new()
	timer.name = "FactsTimer"
	timer.wait_time = 5.5
	timer.autostart = true
	_facts_overlay.add_child(timer)
	timer.timeout.connect(show_next)


func _close_death_facts() -> void:
	if _facts_overlay == null or not is_instance_valid(_facts_overlay):
		return
	var overlay := _facts_overlay
	_facts_overlay = null
	var tween := create_tween()
	tween.tween_property(overlay, "modulate:a", 0.0, 0.3)
	tween.tween_callback(overlay.queue_free)


# ============================================================
#  Кнопки и переходы
# ============================================================

func _on_start_pressed() -> void:
	_fade_and_change("res://scenes/game/room_select.tscn")


func _on_upgrades_pressed() -> void:
	_fade_and_change("res://scenes/ui/upgrade_menu.tscn")


func _on_quit_pressed() -> void:
	get_tree().quit()




func _on_settings_pressed() -> void:
	_open_settings()


func _open_settings() -> void:
	if has_node("SettingsOverlay"):
		return
	var overlay := Control.new()
	overlay.name = "SettingsOverlay"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 420)
	panel.add_theme_stylebox_override("panel", _btn_style(Color(1, 1, 1, 1), Color(0, 0, 0, 1)))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "НАСТРОЙКИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0, 0, 0, 1))
	vbox.add_child(title)

	# --- Громкость общая ---
	var master_label := Label.new()
	master_label.name = "MasterLabel"
	master_label.add_theme_color_override("font_color", Color(0, 0, 0, 1))
	master_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(master_label)

	var master_slider := HSlider.new()
	master_slider.min_value = 0.0
	master_slider.max_value = 1.0
	master_slider.step = 0.01
	master_slider.value = GameData.master_volume
	master_slider.custom_minimum_size = Vector2(0, 28)
	vbox.add_child(master_slider)

	# --- Громкость SFX ---
	var sfx_label := Label.new()
	sfx_label.name = "SfxLabel"
	sfx_label.add_theme_color_override("font_color", Color(0, 0, 0, 1))
	sfx_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(sfx_label)

	var sfx_slider := HSlider.new()
	sfx_slider.min_value = 0.0
	sfx_slider.max_value = 1.0
	sfx_slider.step = 0.01
	sfx_slider.value = GameData.sfx_volume
	sfx_slider.custom_minimum_size = Vector2(0, 28)
	vbox.add_child(sfx_slider)

	# --- Качество графики ---
	var gfx_label := Label.new()
	gfx_label.name = "GfxLabel"
	gfx_label.add_theme_color_override("font_color", Color(0, 0, 0, 1))
	gfx_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(gfx_label)

	var gfx_row := HBoxContainer.new()
	gfx_row.add_theme_constant_override("separation", 10)
	vbox.add_child(gfx_row)

	var gfx_prev := Button.new()
	gfx_prev.text = "◀"
	gfx_prev.custom_minimum_size = Vector2(48, 40)
	gfx_row.add_child(gfx_prev)

	var gfx_value := Label.new()
	gfx_value.name = "GfxValue"
	gfx_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gfx_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gfx_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gfx_value.add_theme_color_override("font_color", Color(0, 0, 0, 1))
	gfx_value.add_theme_font_size_override("font_size", 20)
	gfx_row.add_child(gfx_value)

	var gfx_next := Button.new()
	gfx_next.text = "▶"
	gfx_next.custom_minimum_size = Vector2(48, 40)
	gfx_row.add_child(gfx_next)

	for b in [gfx_prev, gfx_next]:
		b.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 1), Color(0, 0, 0, 1)))
		b.add_theme_stylebox_override("hover", _btn_style(Color(0, 0, 0, 1), Color(0, 0, 0, 1)))
		b.add_theme_color_override("font_color", Color(0, 0, 0, 1))
		b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))

	var refresh := func():
		master_label.text = "Общая громкость: %d%%" % int(round(GameData.master_volume * 100.0))
		sfx_label.text = "Громкость эффектов: %d%%" % int(round(GameData.sfx_volume * 100.0))
		var qn: String = GameData.QUALITY_NAMES[clampi(GameData.graphics_quality, 0, GameData.QUALITY_NAMES.size() - 1)]
		gfx_value.text = "Графика: %s" % qn

	refresh.call()

	master_slider.value_changed.connect(func(v: float):
		GameData.master_volume = v
		GameData.apply_settings()
		refresh.call()
	)
	sfx_slider.value_changed.connect(func(v: float):
		GameData.sfx_volume = v
		GameData.apply_settings()
		refresh.call()
	)
	gfx_prev.pressed.connect(func():
		GameData.graphics_quality = posmod(GameData.graphics_quality - 1, GameData.QUALITY_NAMES.size())
		GameData.apply_settings()
		refresh.call()
	)
	gfx_next.pressed.connect(func():
		GameData.graphics_quality = posmod(GameData.graphics_quality + 1, GameData.QUALITY_NAMES.size())
		GameData.apply_settings()
		refresh.call()
	)

	var close := Button.new()
	close.text = "СОХРАНИТЬ"
	close.custom_minimum_size = Vector2(0, 48)
	close.add_theme_stylebox_override("normal", _btn_style(Color(0, 0, 0, 1), Color(0, 0, 0, 1)))
	close.add_theme_stylebox_override("hover", _btn_style(Color(0.2, 0.2, 0.2, 1), Color(0, 0, 0, 1)))
	close.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	close.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1))
	vbox.add_child(close)

	close.pressed.connect(func():
		GameData.save_progress()
		GameData.apply_settings()
		overlay.queue_free()
	)
	dim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			GameData.save_progress()
			GameData.apply_settings()
			overlay.queue_free()
	)


func _fade_and_change(path: String) -> void:
	if _leaving:
		return
	_leaving = true
	var tween := create_tween()
	tween.tween_property(fade_rect, "modulate:a", 1.0, 0.4)
	tween.tween_callback(_change_scene.bind(path))


func _change_scene(path: String) -> void:
	get_tree().change_scene_to_file(path)
