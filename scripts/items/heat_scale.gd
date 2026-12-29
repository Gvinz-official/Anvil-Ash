class_name HeatScale
extends RefCounted
## Шкала каления: цвет свечения и название по температуре, °C.

const STEPS: Array[Array] = [
	[500.0, Color(0.0, 0.0, 0.0), "Тёмный"],
	[650.0, Color(0.25, 0.01, 0.0), "Тёмно-красный"],
	[800.0, Color(0.7, 0.05, 0.02), "Вишнёвый"],
	[950.0, Color(1.0, 0.28, 0.03), "Ярко-оранжевый"],
	[1150.0, Color(1.0, 0.62, 0.12), "Жёлтый"],
	[1350.0, Color(1.0, 0.95, 0.75), "Белый"],
]


## Цвета побежалости: оксидная плёнка на стали при отпуске.
const TEMPER_STEPS: Array[Array] = [
	[180.0, Color(0.72, 0.72, 0.74), "светлый"],
	[230.0, Color(0.85, 0.7, 0.32), "соломенный"],
	[270.0, Color(0.55, 0.32, 0.15), "коричневый"],
	[300.0, Color(0.45, 0.2, 0.5), "фиолетовый"],
	[340.0, Color(0.15, 0.25, 0.65), "синий"],
	[450.0, Color(0.4, 0.42, 0.45), "серый"],
]


static func get_temper_color(temperature: float) -> Color:
	for i in range(1, TEMPER_STEPS.size()):
		if temperature < TEMPER_STEPS[i][0]:
			var t := clampf(
				inverse_lerp(TEMPER_STEPS[i - 1][0], TEMPER_STEPS[i][0], temperature), 0.0, 1.0
			)
			return (TEMPER_STEPS[i - 1][1] as Color).lerp(TEMPER_STEPS[i][1], t)
	return TEMPER_STEPS[-1][1]


static func get_temper_name(temperature: float) -> String:
	var result: String = TEMPER_STEPS[0][2]
	for step in TEMPER_STEPS:
		if temperature >= step[0]:
			result = step[2]
	return result


static func get_color(temperature: float) -> Color:
	for i in range(1, STEPS.size()):
		if temperature < STEPS[i][0]:
			var t := clampf(inverse_lerp(STEPS[i - 1][0], STEPS[i][0], temperature), 0.0, 1.0)
			return (STEPS[i - 1][1] as Color).lerp(STEPS[i][1], t)
	return STEPS[-1][1]


static func get_heat_name(temperature: float) -> String:
	var result: String = STEPS[0][2]
	for i in range(1, STEPS.size()):
		# Граница названия — посередине между соседними ступенями.
		if temperature >= (STEPS[i - 1][0] + STEPS[i][0]) * 0.5:
			result = STEPS[i][2]
	return result


## Яркость свечения, 0 (не светится) .. 1 (белое каление).
static func get_glow(temperature: float) -> float:
	return clampf(inverse_lerp(STEPS[0][0], STEPS[-1][0], temperature), 0.0, 1.0)
