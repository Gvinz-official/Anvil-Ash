class_name Workshop
extends Node3D
## Рабочее место подмастерья: пока он куёт, жаровня горит, а на наковальне лежит раскалённая заготовка.

var is_hot := false:
	set(value):
		is_hot = value
		_hot.visible = value

@onready var _hot: Node3D = $Hot
@onready var _sparks: GPUParticles3D = $Sparks


func _ready() -> void:
	is_hot = false


func strike() -> void:
	_sparks.restart()
