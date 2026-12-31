extends SceneTree

func _init() -> void:
	_run()

func _run() -> void:
	var gd := root.get_node_or_null("GameData")
	print("GameData autoload=", gd)
	if gd:
		gd.set_meta("current_room_id", "scp_173")
	var scene := (load("res://scenes/game/test_room.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await create_timer(0.3).timeout

	var player := root.get_first_node_in_group("player") as Node3D
	var behavior := scene.get_node_or_null("RoomManager/SCP173_Behavior")
	var model := scene.get_node_or_null("RoomManager/SCP_Model") as Node3D
	print("player=", player, " behavior=", behavior, " model=", model)
	if model:
		var box := AABB()
		for m in model.find_children("*", "MeshInstance3D", true, false):
			box = (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
		print("model rot_deg=", model.rotation_degrees, " scale=", model.scale, " pos=", model.global_position, " world_aabb=", box)
	if player == null or behavior == null or model == null:
		quit()
		return

	var start_pos := model.global_position
	# Отворачиваем игрока на 180 градусов — SCP-173 должен устремиться вперёд
	player.rotation.y = PI
	await create_timer(0.35).timeout
	var moved := start_pos.distance_to(model.global_position)
	print("look away 0.35s -> moved=", snappedf(moved, 0.02), " dist_to_player=", snappedf(model.global_position.distance_to(player.global_position), 0.02))

	# Поворачиваемся лицом к статуе — она должна замернуть
	var to_scp := model.global_position - player.global_position
	player.rotation.y = atan2(-to_scp.x, -to_scp.z)
	player.get_node("Camera3D").rotation.x = 0.0
	await create_timer(0.15).timeout
	var frozen_pos := model.global_position
	await create_timer(0.35).timeout
	print("look at 0.35s -> drift=", snappedf(frozen_pos.distance_to(model.global_position), 0.03))

	# Снова отводим взгляд до контакта
	player.rotation.y = PI
	await create_timer(2.0).timeout
	print("dead=", player.get("_dead"), " death_meta=", gd.get_meta("death_fact_kind", "") if gd else "no gd")
	await create_timer(3.5).timeout
	print("after death: current_scene=", current_scene.scene_file_path if current_scene else "null",
		" facts_overlay=", (current_scene.get_node_or_null("DeathFactsOverlay") != null) if current_scene else false)
	quit()
