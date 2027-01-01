extends CanvasLayer
## Чёрный занавес поверх всего: прячет загрузку и переходы между меню и игрой.

const FADE_TIME := 0.6

## Без затемнения: так тесты листают сцены, не дожидаясь занавеса.
var is_instant := false

var _tween: Tween
var _shade := ColorRect.new()


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	layer = 100
	_shade.color = Color(0.02, 0.013, 0.01)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.visible = false
	add_child(_shade)


## Закрывает экран сразу.
func drop() -> void:
	_kill()
	_shade.modulate.a = 1.0
	_shade.visible = true


## Плавно закрывает экран; клики в это время не проходят.
func cover() -> void:
	if is_instant:
		return
	_kill()
	if not _shade.visible:
		_shade.modulate.a = 0.0
		_shade.visible = true
	_tween = create_tween()
	_tween.tween_property(_shade, "modulate:a", 1.0, FADE_TIME)
	await _tween.finished


func reveal() -> void:
	if not _shade.visible:
		return
	_kill()
	_tween = create_tween()
	_tween.tween_property(_shade, "modulate:a", 0.0, FADE_TIME * 1.5)
	_tween.tween_callback(_shade.hide)


func _kill() -> void:
	if _tween:
		_tween.kill()
