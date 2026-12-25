extends GutTest
## Щелчок интерфейса: звучит от любой кнопки, один раз на нажатие, неактивная молчит.

var box: Control


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()
	box = Control.new()
	add_child_autofree(box)
	await wait_physics_frames(2)
	UiSound.clicks = 0


func after_each() -> void:
	DialogueManager.clear()


func _button(at: Vector2, disabled: bool = false) -> Button:
	var button := Button.new()
	button.position = at
	button.size = Vector2(60, 30)
	button.disabled = disabled
	box.add_child(button)
	return button


## Настоящее нажатие через ввод — Enter по кнопке в фокусе: без окна кнопки не видят курсора.
func _press(button: Button) -> void:
	button.grab_focus()
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "ui_accept"
		event.pressed = down
		get_viewport().push_input(event)
	await wait_process_frames(2)


func test_one_press_is_one_click() -> void:
	var button: Button = _button(Vector2(10, 10))
	await _press(button)
	assert_eq(UiSound.clicks, 1)
	await _press(button)
	assert_eq(UiSound.clicks, 2, "следующее нажатие — следующий щелчок")


func test_disabled_button_is_silent() -> void:
	await _press(_button(Vector2(10, 10), true))
	assert_eq(UiSound.clicks, 0)


func test_button_that_presses_another_clicks_once() -> void:
	var second: Button = _button(Vector2(100, 10))
	var first: Button = _button(Vector2(10, 10))
	first.pressed.connect(func() -> void: second.pressed.emit())
	await _press(first)
	assert_eq(UiSound.clicks, 1)


func test_window_hidden_and_shown_again_is_not_doubled() -> void:
	var button: Button = _button(Vector2(10, 10))
	box.remove_child(button)
	box.add_child(button)
	assert_eq(button.pressed.get_connections().size(), 1, "вернулась в дерево — подключена один раз")


func test_dialogue_choice_clicks_and_next_line_does_not() -> void:
	var overlay: CanvasLayer = get_tree().root.get_node("DialogueOverlay") as CanvasLayer
	DialogueManager.request("dlg_test")
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	overlay.call("proceed")
	assert_eq(DialogueManager.current.node_id, "ask")
	assert_eq(UiSound.clicks, 0, "«дальше» — без щелчка")
	(overlay.find_child("Choice_0", true, false) as Button).pressed.emit()
	assert_eq(UiSound.clicks, 1, "выбор реплики — щелчок")
	overlay.call("set_speed", AppSettings.DEFAULT_TEXT_SPEED)


func test_menu_items_and_lists_click() -> void:
	var menu := PopupMenu.new()
	box.add_child(menu)
	menu.add_item("а")
	menu.index_pressed.emit(0)
	assert_eq(UiSound.clicks, 1)
	await wait_process_frames(2)
	var list := ItemList.new()
	box.add_child(list)
	list.add_item("а")
	list.item_clicked.emit(0, Vector2.ZERO, MOUSE_BUTTON_LEFT)
	assert_eq(UiSound.clicks, 2)


## На столе ПК щёлкает мышь, записи чередуются; интерфейс игры поверх стола — прежний мягкий щелчок.
func test_desktop_clicks_like_a_mouse() -> void:
	await _press(_button(Vector2(10, 10)))
	assert_eq(UiSound.last_mouse, -1)
	box.add_to_group(UiSound.MOUSE_GROUP)
	var button: Button = _button(Vector2(100, 10))
	var before: int = -1
	for i: int in 8:
		await _press(button)
		assert_between(UiSound.last_mouse, 0, 2)
		assert_ne(UiSound.last_mouse, before, "одна запись не звучит дважды подряд")
		before = UiSound.last_mouse
	var hud := Control.new()
	hud.add_to_group(UiSound.GAME_GROUP)
	box.add_child(hud)
	var game := Button.new()
	hud.add_child(game)
	await _press(game)
	assert_eq(UiSound.last_mouse, -1)
	UiSound.last_mouse = 0
	var leave: PassageButton = PassageButton.leave_pc(func() -> void: pass)
	box.add_child(leave)
	leave.pressed.emit()
	assert_eq(UiSound.last_mouse, -1, "«Отойти от ПК» - кнопка игры")


## Наведение: раз на заход, неактивный пункт молчит, сразу после нажатия тоже.
func test_menu_items_touch_on_hover() -> void:
	var menu := PauseMenu.new()
	add_child_autofree(menu)
	menu.open()
	UiSound._clicked_at = -UiSound.HOVER_QUIET_MSEC
	UiSound.hovers = 0
	var item: Button = menu.find_child("Settings", true, false) as Button
	item.mouse_entered.emit()
	assert_eq(UiSound.hovers, 1)
	var off: Button = menu.find_child("Load", true, false) as Button
	off.disabled = true
	off.mouse_entered.emit()
	assert_eq(UiSound.hovers, 1, "неактивный пункт")
	item.pressed.emit()
	assert_eq(UiSound.clicks, 1)
	var slider: Slider = menu.find_children("*", "Slider", true, false)[0] as Slider
	slider.mouse_entered.emit()
	assert_eq(UiSound.hovers, 1, "курсор стоял, сменился экран")
	UiSound._clicked_at = -UiSound.HOVER_QUIET_MSEC
	slider.mouse_entered.emit()
	assert_eq(UiSound.hovers, 2, "ползунок настроек")
	menu.close()
