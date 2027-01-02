class_name Design
extends RefCounted
## Из чего игрок выбирает, рисуя эскиз: металл отделки, кожа рукояти, камень, узор и клеймо.

const FITTINGS := &"fittings"
const GRIP := &"grip"
const GEM := &"gem"
const FORM := &"form"

const TITLES := {FORM: "Форма", FITTINGS: "Отделка", GRIP: "Рукоять", GEM: "Камень", ENGRAVING: "Узор"}
const ENGRAVING := &"engraving"
## Название, цвет и как об этом просит заказчик.
const CHOICES := {
	FITTINGS: [
		["Латунь", Color(0.55, 0.45, 0.25), "с латунной отделкой"],
		["Сталь", Color(0.5, 0.52, 0.55), "со стальной отделкой"],
		["Тёмная бронза", Color(0.3, 0.19, 0.12), "с отделкой из тёмной бронзы"],
		["Серебро", Color(0.78, 0.78, 0.8), "с серебряной отделкой"],
	],
	GRIP: [
		["Коричневая", Color(0.32, 0.18, 0.1), "с коричневой рукоятью"],
		["Чёрная", Color(0.07, 0.065, 0.07), "с чёрной рукоятью"],
		["Красная", Color(0.38, 0.05, 0.045), "с красной рукоятью"],
		["Синяя", Color(0.06, 0.12, 0.3), "с синей рукоятью"],
	],
	GEM: [
		["Рубин", Color(0.75, 0.02, 0.06), "с рубином"],
		["Сапфир", Color(0.03, 0.12, 0.7), "с сапфиром"],
		["Изумруд", Color(0.02, 0.45, 0.14), "с изумрудом"],
		["Янтарь", Color(0.85, 0.4, 0.03), "с янтарём"],
	],
}
const ENGRAVINGS: Array[String] = ["без узора", "лоза", "плетёнка", "руны"]
const EMBLEMS: Array[String] = ["Наковальня", "Подкова", "Звезда", "Волк", "Пламя", "Дубовый лист"]


static func get_color(key: StringName, index: int) -> Color:
	return CHOICES[key][index][1]


## Что можно выбрать для рецепта: ключ -> названия вариантов.
static func get_options(recipe: CraftRecipe) -> Dictionary:
	var result := {}
	if recipe.is_unique_unsellable:
		return result
	if recipe.forms.size() > 1:
		result[FORM] = recipe.forms.map(func(f: ForgeShape) -> String: return f.display_name)
	for part in recipe.assembly_parts:
		if CHOICES.has(part.slot):
			result[part.slot] = (CHOICES[part.slot] as Array).map(func(c: Array) -> String: return c[0])
	if recipe.can_engrave():
		result[ENGRAVING] = ENGRAVINGS
	return result


static func get_wish_text(recipe: CraftRecipe, wish: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key: StringName in wish:
		if key == ENGRAVING:
			parts.append("узор — %s" % ENGRAVINGS[wish[key]])
		elif key == FORM:
			parts.append("форма — %s" % recipe.forms[wish[key]].display_name.to_lower())
		else:
			parts.append(CHOICES[key][wish[key]][2])
	return ", ".join(parts)
