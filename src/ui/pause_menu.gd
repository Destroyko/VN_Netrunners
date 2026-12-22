class_name PauseMenu
extends Control
## Меню игры поверх комнаты (Esc или кнопка «Меню»): продолжить, сохранить, загрузить, выйти в главное
## меню (плейтест M2, 17.11.2026: сохранение не место в «Пуске» ПК). То же меню — поверх окна диалога
## (Esc в разговоре, tech/dialogue-format.md). Пока меню открыто, время стоит.
## Правил здесь нет: сохраняет и загружает `SaveSystem`. «Загрузить» берёт самый свежий сейв, как
## «Продолжить» в главном меню.

const PAUSE_REASON: String = "menu"

signal main_menu_requested

var _status: Label
var _rows: VBoxContainer
var _panel: MenuPanel
var _settings: Control


func _init() -> void:
	name = "PauseMenu"
	# Меню паузы накрывает экран: строка цели под ним не нужна.
	add_to_group(QuestTracker.COVER_GROUP)
	# Выше подписи предмета под курсором (`MaskButton`, z 10): она оставалась поверх меню.
	z_index = 20
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var box := VBoxContainer.new()
	box.name = "Rows"
	add_child(box)
	var title := Label.new()
	title.name = "Title"
	title.text = Loc.t("Пауза")
	box.add_child(title)
	_button(box, "Continue", Loc.t("Продолжить"), close)
	_button(box, "Save", Loc.t("Сохранить игру"), save)
	_button(box, "Load", Loc.t("Загрузить"), load_latest)
	_button(box, "Settings", Loc.t("Настройки"), open_settings)
	_button(box, "MainMenu", Loc.t("В главное меню"), func() -> void:
		close()
		main_menu_requested.emit())
	_status = Label.new()
	_status.name = "Status"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_rows = box
	_panel = MenuPanel.attach(self, box, false, true)


func open() -> void:
	_status.text = ""
	(find_child("Load", true, false) as Button).disabled = SaveSystem.latest().is_empty()
	show()
	Clock.pause(PAUSE_REASON)
	(find_child("Continue", true, false) as Button).grab_focus()


func close() -> void:
	close_settings()
	hide()
	Clock.resume(PAUSE_REASON)


## Esc: из настроек — в паузу, из паузы — в игру.
func back() -> void:
	if _settings != null:
		close_settings()
	else:
		close()


## Настройки поверх паузы: сцену не меняем, иначе игра за меню пропала бы.
func open_settings() -> void:
	if _settings != null:
		return
	_settings = (load(Screens.SETTINGS) as PackedScene).instantiate() as Control
	_settings.set("in_game", true)
	_settings.connect("closed", close_settings)
	add_child(_settings)
	_rows.hide()
	_panel.hide()


func close_settings() -> void:
	if _settings == null:
		return
	_settings.queue_free()
	_settings = null
	_rows.show()
	_panel.show()
	if visible:
		(find_child("Settings", true, false) as Button).grab_focus()


func toggle() -> void:
	if visible:
		back()
	else:
		open()


func save() -> void:
	var error: String = SaveSystem.save(SaveSystem.SLOT_MANUAL)
	_status.text = SaveSystem.result_text(error)


## Загрузить самый свежий сейв и вернуться в комнату: сцена соберётся заново (стол, диалог из сейва).
func load_latest() -> void:
	var slot: String = SaveSystem.latest()
	if slot.is_empty():
		return
	Desktop.discard_kept()
	var error: String = SaveSystem.load_slot(slot)
	if not error.is_empty():
		_status.text = error
		return
	hide()
	Clock.start()
	get_tree().change_scene_to_file(Screens.ROOM)


func status_text() -> String:
	return _status.text


func _button(box: Container, button_name: String, text: String, on_press: Callable) -> void:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.pressed.connect(on_press)
	box.add_child(button)
