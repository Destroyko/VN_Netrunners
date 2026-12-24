extends Control
## Главное меню. Первый экран игры (M0.5).
##
## «Продолжить» загружает самый свежий сейв (автосейв или ручной); сейвов нет — кнопка серая.

@onready var _continue_button: Button = $Rows/Continue


func _ready() -> void:
	# В меню время не идёт: игра ещё не начата или поставлена на выход.
	Clock.stop()
	# Вышли в меню — спрятанный стол прошлой игры больше не нужен.
	Desktop.discard_kept()
	# Настройки применяем здесь: это первый экран, и дальше они нужны уже готовыми.
	var settings := AppSettings.new()
	settings.load_from()
	settings.apply(get_window())

	_continue_button.disabled = SaveSystem.latest().is_empty()
	_continue_button.tooltip_text = "" if not _continue_button.disabled else Loc.t("Сохранений пока нет")
	_continue_button.pressed.connect(_on_continue)

	$Rows/NewGame.pressed.connect(_on_new_game)
	$Rows/Load.disabled = _continue_button.disabled
	$Rows/Load.pressed.connect(func() -> void: get_tree().change_scene_to_file(Screens.LOAD))
	$Rows/Settings.pressed.connect(_on_settings)
	$Rows/About.pressed.connect(_on_about)
	$Rows/Quit.pressed.connect(_on_quit)
	MenuPanel.attach(self, $Rows)
	DebugConsole.attach(self)
	(_continue_button if not _continue_button.disabled else $Rows/NewGame as Button).grab_focus()
	if settings.language.is_empty() and Loc.available().size() > 1:
		_ask_language(settings)


## Первый запуск: выбрать язык (решено 26.11.2026). Предложен язык системы; выбор сохраняется, и
## больше окно не появляется — дальше язык меняется в настройках. Пока перевод один (только
## русский), спрашивать не о чем — окна нет.
func _ask_language(settings: AppSettings) -> void:
	var dialog := AcceptDialog.new()
	dialog.name = "LanguageDialog"
	dialog.title = Loc.t("Язык / Language")
	dialog.dialog_close_on_escape = false
	var choice := OptionButton.new()
	choice.name = "Language"
	for lang: String in Loc.available():
		choice.add_item(Loc.language_name(lang))
		choice.set_item_metadata(choice.item_count - 1, lang)
		if lang == Loc.system_default():
			choice.select(choice.item_count - 1)
	dialog.add_child(choice)
	dialog.confirmed.connect(func() -> void:
		settings.language = str(choice.get_item_metadata(choice.selected))
		settings.save_to()
		settings.apply(get_window())
		dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered(Vector2i(320, 120))


## Глобальных уровней сложности пока нет (docs/gameplay/difficulty.md): новая игра начинается сразу.
## Экран выбора (Screens.NEW_GAME) лежит нетронутым и вернётся вместе с уровнями.
func _on_new_game() -> void:
	Desktop.discard_kept()
	CityOutage.turn(false)
	CityBackdrop.release()
	GameStart.begin()
	get_tree().change_scene_to_file(Screens.ROOM)


## Загрузить самый свежий сейв и вернуться в комнату: стол соберётся заново.
func _on_continue() -> void:
	var slot: String = SaveSystem.latest()
	if slot.is_empty():
		return
	var error: String = LoadGame.from_slot(get_tree(), slot)
	if not error.is_empty():
		_continue_button.disabled = true
		_continue_button.tooltip_text = error


func _on_settings() -> void:
	get_tree().change_scene_to_file(Screens.SETTINGS)


func _on_about() -> void:
	get_tree().change_scene_to_file(Screens.ABOUT)


func _on_quit() -> void:
	get_tree().quit()
