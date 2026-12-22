extends GutTest
## Интерфейс комнаты: значки справа вверху, счётчик непрочитанного, на время разговора спрятан
## (docs/gameplay/locations.md, «Интерфейс комнаты»).

var room: Node


func before_each() -> void:
	GameState.reset()
	Clock.reset_pauses()
	DialogueManager.clear()
	await _settle()
	room = (load(Screens.ROOM) as PackedScene).instantiate()
	add_child_autofree(room)


func after_each() -> void:
	DialogueManager.clear()
	PhoneOverlay.close()
	InventoryOverlay.close()
	RoomHud.animate = false
	Clock.reset_pauses()


func _hud() -> RoomHud:
	return room.call("hud") as RoomHud


func _settle() -> void:
	while not DialogueOverlay.is_settled():
		await get_tree().process_frame


func _icon(id: String) -> void:
	_hud().icons.button(id).pressed.emit()


func test_icons_in_order() -> void:
	var ids: Array = HudIcons.ICONS.map(func(spec: Dictionary) -> String: return str(spec["id"]))
	assert_eq(ids, ["map", "journal", "phone", "inventory", "menu"])
	for id: String in ids:
		assert_not_null((_hud().icons.button(id).get_node("Glyph") as TextureRect).texture, "значок есть: " + id)
	assert_true(_hud().icons.button("map").disabled, "карты ещё нет")


func test_icons_do_what_their_keys_do() -> void:
	_icon("phone")
	assert_eq(PhoneOverlay.current_app(), PhoneOverlay.APP_HOME)
	_icon("journal")
	assert_eq(PhoneOverlay.current_app(), "tasks")
	_icon("journal")
	assert_false(PhoneOverlay.is_open())
	_icon("inventory")
	assert_true(InventoryOverlay.is_open())
	_icon("menu")
	assert_true((room.call("pause_menu") as PauseMenu).visible)
	(room.call("pause_menu") as PauseMenu).close()


## Деньги — плашкой под значками; под открытым телефоном её нет, сумма видна в нём самом.
func test_money_plate_follows_the_account_and_hides_under_the_phone() -> void:
	GameState.add_money(50)
	await wait_process_frames(2)
	assert_eq(_hud().money.money_text(), Money.text(GameState.money))
	assert_true(_hud().money.visible)
	var right: float = _hud().money.get_rect().end.x
	GameState.add_money(125000)
	await wait_process_frames(2)
	assert_almost_eq(_hud().money.get_rect().end.x, right, 1.0, "длинная сумма растёт влево")
	assert_almost_eq(_hud().money.offset_right, _hud().icons.offset_right, 1.0, "вровень со значками")
	assert_gt(_hud().tracker.offset_top, _hud().money.offset_top, "строка цели — ниже денег")
	_icon("phone")
	await wait_process_frames(2)
	assert_false(_hud().money.visible)
	_icon("phone")
	await wait_process_frames(2)
	assert_true(_hud().money.visible)


func test_caption_with_key_under_mouse() -> void:
	_hud().icons.button("phone").mouse_entered.emit()
	assert_eq(_hud().icons.caption_text(), "Телефон · Q")
	_hud().icons.button("phone").mouse_exited.emit()
	assert_eq(_hud().icons.caption_text(), "")


func test_unread_badge_on_phone_icon() -> void:
	assert_eq(_hud().icons.badge_text(), "")
	Messenger.deliver("msg_test")
	assert_eq(_hud().icons.badge_text(), "1")
	PhoneOverlay.open_chat("roommate")
	assert_eq(_hud().icons.badge_text(), "", "прочитал — счётчика нет")


func test_hidden_while_talking_and_back_after() -> void:
	await wait_process_frames(2)
	assert_true(_hud().visible)
	DialogueManager.request("dlg_test")
	await wait_process_frames(2)
	assert_false(_hud().visible, "разговор — интерфейса нет")
	DialogueManager.clear()
	await _settle()
	await wait_process_frames(2)
	assert_true(_hud().visible, "кончился — вернулся")


func test_returns_smoothly() -> void:
	DialogueManager.request("dlg_test")
	await wait_process_frames(2)
	DialogueManager.clear()
	await _settle()
	RoomHud.animate = true
	_hud().modulate.a = 0.0
	_hud()._process(0.03)
	assert_between(_hud().modulate.a, 0.01, 0.99)


func test_dialogue_has_menu_button() -> void:
	DialogueManager.request("dlg_test")
	(DialogueOverlay.find_child("DialogueMenu", true, false) as Button).pressed.emit()
	assert_true(DialogueOverlay.pause_menu().visible)
	DialogueOverlay.pause_menu().close()
