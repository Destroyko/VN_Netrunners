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


## Деньги — первыми в ряду значков, одной с ними высоты; длинная сумма растёт влево (разработчик, 22.12.2026).
func test_money_stands_in_the_icon_row() -> void:
	await wait_process_frames(2)
	var icons: HudIcons = _hud().icons
	var right: float = icons.get_rect().end.x
	GameState.add_money(125000)
	await wait_process_frames(2)
	assert_eq(icons.money.money_text(), Money.text(GameState.money))
	assert_almost_eq(icons.get_rect().end.x, right, 1.0, "правый край ряда на месте")
	assert_lt(icons.money.position.x, icons.button("map").position.x, "левее значков")
	assert_almost_eq(icons.money.size.y, icons.button("map").size.y, 1.0, "высота — как у значка")


## Место — под значками, строка цели — под ним; открытый телефон закрывает обе.
func test_place_is_under_the_icons() -> void:
	await wait_process_frames(2)
	var place: PlacePlate = _hud().place
	assert_eq(place.place_text(), "Комната")
	assert_gte(place.get_rect().position.y, _hud().icons.get_rect().end.y)
	assert_gte(_hud().tracker.offset_top, place.get_rect().end.y)
	var right: float = place.get_rect().end.x
	place.show_place("Очень длинное название места")
	await wait_process_frames(2)
	assert_almost_eq(place.get_rect().end.x, right, 1.0, "растёт влево")
	_icon("phone")
	await wait_process_frames(2)
	assert_false(place.visible)
	_icon("phone")
	await wait_process_frames(2)
	assert_true(place.visible)


## Подпись — под своим значком и не правее ряда.
func test_caption_is_under_the_icon() -> void:
	await wait_process_frames(2)
	for spec: Dictionary in HudIcons.ICONS:
		var control: Button = _hud().icons.button(str(spec["id"]))
		control.mouse_entered.emit()
		var caption: Rect2 = _hud().icons.caption_rect()
		assert_gte(caption.position.y, control.get_global_rect().end.y, str(spec["id"]))
		assert_lte(caption.end.x, _hud().icons.get_global_rect().end.x + 1.0, str(spec["id"]))
		control.mouse_exited.emit()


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


## Чат остался открытым на убранном телефоне: новое сообщение игрок ещё не видел.
func test_message_to_put_away_phone_stays_unread() -> void:
	Messenger.deliver("msg_test")
	PhoneOverlay.open_chat("roommate")
	assert_eq(Messenger.unread_count(), 0)
	PhoneOverlay.close()
	Messenger.deliver("msg_test")
	assert_eq(Messenger.unread_count(), 1)
