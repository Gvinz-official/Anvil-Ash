class_name AtmospherePreset
extends Resource
## Набор настроек света, тумана и звука для AtmosphereManager.

## BUSY — все на улице, INDOORS — попрятались, GATHERED — вышли смотреть на небо.
enum StreetLife { BUSY, INDOORS, GATHERED }

@export var id: StringName
@export var display_name: String
## Который час, пока это настроение держит глава; 0 — часы идут как обычно.
@export var hour: float = 0.0
@export var sky_color: Color = Color.SKY_BLUE
@export var horizon_color: Color = Color.LIGHT_BLUE
## Яркость звёзд, 0 — не видны.
@export_range(0.0, 1.0) var stars: float = 0.0
## 0 — светит солнце, 1 — луна.
@export_range(0.0, 1.0) var moon: float = 0.0
@export_range(0.0, 1.0) var aurora: float = 0.0
@export var ambient_color: Color = Color.WHITE
@export var ambient_energy: float = 0.5

@export_group("Облака")
@export_range(0.0, 1.0) var cloud_cover: float = 0.45
## Освещённая и теневая сторона облаков.
@export var cloud_light: Color = Color.WHITE
@export var cloud_dark: Color = Color(0.6, 0.67, 0.78)
@export var cloud_speed: float = 0.012
## Насколько темнеет земля под облаком.
@export_range(0.0, 1.0) var cloud_shadow: float = 0.0

@export_group("Солнце / луна")
@export var sun_color: Color = Color.WHITE
@export var sun_energy: float = 1.0
@export var sun_rotation_degrees: Vector3 = Vector3(-45.0, 0.0, 0.0)
## Светило у горизонта гаснет; ставит AtmosphereManager, когда смешивает вечер с ночью.
var sun_dim := 1.0

@export_group("Туман")
@export var fog_enabled: bool = false
@export var fog_color: Color = Color.GRAY
@export var fog_density: float = 0.0

@export_group("Картинка")
@export var contrast: float = 1.0
@export var saturation: float = 1.0

@export_group("Погода и звук")
## Стелющийся туман, 0..1.
@export_range(0.0, 1.0) var mist: float = 0.0
@export var wind: float = 1.0
## Молнии в облаках и дальний гром.
@export var lightning: bool = false
@export var rain: bool = false
@export var falling_stars: bool = false
## Пожары и огненные снаряды у замка.
@export var siege: bool = false
## Чем занята деревня.
@export var street_life := StreetLife.BUSY
@export var ambient_sound: AudioStream
## Играют по очереди, с паузами; трек-петля звучит без конца.
@export var music: Array[AudioStream] = []
