class_name SortieWagon
extends StaticBody3D
## Телега обоза: поджигается удержанием E, когда охрана отряда разбита.

const BURN_TIME := 1.2
const USE_DISTANCE := 3.4

var is_burning := false
var progress := 0.0


## Возвращает true в момент, когда телега загорелась.
func advance_burn(delta: float) -> bool:
	progress += delta / BURN_TIME
	if progress < 1.0 or is_burning:
		return false
	ignite()
	return true


func ignite() -> void:
	is_burning = true
	($Fire as GPUParticles3D).emitting = true
	($Smoke as GPUParticles3D).emitting = true
	($Crackle as AudioStreamPlayer3D).play()
	create_tween().tween_property($Light, "light_energy", 5.0, 1.0)
