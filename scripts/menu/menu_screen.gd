class_name MenuScreen
extends ModalPanel
## Общее для главного меню и паузы: столбик пунктов слева, страницы справа.
## Мышь и клавиатура двигают одно и то же выделение.

@onready var _items: VBoxContainer = $Column/Items
@onready var _note: Label = $Column/Note
@onready var _pages: MenuPages = $Pages
@onready var _hover: AudioStreamPlayer = $Hover
@onready var _select: AudioStreamPlayer = $Select

var _last_item: Button


func _ready() -> void:
	super()
	_pages.closed.connect(_on_page_closed)
	for item: Button in _items.get_children():
		_link_sounds(item)
	for button: BaseButton in _pages.find_children("*", "BaseButton", true, false):
		_link_sounds(button)


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _pages.is_open():
			_pages.close()
		else:
			_on_back()


## Esc, когда страницы закрыты.
func _on_back() -> void:
	pass


func _focus_first() -> void:
	for item: Button in _items.get_children():
		if item.visible:
			item.grab_focus()
			return


func _open_page(page: StringName) -> void:
	_last_item = get_viewport().gui_get_focus_owner() as Button
	_pages.open(page)


func _confirm(text: String, action: String, on_confirmed: Callable) -> void:
	_last_item = get_viewport().gui_get_focus_owner() as Button
	_pages.ask(text, action, on_confirmed)


func _on_page_closed() -> void:
	GameState.save_game()
	if visible and _last_item:
		_last_item.grab_focus()


func _link_sounds(button: BaseButton) -> void:
	button.mouse_entered.connect(button.grab_focus)
	button.focus_entered.connect(_hover.play)
	button.pressed.connect(_select.play)


static func describe_progress() -> String:
	var chapter := Story.get_chapter()
	var where := "Глава %d. %s" % [Story.index + 1, chapter.title] if chapter else "История пройдена"
	return "%s\nДень %d, монет: %d, репутация: %d" % [
		where, GameState.day, GameState.money, GameState.reputation
	]
