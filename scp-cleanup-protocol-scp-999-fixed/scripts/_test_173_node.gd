extends Node

## Временный headless-тест механики SCP-173 и экрана гибели

class RootWatch extends Node:
	var elapsed := 0.0
	var callback: Callable
	var fired := false
	func _process(delta: float) -> void:
		elapsed += delta
		if elapsed >= 7.0 and not fired:
			fired = true
			callback.call()

func _check_after_death() -> void:
	var cur := get_tree().current_scene
	print("after death: current_scene=", cur.scene_file_path if cur else "null",
		" facts_overlay=", (cur.get_node_or_null("DeathFactsOverlay") != null) if cur else false)
	if cur:
		var fact := cur.get_node_or_null("DeathFactsOverlay/CenterContainer/PanelContainer/VBoxContainer/FactLabel") as Label
		if fact:
			print("fact text=", fact.text)
		var close := cur.get_node_or_null("DeathFactsOverlay/CenterContainer/PanelContainer/VBoxContainer/Buttons/CloseButton") as Button
		if close:
			close.pressed.emit()
			await get_tree().create_timer(0.4).timeout
			var overlay := cur.get_node_or_null("DeathFactsOverlay")
			print("overlay queue_freed=", overlay == null or not is_instance_valid(overlay))
	get_tree().quit()

func _run() -> void:
	GameData.set_meta("current_room_id", "scp_173")
	var scene := (load("res://scenes/game/test_room.tscn") as PackedScene).instantiate()
	add_child(scene)
	await get_tree().create_timer(0.3).timeout

	var player := get_tree().get_first_node_in_group("player") as Node3D
	var behavior := scene.get_node_or_null("RoomManager/SCP173_Behavior")
	var model := scene.get_node_or_null("RoomManager/SCP_Model") as Node3D
	print("player=", player, " behavior=", behavior, " model=", model)
	if model:
		var box := AABB()
		for m in model.find_children("*", "MeshInstance3D", true, false):
			box = (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
		print("model rot_deg=", model.rotation_degrees, " scale=", model.scale, " pos=", model.global_position, " world_aabb=", box)
	if player == null or behavior == null or model == null:
		get_tree().quit()
		return

	var start_pos := model.global_position
	player.rotation.y = PI  # отворачиваемся
	await get_tree().create_timer(0.35).timeout
	var moved := start_pos.distance_to(model.global_position)
	print("look away 0.35s -> moved=", snappedf(moved, 0.02), " dist_to_player=", snappedf(model.global_position.distance_to(player.global_position), 0.02))

	var to_scp := model.global_position - player.global_position
	player.rotation.y = atan2(-to_scp.x, -to_scp.z)
	player.get_node("Camera3D").rotation.x = 0.0
	await get_tree().create_timer(0.15).timeout
	var frozen_pos := model.global_position
	await get_tree().create_timer(0.35).timeout
	print("look at 0.35s -> drift=", snappedf(frozen_pos.distance_to(model.global_position), 0.03))

	# Наблюдатель на root переживёт смену сцены и проверит экран фактов
	var watch := RootWatch.new()
	watch.callback = _check_after_death
	get_tree().root.add_child(watch)

	player.rotation.y = PI
	await get_tree().create_timer(1.4).timeout
	print("dead=", player.get("_dead"), " death_meta=", GameData.get_meta("death_fact_kind", ""))
