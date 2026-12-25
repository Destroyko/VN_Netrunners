class_name PauseMenu
extends Control
## Меню игры поверх комнаты (Esc или кнопка «Меню»): продолжить, сохранить, загрузить, выйти в главное
## меню (плейтест M2, 17.11.2026: сохранение не место в «Пуске» ПК). То же меню — поверх окна диалога
## (Esc в разговоре, tech/dialogue-format.md). Пока меню открыто, время стоит.
## Правил здесь нет: сохраняет и загружает `SaveSystem`. «Сохранить», «Загрузить» и «Настройки»
## открывают свои экраны поверх паузы.

const PAUSE_REASON: String = "menu"
## Слой меню в комнате: над экраном ПК (1), телефоном (40) и полоской трейса (45), под затемнением (48).
const LAYER: int = 47

signal main_menu_requested

## Меню выезжает слева и так же уходит (разработчик, 25.12.2026): заметить можно, ждать не приходится.
const SLIDE_SECONDS: float = 0.15

## Без экрана (тесты) — без движения.
static var animate: bool = DisplayServer.get_name() != "headless"

## Меню открыто. Пока оно уезжает, игра уже идёт, а `visible` ещё держится.
var _open: bool = false
## Насколько меню выехало, 0…1.
var _shown: float = 0.0
var _shade: ColorRect
## Панель и пункты вместе — чтобы ехали одним движением.
var _sheet: Control

## Окошко поверх меню: вопрос перед выходом.
var _notice: MenuNotice
var _rows: VBoxContainer
var _panel: MenuPanel
## Экран поверх паузы: настройки или окно сохранений.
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
	_shade = ColorRect.new()
	_shade.color = Color(0, 0, 0, 0.6)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_sheet = Control.new()
	_sheet.name = "Sheet"
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sheet)
	var box := VBoxContainer.new()
	box.name = "Rows"
	_sheet.add_child(box)
	var title := Label.new()
	title.name = "Title"
	title.text = Loc.t("Пауза")
	box.add_child(title)
	_button(box, "Continue", Loc.t("Продолжить"), close)
	_button(box, "Save", Loc.t("Сохранить игру"), open_save)
	_button(box, "Load", Loc.t("Загрузить"), open_load)
	_button(box, "Settings", Loc.t("Настройки"), open_settings)
	_button(box, "MainMenu", Loc.t("Сохранить и выйти"), leave)
	_rows = box
	_panel = MenuPanel.attach(_sheet, box, false, true)
	set_process(false)


func open() -> void:
	_refresh()
	_open = true
	_take_input(true)
	show()
	_start_slide()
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
	Clock.resume(PAUSE_REASON)
	_open = false
	_take_input(false)
	_start_slide()


func is_open() -> bool:
	return _open


## Уезжающее меню ничего не ловит: клики и клавиши уже достаются игре.
func _take_input(on: bool) -> void:
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if on else Control.MOUSE_BEHAVIOR_DISABLED
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if on else Control.FOCUS_BEHAVIOR_DISABLED
	var owner_now: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if not on and owner_now != null and is_ancestor_of(owner_now):
		owner_now.release_focus()


## С того места, где меню сейчас: повторный Esc разворачивает его на ходу.
func _start_slide() -> void:
	if not animate:
		_shown = 1.0 if _open else 0.0
	_place()
	set_process(true)


func _process(delta: float) -> void:
	# Долгий кадр (открытие собирает список сохранений) не должен съесть движение.
	_shown = move_toward(_shown, 1.0 if _open else 0.0, minf(delta, 0.03) / SLIDE_SECONDS)
	_place()


## Сдвигается только картинка: пункты для мыши сразу стоят на своих местах, и клик по ним на ходу не теряется.
func _place() -> void:
	var left: float = pow(1.0 - _shown, 2.0)
	RenderingServer.canvas_item_set_transform(_sheet.get_canvas_item(), Transform2D(0.0, Vector2(-roundf(_panel.size.x * left), 0.0)))
	_shade.modulate.a = _shown
	if _shown == (1.0 if _open else 0.0):
		set_process(false)
		visible = _open


## Esc: сначала закрыть сообщение или вопрос, из настроек и сохранений — в паузу, из паузы — в игру.
func back() -> void:
	if _notice != null:
		_notice.close()
	elif _over != null:
		if not (_over is SavesScreen and (_over as SavesScreen).close_question()):
			close_over()
	else:
		close()


func open_settings() -> void:
	_open_over(Screens.SETTINGS, "Settings")


func open_load() -> void:
	_open_over(Screens.SAVES, "Load")


func open_save() -> void:
	_open_over(Screens.SAVES, "Save", true)


## Экран поверх паузы: сцену не меняем, иначе игра за меню пропала бы.
func _open_over(path: String, from: String, saving: bool = false) -> void:
	if _over != null:
		return
	_over = (load(path) as PackedScene).instantiate() as Control
	_over.set("in_game", true)
	if saving:
		_over.set("saving", true)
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
	_refresh()
	_rows.show()
	_panel.show()
	if _open:
		(_rows.get_node(_over_button) as Button).grab_focus()


func toggle() -> void:
	if _open:
		back()
	else:
		open()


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
		if _open and _over == null:
			(_rows.get_node(from) as Button).grab_focus())


func _drop_notice() -> void:
	if _notice != null:
		_notice.queue_free()
		_notice = null


## Окно сохранений поверх паузы (для тестов); null — закрыто.
func saves_screen() -> SavesScreen:
	return _over as SavesScreen


## Текст сообщения поверх меню ("" — его нет).
func notice_text() -> String:
	return _notice.text() if _notice != null else ""


func _button(box: Container, button_name: String, text: String, on_press: Callable) -> void:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.pressed.connect(on_press)
	box.add_child(button)
