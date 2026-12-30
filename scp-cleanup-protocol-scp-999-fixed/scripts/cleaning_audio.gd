extends Node

## Звуки инструментов (файлы пользователя):
##  mop <- mop_scrape.wav
##  vacuum <- vacuum_motor.wav
##  disinfectant <- spray_hiss.wav

const PATHS := {
	"mop": "res://assets/audio/mop_scrape.wav",
	"mop_water": "res://assets/audio/mop_water_start.wav",
	"vacuum": "res://assets/audio/vacuum_motor.wav",
	"disinfectant": "res://assets/audio/spray_hiss.wav",
	"neutralizer": "res://assets/audio/neutralizer_hum.wav",
	"neck_snap": "res://assets/audio/neck_snap.wav",
}

const LOOPED := ["mop", "vacuum", "neutralizer"]

var _streams: Dictionary = {}
var _loop: AudioStreamPlayer
var _water: AudioStreamPlayer
var _pulse: AudioStreamPlayer
var _fade_tween: Tween
var _pulse_tool: String = ""
var _pulse_interval: float = 0.45
var _pulse_timer: float = 0.0
var _last_water_time: float = -10.0
var _loop_base_pitch: float = 1.0
var _loop_target_db: float = -8.0
var _active := false


func _ready() -> void:
	for id in PATHS:
		var stream := load(PATHS[id])
		if stream == null:
			push_warning("cleaning_audio: не загружен %s" % PATHS[id])
			continue
		if id in LOOPED and stream is AudioStreamWAV:
			(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		_streams[id] = stream
		print("cleaning_audio loaded: ", id, " -> ", PATHS[id])

	_loop = _make_player("LoopPlayer")
	_water = _make_player("WaterPlayer")
	_pulse = _make_player("PulsePlayer")


func _make_player(player_name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = player_name
	p.bus = "Master"
	add_child(p)
	return p


func _sfx_db(base: float) -> float:
	var extra := 0.0
	if GameData.has_method("sfx_db"):
		extra = GameData.sfx_db()
	return base + extra


func _process(delta: float) -> void:
	if not _pulse_tool.is_empty():
		_pulse_timer -= delta
		if _pulse_timer <= 0.0:
			_pulse_timer += _pulse_interval
			_play_pulse(_pulse_tool)

	if _active and _loop and _loop.playing:
		var t := Time.get_ticks_msec() * 0.001
		if _loop.stream == _streams.get("vacuum"):
			_loop.pitch_scale = _loop_base_pitch * (1.0 + sin(t * 1.8) * 0.01)
		elif _loop.stream == _streams.get("mop"):
			_loop.pitch_scale = _loop_base_pitch * (1.0 + sin(t * 2.8) * 0.015)
		elif _loop.stream == _streams.get("neutralizer"):
			_loop.pitch_scale = _loop_base_pitch * (1.0 + sin(t * 1.2) * 0.008)


func start_clean(tool_id: String, duration: float) -> void:
	_stop_loop(false)
	_pulse_tool = ""
	_pulse_timer = 0.0
	_active = true
	var id := tool_id
	if id == "anomalous_neutralizer":
		id = "neutralizer"
	if not _streams.has(id):
		push_warning("cleaning_audio: нет стрима для %s" % id)
		return

	match id:
		"mop":
			_loop_base_pitch = clampf(1.2 / maxf(duration, 0.3), 0.85, 1.25)
			_loop_target_db = _sfx_db(-5.0)
			_loop.pitch_scale = _loop_base_pitch
			_loop.stream = _streams[id]
			_loop.volume_db = -36.0
			_loop.play()
			_fade_to(_loop, _loop_target_db, 0.1)
			_play_water()
		"vacuum":
			# Пылесос — громкий непрерывный луп (файл пользователя «тихий» — поднимаем уровень)
			_loop_base_pitch = 1.0
			_loop_target_db = _sfx_db(2.0)
			_loop.pitch_scale = 1.0
			_loop.stream = _streams[id]
			if _loop.stream is AudioStreamWAV:
				(_loop.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			# Не уводим в -36: иначе при частых restart звук почти не слышен
			if not _loop.playing or _loop.stream != _streams[id]:
				_loop.volume_db = _loop_target_db
				_loop.play()
			else:
				_loop.volume_db = _loop_target_db
			print("cleaning_audio: VACUUM playing=", _loop.playing, " vol=", _loop.volume_db)
		"neutralizer":
			_loop_base_pitch = 1.0
			_loop_target_db = _sfx_db(-8.0)
			_loop.pitch_scale = 1.0
			_loop.stream = _streams[id]
			if _loop.stream is AudioStreamWAV:
				(_loop.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			_loop.volume_db = -36.0
			_loop.play()
			_fade_to(_loop, _loop_target_db, 0.15)
		"disinfectant":
			# Полный клип 4 пшика — один раз на цикл уборки
			_pulse_tool = ""
			_play_spray_full()


func _play_spray_full() -> void:
	if not _streams.has("disinfectant") or _pulse == null:
		return
	_pulse.stream = _streams["disinfectant"]
	_pulse.volume_db = _sfx_db(-3.0)
	_pulse.pitch_scale = randf_range(0.97, 1.03)
	_pulse.play()


func stop_clean() -> void:
	_active = false
	_pulse_tool = ""
	_pulse_timer = 0.0
	_stop_loop(true)


func _fade_to(player: AudioStreamPlayer, target_db: float, time: float) -> void:
	if _fade_tween:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(player, "volume_db", target_db, time).set_trans(Tween.TRANS_SINE)


func _stop_loop(fade: bool) -> void:
	if _fade_tween:
		_fade_tween.kill()
		_fade_tween = null
	if _loop == null or not _loop.playing:
		return
	if fade:
		_fade_tween = create_tween()
		_fade_tween.tween_property(_loop, "volume_db", -48.0, 0.15).set_trans(Tween.TRANS_SINE)
		_fade_tween.tween_callback(_loop.stop)
	else:
		_loop.stop()


func _play_water() -> void:
	if not _streams.has("mop_water") or _water == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_water_time < 0.9:
		return
	_last_water_time = now
	_water.stream = _streams["mop_water"]
	_water.volume_db = _sfx_db(-8.0)
	_water.pitch_scale = randf_range(0.94, 1.06)
	_water.play()


func _play_pulse(id: String) -> void:
	if not _streams.has(id) or _pulse == null:
		return
	_pulse.stream = _streams[id]
	_pulse.volume_db = _sfx_db(-5.0)
	_pulse.pitch_scale = randf_range(0.95, 1.05)
	_pulse.play()


func play_neck_snap() -> void:
	stop_clean()
	if _water:
		_water.stop()
	if _pulse:
		_pulse.stop()
	if _streams.has("neck_snap"):
		_pulse.stream = _streams["neck_snap"]
		_pulse.volume_db = _sfx_db(-1.5)
		_pulse.pitch_scale = randf_range(0.96, 1.04)
		_pulse.play()


func stop_all() -> void:
	stop_clean()
	if _water:
		_water.stop()
	if _pulse:
		_pulse.stop()
