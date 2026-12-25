class_name PauseMenu
extends Control
## Меню игры поверх комнаты (Esc или кнопка «Меню»): продолжить, сохранить, загрузить, выйти в главное
## меню (плейтест M2, 17.11.2026: сохранение не место в «Пуске» ПК). То же меню — поверх окна диалога
## (Esc в разговоре, tech/dialogue-format.md). Пока меню открыто, время стоит.
## Правил здесь нет: сохраняет и загружает `SaveSystem`. «Загрузить» и «Настройки» открывают
## свои экраны поверх паузы.

const PAUSE_REASON: String = "menu"
## Слой меню в комнате: над экраном ПК (1), телефоном (40) и полоской трейса (45), под затемнением (48).
const LAYER: int = 47

signal main_menu_requested

## Окошко поверх меню: ошибка сохранения или вопрос перед выходом.
var _notice: MenuNotice
var _rows: VBoxContainer
var _panel: MenuPanel
## Экран поверх паузы: настройки или список сохранений.
var _over: Control
var _over_button: String = ""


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
	_button(box, "Load", Loc.t("Загрузить"), open_load)
	_button(box, "Settings", Loc.t("Настройки"), open_settings)
	_button(box, "MainMenu", Loc.t("Сохранить и выйти"), leave)
	_rows = box
	_panel = MenuPanel.attach(self, box, false, true)


func open() -> void:
	_refresh()
	show()
	Clock.pause(PAUSE_REASON)
	(find_child("Continue", true, false) as Button).grab_focus()


## Что сейчас можно. Время в меню стоит, поэтому запрет сохранять сам собой не меняется.
func _refresh() -> void:
	(_rows.get_node("Load") as Button).disabled = SaveSystem.latest().is_empty()
	var save_button: Button = _rows.get_node("Save") as Button
	save_button.disabled = not SaveSystem.can_save()
	save_button.tooltip_text = Loc.t(SaveSystem.BLOCKED_TEXT) if save_button.disabled else ""
	(_rows.get_node("MainMenu") as Button).text = Loc.t("Выйти без сохранения") if save_button.disabled else Loc.t("Сохранить и выйти")


func close() -> void:
	close_over()
	_drop_notice()
	hide()
	Clock.resume(PAUSE_REASON)


## Esc: сначала закрыть сообщение, из настроек — в паузу, из паузы — в игру.
func back() -> void:
	if _notice != null:
		_notice.close()
	elif _over != null:
		close_over()
	else:
		close()


func open_settings() -> void:
	_open_over(Screens.SETTINGS, "Settings")


func open_load() -> void:
	_open_over(Screens.LOAD, "Load")


## Экран поверх паузы: сцену не меняем, иначе игра за меню пропала бы.
func _open_over(path: String, from: String) -> void:
	if _over != null:
		return
	_over = (load(path) as PackedScene).instantiate() as Control
	_over.set("in_game", true)
	_over.connect("closed", close_over)
	_over_button = from
	add_child(_over)
	_rows.hide()
	_panel.hide()


func close_over() -> void:
	if _over == null:
		return
	_over.queue_free()
	_over = null
	_rows.show()
	_panel.show()
	if visible:
		(_rows.get_node(_over_button) as Button).grab_focus()


func toggle() -> void:
	if visible:
		back()
	else:
		open()


func save() -> void:
	var error: String = SaveSystem.save(SaveSystem.SLOT_MANUAL)
	_refresh()
	# Удачу показывает значок справа внизу (`SaveMark`).
	if not error.is_empty():
		_show_notice(MenuNotice.tell(self, SaveSystem.result_text(error)), "Save")


## В главное меню. Игра сохраняется в своё место; нельзя или не вышло — сначала спросить.
func leave() -> void:
	if not SaveSystem.can_save():
		_ask_leave(Loc.t("Сейчас сохранение недоступно. Выйти без сохранения?"))
		return
	var error: String = SaveSystem.save(SaveSystem.SLOT_EXIT)
	if error.is_empty():
		_go()
	else:
		_ask_leave(SaveSystem.result_text(error) + "\n" + Loc.t("Выйти без сохранения?"))


func _ask_leave(question: String) -> void:
	_show_notice(MenuNotice.ask(self, question, Loc.t("Выйти"), Loc.t("Остаться"), _go), "MainMenu")


func _go() -> void:
	close()
	main_menu_requested.emit()


## `from` — пункт, на который вернётся выбор, когда окошко закроется.
func _show_notice(notice: MenuNotice, from: String) -> void:
	_drop_notice()
	_notice = notice
	_notice.closed.connect(func() -> void:
		_notice = null
		if visible and _over == null:
			(_rows.get_node(from) as Button).grab_focus())


func _drop_notice() -> void:
	if _notice != null:
		_notice.queue_free()
		_notice = null


## Текст сообщения поверх меню ("" — его нет).
func notice_text() -> String:
	return _notice.text() if _notice != null else ""


func _button(box: Container, button_name: String, text: String, on_press: Callable) -> void:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.pressed.connect(on_press)
	box.add_child(button)
