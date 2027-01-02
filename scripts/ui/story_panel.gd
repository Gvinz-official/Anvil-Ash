class_name StoryPanel
extends ModalPanel
## Сцены кампании: заставка нового дня, реплики с печатью текста, выбор.

signal finished

const CARD_TIME := 1.5
const CHARS_PER_SECOND := 45.0

var _pages: Array[StoryPage] = []
var _page := 0
## Вопрос после реплик: текст, ответы и кому сообщить выбор.
var _question := ""
var _yes := ""
var _no := ""
var _on_choice: Callable
## Занавес закрыт: между репликами проходит время.
var _is_passing := false
var _typing: Tween
var _card_tween: Tween

@onready var _card: ColorRect = $Card
@onready var _card_day: Label = $Card/Rows/Day
@onready var _card_title: Label = $Card/Rows/Title
@onready var _card_note: Label = $Card/Rows/Note
@onready var _box: PanelContainer = $Box
@onready var _speaker: Label = $Box/Margin/Rows/Speaker
@onready var _text: Label = $Box/Margin/Rows/Text
@onready var _hint: Label = $Box/Margin/Rows/Hint
@onready var _choices: HBoxContainer = $Box/Margin/Rows/Choices
@onready var _paper: AudioStreamPlayer = $Paper


## Заставка дня, затем утренняя сцена главы, если её ещё не показывали.
func show_morning(note: String = "") -> void:
	var chapter := Story.get_chapter()
	var pages := Story.take_intro()
	if not pages.is_empty() and _passes_time(pages[0]):
		_pass_time(pages[0])
	_card_day.text = "День %d" % GameState.day
	_card_title.visible = not pages.is_empty()
	if chapter:
		_card_title.text = "Глава %d. %s" % [Story.index + 1, chapter.title]
	_card_note.text = note
	_box.visible = false
	_card.visible = true
	_card.modulate.a = 1.0
	show_modal()
	if not pages.is_empty():
		get_tree().call_group("visitor", "arrive")
	_card_tween = create_tween()
	_card_tween.tween_interval(CARD_TIME)
	_card_tween.tween_property(_card, "modulate:a", 0.0, 0.6)
	_card_tween.tween_callback(func() -> void:
		_card.visible = false
		show_pages(pages)
	)


## Показывает реплики; choice — глава, чей вопрос задать в конце.
func show_pages(pages: Array[StoryPage], choice: StoryChapter = null) -> void:
	if choice:
		ask(pages, choice.choice_question, choice.choice_yes, choice.choice_no,
			func(accepted: bool) -> void: Story.choose(choice, accepted))
	else:
		ask(pages, "", "", "", Callable())


## Показывает реплики, затем вопрос; on_choice получает true, если выбран первый ответ.
func ask(pages: Array[StoryPage], question: String, yes: String, no: String, on_choice: Callable) -> void:
	_pages = pages
	_question = question
	_yes = yes
	_no = no
	_on_choice = on_choice
	_page = -1
	_card.visible = false
	show_modal()
	next()


func next() -> void:
	if _is_passing:
		return
	if _card.visible:
		_card_tween.custom_step(CARD_TIME + 1.0)
		return
	if _choices.visible:
		return
	if _typing and _typing.is_running():
		_typing.kill()
		_text.visible_ratio = 1.0
		Voice.hush()
		return
	_page += 1
	if _page < _pages.size():
		var page := _pages[_page]
		if _passes_time(page):
			_is_passing = true
			await Curtain.cover()
			_pass_time(page)
			Curtain.reveal()
			_is_passing = false
		_show_text(page.speaker, page.text)
	elif _question:
		_show_question()
	else:
		_finish()


## К этой реплике на часах должно быть другое время.
func _passes_time(page: StoryPage) -> bool:
	if page.hour < 0.0 or is_equal_approx(page.hour, Clock.hour):
		return false
	return not (page.only_later and Clock.hour > page.hour)


func _pass_time(page: StoryPage) -> void:
	Clock.set_hour(page.hour)
	get_tree().call_group("visitor", "slip_away")


## Кто сейчас говорит; пусто — рассказчик или вопрос игроку.
func get_speaker() -> String:
	return _speaker.text if visible and _box.visible and _speaker.visible else ""


func is_typing() -> bool:
	return _typing != null and _typing.is_running()


func choose(accepted: bool) -> void:
	_question = ""
	_on_choice.call(accepted)
	_finish()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	var is_click: bool = (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	)
	if is_click and _choices.visible:
		return
	if is_click or event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		if _choices.visible and event.is_action_pressed("ui_accept"):
			return
		get_viewport().set_input_as_handled()
		next()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _card.visible or _choices.visible:
			next()
			return
		_page = _pages.size() - 1
		if _typing:
			_typing.kill()
		next()


func _show_text(speaker: String, text: String) -> void:
	_box.visible = true
	_choices.visible = false
	_hint.visible = true
	_hint.text = Controls.describe("[E] Дальше   [Esc] Пропустить")
	_speaker.visible = not speaker.is_empty()
	_speaker.text = speaker
	_text.text = text
	_text.visible_ratio = 0.0
	_paper.play()
	Voice.speak(speaker, text.length() / CHARS_PER_SECOND)
	_typing = create_tween()
	_typing.tween_property(_text, "visible_ratio", 1.0, text.length() / CHARS_PER_SECOND)


func _show_question() -> void:
	_show_text("", _question)
	_typing.kill()
	_text.visible_ratio = 1.0
	_hint.visible = false
	_choices.visible = true
	UIKit.clear(_choices)
	_choices.add_child(UIKit.button(_yes, choose.bind(true)))
	_choices.add_child(UIKit.button(_no, choose.bind(false)))


func _finish() -> void:
	Voice.hush()
	_box.visible = false
	_choices.visible = false
	hide_modal()
	finished.emit()
