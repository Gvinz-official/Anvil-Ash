class_name SortieHUD
extends CanvasLayer
## Интерфейс вылазки: силы, щит, замах, цель, сообщения.

const MESSAGE_TIME := 3.5

var _message_tween: Tween
var _hurt_tween: Tween

@onready var _goal: Label = $Goal/Margin/Rows/Goal
@onready var _squad: Label = $Goal/Margin/Rows/Squad
@onready var _health: ProgressBar = $Vitals/Health
@onready var _guard: ProgressBar = $Vitals/Guard
@onready var _guard_label: Label = $Vitals/GuardLabel
@onready var _power: ProgressBar = $Hints/Power
@onready var _prompt: Label = $Hints/Prompt
@onready var _message: Label = $Message
@onready var _hurt: ColorRect = $Hurt
@onready var _fade: ColorRect = $Fade


func _ready() -> void:
	_message.modulate.a = 0.0
	_fade.color.a = 1.0
	_hurt.color.a = 0.0


func update_vitals(fighter: SortieFighter) -> void:
	_health.value = fighter.health
	_guard.value = fighter.guard
	_guard_label.text = "Щит сбит!" if fighter.is_guard_broken() else "Щит"
	_power.value = fighter.charge
	_power.modulate.a = 1.0 if fighter.charge > 0.0 else 0.0


func set_goal(goal: String, squad: String) -> void:
	_goal.text = goal
	_squad.text = squad


func set_prompt(text: String) -> void:
	_prompt.text = Controls.describe(text)


func show_message(text: String, time: float = MESSAGE_TIME) -> void:
	_message.text = Controls.describe(text)
	if _message_tween:
		_message_tween.kill()
	_message_tween = create_tween()
	_message_tween.tween_property(_message, "modulate:a", 1.0, 0.2)
	_message_tween.tween_interval(time)
	_message_tween.tween_property(_message, "modulate:a", 0.0, 0.5)


func flash_hurt() -> void:
	if _hurt_tween:
		_hurt_tween.kill()
	_hurt_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_hurt_tween.tween_property(_hurt, "color:a", 0.24, 0.08)
	_hurt_tween.tween_property(_hurt, "color:a", 0.0, 0.7)


func fade(to: float, time: float) -> Tween:
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", to, time)
	return tween
