extends Node
## Музыка: плавно меняет наборы треков, между спокойными делает паузы.
## Что играть, решает AtmospherePreset.music.

const BUS := &"Music"
const FADE_TIME := 2.5
const SILENCE_DB := -60.0
## Тишина между треками, чтобы музыка не надоедала, с.
const GAP_MIN := 10.0
const GAP_MAX := 25.0

var volume: float = 0.6:
	set(value):
		volume = value
		AudioServer.set_bus_volume_db(
			AudioServer.get_bus_index(BUS), linear_to_db(maxf(volume, 0.0001))
		)

var _tracks: Array[AudioStream] = []
var _index := 0
## Сколько осталось до конца трека или паузы. Петли сюда не попадают.
## Свой счёт надёжнее сигнала finished: в браузере он приходит не всегда.
var _time_left := INF
var _is_gap := false
var _current: AudioStreamPlayer
var _fades: Dictionary = {}


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	volume = volume
	for i in 2:
		var player := AudioStreamPlayer.new()
		player.bus = BUS
		add_child(player)
	_current = get_child(0)


func _process(delta: float) -> void:
	_time_left -= delta
	if _time_left > 0.0 or _tracks.is_empty():
		return
	if _is_gap:
		_index = (_index + 1) % _tracks.size()
		_start()
	else:
		_is_gap = true
		_time_left = randf_range(GAP_MIN, GAP_MAX)


## Переходит к новому набору; тот же набор продолжает играть.
func play(tracks: Array[AudioStream]) -> void:
	if tracks == _tracks:
		return
	_tracks = tracks
	_index = 0
	_fade_out(_current)
	# В браузере первый запуск трека распаковывает его целиком и роняет кадр.
	# Пусть это случится при смене сцены, а не посреди ковки.
	if OS.has_feature("web"):
		for track in tracks:
			AudioServer.register_stream_as_sample(track)
	if tracks.is_empty():
		_time_left = INF
	else:
		_start()


func get_current_track() -> AudioStream:
	return null if _tracks.is_empty() or _is_gap else _tracks[_index]


func _start() -> void:
	_is_gap = false
	_current = get_child(1 - _current.get_index())
	var track := _tracks[_index]
	_kill_fade(_current)
	_current.stream = track
	_current.volume_db = SILENCE_DB
	_current.play()
	var tween := create_tween()
	_fades[_current] = tween
	# Громкость растёт быстро и мягко дотягивает конец.
	tween.tween_property(_current, "volume_db", 0.0, FADE_TIME * 0.6).set_trans(
		Tween.TRANS_EXPO
	).set_ease(Tween.EASE_OUT)
	var loops := track is AudioStreamOggVorbis and (track as AudioStreamOggVorbis).loop
	_time_left = INF if loops else track.get_length()


func _fade_out(player: AudioStreamPlayer) -> void:
	if not player.playing:
		return
	_kill_fade(player)
	var tween := create_tween()
	_fades[player] = tween
	tween.tween_property(player, "volume_db", SILENCE_DB, FADE_TIME).set_trans(
		Tween.TRANS_QUAD
	).set_ease(Tween.EASE_IN)
	tween.tween_callback(player.stop)


func _kill_fade(player: AudioStreamPlayer) -> void:
	if _fades.has(player):
		(_fades[player] as Tween).kill()
