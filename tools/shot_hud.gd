extends Node
## Экранный интерфейс комнаты и диалога в настоящем окне, клики — событиями мыши:
##   godot --path . res://tools/shot_hud.tscn -- [big | fhd] [notices]
## `big` — 2560×1440 с масштабом 150 %, как у разработчика; `fhd` — 1920×1080; без слова — 1280×720.
## `notices` — только облачко уведомления и подсказки о вещах.
## Кладёт tools/out/hud/<размер>_<что>.png и печатает, что ожидалось. Свои сейвы не трогать — запускать с
## другой папкой APPDATA.

const OUT: String = "res://tools/out/hud/"

var _size: String = "hd"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	root.borderless = true
	# Настоящая мышь разработчика окно не трогает: сдвинутая между нажатием и отпусканием, она срывала клик.
	root.mouse_passthrough = true
	root.size = Vector2i(1280, 720)
	if OS.get_cmdline_user_args().has("big"):
		_size = "big"
		root.size = Vector2i(2560, 1440)
		root.content_scale_factor = 1.5
	elif OS.get_cmdline_user_args().has("fhd"):
		_size = "fhd"
		root.size = Vector2i(1920, 1080)
	GameState.reset()
	Clock.reset_pauses()
	GameState.minute = 21 * 60
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(1.5)
	if OS.get_cmdline_user_args().has("notices"):
		await _notices()
		get_tree().quit()
		return
	await _room()
	await _phone()
	await _dialogue()
	await _history()
	get_tree().quit()


## Комната и вид на ПК без разговора, подпись значка под мышью, счётчик непрочитанного.
func _room() -> void:
	Effects.apply({"unlock_quest": "side_first_job"})
	await _wait(0.3)
	await _shot("room")
	# Длинное название и крупная сумма: плашки растут влево.
	_hud().place.show_place("Кухня-гостиная в квартире на Садовой")
	GameState.add_money(125000)
	await _wait(0.2)
	await _shot("long_place")
	GameState.add_money(-125000)
	_hud().place.show_place("Комната")
	await _wait(0.2)
	await _shot("room_again")
	_hover("JournalIcon")
	await _wait(0.2)
	await _shot("caption")
	_hover("Map")
	await _wait(0.2)
	await _shot("caption_map")
	Locations.enter("loc_room_desk")
	await _wait(6.0)
	await _shot("desk")
	_check("интерфейс сам не пропал", _hud().modulate.a == 1.0)


func _phone() -> void:
	Messenger.deliver("msg_test")
	await _wait(0.3)
	await _shot("message")
	Mailbox.deliver("mail_job_1")
	await _wait(0.4)
	await _shot("mail")
	var bubble: Rect2 = PhoneOverlay.banner().get_global_rect()
	await _click(bubble.get_center())
	await _wait(0.5)
	_check("клик по облачку письма — почта", PhoneOverlay.current_app() == "mail")
	PhoneOverlay.close()
	await _wait(0.5)
	await _press("PhoneIcon")
	await _wait(0.5)
	_check("телефон открыт значком", PhoneOverlay.is_open())
	await _shot("phone")
	await _press("PhoneIcon")
	await _wait(0.5)
	_check("и убран им же", not PhoneOverlay.frame.visible)
	await _press("JournalIcon")
	await _wait(0.5)
	_check("журнал — «Задачи»", PhoneOverlay.current_app() == "tasks")
	await _shot("journal")
	await _press("JournalIcon")
	await _press("InventoryIcon")
	_check("инвентарь открыт", InventoryOverlay.is_open())
	await _shot("inventory")
	await _press("InventoryIcon")
	await _press("Menu")
	_check("меню игры открыто", Clock.is_paused_by(PauseMenu.PAUSE_REASON))
	(get_tree().current_scene.call("pause_menu") as PauseMenu).close()


## Облачко сообщения и письма, подсказки о вещах в комнате и в разговоре, уведомление после разговора.
func _notices() -> void:
	Messenger.deliver("msg_test")
	await _wait(0.4)
	await _shot("message")
	await _click(PhoneOverlay.banner().get_global_rect().get_center())
	await _wait(0.5)
	_check("клик по облачку — чат", PhoneOverlay.current_app() == "messages")
	PhoneOverlay.close()
	await _wait(0.4)
	Mailbox.deliver("mail_job_1")
	await _wait(0.06)
	await _shot("mail_slide")
	await _wait(0.6)
	await _shot("mail")
	await _click(PhoneOverlay.banner().get_global_rect().get_center())
	await _wait(0.5)
	_check("клик по облачку письма — почта", PhoneOverlay.current_app() == "mail")
	PhoneOverlay.close()
	await _wait(0.4)
	Effects.apply({"give_item": "item_book_test_1"})
	Effects.apply({"give_item": "item_book_test_1"})
	Effects.apply({"notice": "new_location"})
	Effects.apply({"give_item": "item_flash_backup"})
	Effects.apply({"take_item": "item_book_test_1"})
	await _wait(0.5)
	await _shot("items_1")
	await _wait(0.4)
	await _shot("items_2")
	await _wait(1.0)
	await _shot("items_3")
	await _wait(5.0)
	_check("подсказки ушли сами", ItemNotices.shown_texts().is_empty())
	DialogueManager.request("dlg_day1_usb")
	DialogueOverlay.set_speed(0.0)
	DialogueOverlay.show_node()
	await _settle()
	for i: int in 60:
		if DialogueManager.current.node_id == "l23":
			break
		DialogueManager.advance()
		await get_tree().process_frame
	_check("дошли до выдачи флешки", DialogueManager.current.node_id == "l23")
	await _wait(0.6)
	await _shot("items_dialogue")
	Messenger.deliver("msg_test")
	await _wait(0.3)
	_check("в разговоре облачка нет", not PhoneOverlay.banner().visible)
	while DialogueManager.is_active():
		DialogueManager.advance()
		await get_tree().process_frame
	await _wait(1.0)
	_check("после разговора облачко есть", PhoneOverlay.banner().visible)
	await _shot("message_after")


func _dialogue() -> void:
	DialogueManager.request("dlg_day1_usb")
	DialogueOverlay.set_speed(0.0)
	DialogueOverlay.show_node()
	await _settle()
	await _click(Vector2(60, 60))
	await _settle()
	_check("в разговоре интерфейс спрятан", not _hud().visible)
	await _shot("dialogue")
	await _press("DialogueMenu")
	_check("меню из окна диалога", DialogueOverlay.pause_menu().visible)
	await _shot("dialogue_menu")
	DialogueOverlay.pause_menu().close()
	DialogueManager.drop()
	await _wait(0.8)
	_check("после разговора вернулся", _hud().modulate.a == 1.0)


func _hud() -> RoomHud:
	return get_tree().current_scene.call("hud") as RoomHud


func _hover(node_name: String) -> void:
	var at: Vector2 = (get_tree().root.find_child(node_name, true, false) as Control).get_global_rect().get_center()
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)


## Клик мимо истории закрывает её, следующий листает.
func _history() -> void:
	DialogueManager.request("dlg_day1_usb")
	DialogueOverlay.set_speed(0.0)
	DialogueOverlay.show_node()
	await _settle()
	var at: String = DialogueManager.current.node_id
	await _press("History")
	await _shot("history")
	_check("история открыта", DialogueOverlay.journal_visible())
	await _click(Vector2(60, 60))
	_check("клик мимо закрыл историю", not DialogueOverlay.journal_visible())
	_check("реплика прежняя", DialogueManager.current.node_id == at)
	await _press("History")
	await _press("History")
	_check("клик по панели под историей только закрыл её", not DialogueOverlay.journal_visible() and DialogueManager.current.node_id == at)
	await _click(Vector2(60, 60))
	_check("следующий клик листает", DialogueManager.current.node_id != at)
	DialogueManager.drop()
	await _wait(0.3)


func _settle() -> void:
	while not DialogueOverlay.is_settled():
		await _wait(0.05)
	await _wait(0.8)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["ок    " if ok else "ОШИБКА", what])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _press(node_name: String) -> void:
	var button: Control = get_tree().root.find_child(node_name, true, false) as Control
	if button == null or not button.is_visible_in_tree():
		_check("кнопка %s видна" % node_name, false)
		return
	await _click(button.get_global_rect().get_center())
	await _wait(0.2)


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + "%s_%s.png" % [_size, what])
