extends Node
## Управление: клавиши, которые игрок может переназначить, геймпад и подсказки с верными названиями.

signal changed

const PATH := "user://controls.cfg"
## Действие -> подпись на странице «Управление».
const TITLES := {
	&"move_forward": "вперёд",
	&"move_back": "назад",
	&"move_left": "влево",
	&"move_right": "вправо",
	&"interact": "взять, положить, поговорить",
	&"strike": "удар, резец, точильный круг",
	&"bellows": "меха, разобрать сборку",
	&"block": "щит в бою",
}
## Кнопки геймпада; левый стик ходит, правый смотрит и ведёт инструмент.
const PAD_BUTTONS := {
	&"interact": JOY_BUTTON_A,
	&"bellows": JOY_BUTTON_X,
	&"ui_cancel": JOY_BUTTON_START,
}
const PAD_AXES := {
	&"move_left": [JOY_AXIS_LEFT_X, -1.0],
	&"move_right": [JOY_AXIS_LEFT_X, 1.0],
	&"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	&"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	&"strike": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	&"block": [JOY_AXIS_TRIGGER_LEFT, 1.0],
}
const PAD_NAMES := {
	&"interact": "A", &"strike": "RT", &"bellows": "X", &"block": "LT", &"pause": "Start",
	&"move_forward": "Левый стик", &"move_back": "Левый стик", &"move_left": "Левый стик", &"move_right": "Левый стик",
}
const MOUSE_NAMES := {
	MOUSE_BUTTON_LEFT: "ЛКМ", MOUSE_BUTTON_RIGHT: "ПКМ", MOUSE_BUTTON_MIDDLE: "СКМ",
	MOUSE_BUTTON_XBUTTON1: "Мышь 4", MOUSE_BUTTON_XBUTTON2: "Мышь 5",
}
const KEY_NAMES := {
	KEY_SPACE: "Пробел", KEY_ESCAPE: "Esc", KEY_ENTER: "Enter", KEY_TAB: "Tab", KEY_SHIFT: "Shift", KEY_CTRL: "Ctrl", KEY_ALT: "Alt",
	KEY_UP: "Вверх", KEY_DOWN: "Вниз", KEY_LEFT: "Влево", KEY_RIGHT: "Вправо",
}
const DEADZONE := 0.18
## Пикселей мыши в секунду при полном отклонении стика.
const LOOK_SPEED := 850.0
## Так помечено движение мыши, которое на самом деле сделал стик.
const STICK_DEVICE := 77

var uses_gamepad := false
var _defaults := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action: StringName in TITLES:
		_defaults[action] = InputMap.action_get_events(action)[0]
	for action: StringName in PAD_BUTTONS:
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = PAD_BUTTONS[action]
		InputMap.action_add_event(action, button)
	for action: StringName in PAD_AXES:
		var motion := InputEventJoypadMotion.new()
		motion.device = -1
		motion.axis = PAD_AXES[action][0]
		motion.axis_value = PAD_AXES[action][1]
		InputMap.action_add_event(action, motion)
	_load()


func _input(event: InputEvent) -> void:
	var from_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion and absf(event.axis_value) > 0.5
	var from_desk := event is InputEventKey or event is InputEventMouse and event.device != STICK_DEVICE
	if from_pad != uses_gamepad and (from_pad or from_desk):
		uses_gamepad = from_pad
		changed.emit()


## Правый стик двигает то же, что мышь: взгляд, молот, деталь на верстаке.
func _process(delta: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var push := stick.length()
	if push < DEADZONE:
		return
	# Слабое отклонение — точное движение.
	var strength := pow(minf((push - DEADZONE) / (1.0 - DEADZONE), 1.0), 1.7)
	var event := InputEventMouseMotion.new()
	event.device = STICK_DEVICE
	event.relative = stick / push * strength * LOOK_SPEED * delta
	Input.parse_input_event(event)


func rebind(action: StringName, event: InputEvent) -> void:
	var before := get_binding(action)
	for other: StringName in TITLES:
		# Занятая клавиша меняется местами с прежней.
		if other != action and get_binding(other).is_match(event):
			_set_binding(other, before)
	_set_binding(action, event)
	_save()
	changed.emit()


func reset() -> void:
	for action: StringName in _defaults:
		_set_binding(action, _defaults[action])
	_save()
	changed.emit()


func get_binding(action: StringName) -> InputEvent:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey or event is InputEventMouseButton:
			return event
	return null


func _set_binding(action: StringName, event: InputEvent) -> void:
	InputMap.action_erase_event(action, get_binding(action))
	InputMap.action_add_event(action, event)


## Можно ли назначить это нажатие: возвращает чистое событие или null.
static func clean(event: InputEvent) -> InputEvent:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := InputEventKey.new()
		key.device = -1
		key.physical_keycode = event.physical_keycode
		return key if key.physical_keycode != KEY_NONE else null
	if event is InputEventMouseButton and event.pressed and MOUSE_NAMES.has(event.button_index):
		var button := InputEventMouseButton.new()
		button.device = -1
		button.button_index = event.button_index
		return button
	return null


func get_key_name(action: StringName) -> String:
	var event := get_binding(action)
	if event is InputEventMouseButton:
		return MOUSE_NAMES.get(event.button_index, "Мышь %d" % event.button_index)
	var code: Key = (event as InputEventKey).physical_keycode
	return KEY_NAMES.get(code, OS.get_keycode_string(code))


func get_hint(action: StringName) -> String:
	if uses_gamepad:
		return PAD_NAMES[action]
	return "Esc" if action == &"pause" else get_key_name(action)


## Подставляет в подсказку то, что игрок нажимает на самом деле.
func describe(text: String) -> String:
	# Сначала метки, потом названия: иначе замена «ЛКМ» на «E» попала бы под следующую.
	var marks := [
		["[E]", "\u0001", &"interact"], ["[Esc]", "\u0002", &"pause"], ["ПКМ или пробел", "\u0003", &"block"],
		["Пробел", "\u0004", &"bellows"], ["ЛКМ", "\u0005", &"strike"],
	]
	for mark: Array in marks:
		text = text.replace(mark[0], mark[1])
	for mark: Array in marks:
		var hint := get_hint(mark[2])
		text = text.replace(mark[1], "[%s]" % hint if String(mark[0]).begins_with("[") else hint)
	return text


func _save() -> void:
	# Тесты и снимки чужих настроек не трогают.
	if not GameState.saving_enabled:
		return
	var file := ConfigFile.new()
	for action: StringName in TITLES:
		var event := get_binding(action)
		var is_mouse := event is InputEventMouseButton
		file.set_value("keys", action, [is_mouse, event.button_index if is_mouse else event.physical_keycode])
	file.save(PATH)


func _load() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	for action: StringName in TITLES:
		var saved: Array = file.get_value("keys", action, [])
		if saved.size() != 2:
			continue
		if saved[0]:
			var button := InputEventMouseButton.new()
			button.device = -1
			button.button_index = saved[1]
			_set_binding(action, button)
		else:
			var key := InputEventKey.new()
			key.device = -1
			key.physical_keycode = saved[1]
			_set_binding(action, key)
