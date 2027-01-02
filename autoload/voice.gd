extends Node
## Голоса: вместо слов короткие слоги, у каждого говорящего своя высота.

enum Kind { MAN, WOMAN, CHILD }

const COUNT := 6
const PREFIXES: Array[String] = ["man", "woman", "child"]
const WOMEN: Array[String] = ["Веда", "Марта", "Агафья", "Лада", "Рута", "Знатная дама"]
const CHILDREN: Array[String] = ["Мишка", "Зоя"]
## Читают письма и рассказывают не вслух.
const SILENT: Array[String] = ["", "Записка Брана", "Письмо Брана"]
const SYLLABLE_TIME := 0.15
const PAUSE_CHANCE := 0.16
const VOLUME := -9.0

var _clips: Array[Array] = []
var _pitch := 1.0
var _kind := Kind.MAN
var _left := 0.0
var _next := 0.0
var _player := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for prefix in PREFIXES:
		var clips: Array[AudioStream] = []
		for i in COUNT:
			clips.append(load("res://assets/audio/voice_%s_%d.wav" % [prefix, i + 1]))
		_clips.append(clips)
	_player.volume_db = VOLUME
	_player.max_polyphony = 2
	add_child(_player)


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left -= delta
	_next -= delta
	if _next > 0.0:
		return
	_next = SYLLABLE_TIME * randf_range(0.85, 1.25)
	if randf() < PAUSE_CHANCE:
		return
	_player.stream = (_clips[_kind] as Array).pick_random()
	# К концу фразы голос опускается.
	_player.pitch_scale = _pitch * randf_range(0.93, 1.09) * (0.9 if _left < SYLLABLE_TIME * 2.0 else 1.0)
	_player.play()


## Бормочет столько секунд, сколько печатается реплика.
func speak(speaker: String, seconds: float) -> void:
	hush()
	if speaker in SILENT:
		return
	_kind = get_kind(speaker)
	_pitch = get_pitch(speaker)
	_left = seconds
	_next = 0.0


func hush() -> void:
	_left = 0.0


func is_speaking() -> bool:
	return _left > 0.0


## Возглас на месте: два слога, второй выше. Так здороваются.
func exclaim(speaker: String, at: Node3D) -> void:
	for i in 2:
		if not is_instance_valid(at) or not at.is_inside_tree():
			return
		var shout := AudioStreamPlayer3D.new()
		shout.stream = (_clips[get_kind(speaker)] as Array).pick_random()
		shout.pitch_scale = get_pitch(speaker) * (1.0 + 0.16 * i)
		shout.volume_db = -3.0
		shout.position = Vector3.UP * 1.5
		shout.finished.connect(shout.queue_free)
		at.add_child(shout)
		shout.play()
		await get_tree().create_timer(SYLLABLE_TIME).timeout


static func get_kind(speaker: String) -> Kind:
	if speaker in CHILDREN:
		return Kind.CHILD
	return Kind.WOMAN if speaker in WOMEN else Kind.MAN


## Высота голоса всегда одна и та же у одного имени.
static func get_pitch(speaker: String) -> float:
	return 0.88 + 0.26 * (absi(speaker.hash()) % 100) / 100.0
