extends GutTest
## Экраны M0.5 собираются и находят свои узлы.
##
## Зачем интеграционный тест на такую мелочь: сцены написаны руками, а скрипты обращаются
## к узлам по путям (`$Rows/NewGame`). Опечатка в пути не ломает ни парсинг, ни валидатор —
## она падает только при запуске. Этот тест ловит её headless.


var _outage_path: String = CityOutage.path


# Отметка разработчика (`outage 1`) не должна менять город в тестах.
func before_all() -> void:
	CityOutage.path = "user://test_city_outage"
	CityOutage.turn(false)


func after_all() -> void:
	CityOutage.turn(false)
	CityOutage.path = _outage_path


func after_each() -> void:
	DialogueManager.clear()


func _open(path: String) -> Node:
	var scene: PackedScene = load(path) as PackedScene
	assert_not_null(scene, "сцена загружается: " + path)
	var node: Node = scene.instantiate()
	add_child_autofree(node)
	return node


func test_main_menu_has_all_buttons() -> void:
	var menu: Node = _open(Screens.MAIN_MENU)
	for button_name: String in ["NewGame", "Continue", "Load", "Settings", "About", "Quit"]:
		var button: Button = menu.get_node_or_null("Rows/" + button_name) as Button
		assert_not_null(button, "кнопка на месте: " + button_name)


func test_continue_is_first_and_one_item_is_lit() -> void:
	var menu: Node = _open(Screens.MAIN_MENU)
	var items: Array = menu.get_node("Rows").get_children().filter(func(n: Node) -> bool: return n is Button)
	assert_eq((items[0] as Button).name, &"Continue")
	(menu.get_node("Rows/Settings") as Button).mouse_entered.emit()
	assert_true((menu.get_node("Rows/Settings") as Button).has_focus(), "мышь переносит выбор")
	assert_false((menu.get_node("Rows/NewGame") as Button).has_focus())


func test_settings_are_grouped_and_fields_line_up() -> void:
	var screen: Node = _open(Screens.SETTINGS)
	await wait_process_frames(2)
	var order: PackedStringArray = []
	for row: Node in screen.get_node("Rows").get_children():
		order.append(row.name)
	assert_eq(", ".join(order), "Title, GameSection, TextSpeedRow, DisplaySection, ResolutionRow, Fullscreen, ScaleRow, MenuAnimation, "
		+ "SoundSection, VolumeRow, MusicRow, SoundsRow, InterfaceRow, TextSound, Spacer, Back")
	var left: float = (screen.get_node("Rows/ResolutionRow/Resolution") as Control).global_position.x
	for path: String in ["TextSpeedRow/TextSpeed", "ScaleRow/Scale", "VolumeRow/Volume", "MusicRow/Volume", "SoundsRow/Volume", "InterfaceRow/Volume"]:
		assert_almost_eq((screen.get_node("Rows/" + path) as Control).global_position.x, left, 1.0, path)


func test_menu_panel_fills_left_side_and_holds_rows() -> void:
	for path: String in [Screens.MAIN_MENU, Screens.SETTINGS, Screens.ABOUT]:
		var screen: Control = _open(path) as Control
		await wait_process_frames(2)
		var panel: Rect2 = (screen.get_node("MenuPanel") as Control).get_global_rect()
		assert_eq(panel.position, Vector2.ZERO, path)
		assert_almost_eq(panel.size.y, screen.get_viewport_rect().size.y, 1.0, path)
		# Экран теста крошечный, поэтому по высоте сверяем с наименьшим окном игры (720).
		var rows: Rect2 = (screen.get_node("Rows") as Control).get_global_rect()
		assert_lt(rows.end.x, panel.end.x, "по ширине помещается: " + path)
		assert_lt(rows.end.y, 720.0, "по высоте помещается: " + path)


func test_menu_city_follows_the_last_save() -> void:
	assert_eq(MenuPanel.city_folder_at(23 * 60), CityBackdrop.FOLDER_NIGHT)
	assert_eq(MenuPanel.city_folder_at(3 * 60), CityBackdrop.FOLDER_NIGHT)
	for hour: int in [8, 14, 20]:
		assert_eq(MenuPanel.city_folder_at(hour * 60), CityBackdrop.FOLDER_MENU, "%d:00 — закат" % hour)
	SaveSystem.dir = "user://test_saves_city"
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	assert_eq(MenuPanel.city_folder(), CityBackdrop.FOLDER_MENU, "сейвов нет — закат")
	Clock.set_time(2, 23 * 60)
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	var night_ready: bool = CityBackdrop.has_set(CityBackdrop.FOLDER_NIGHT)
	assert_eq(MenuPanel.city_folder(), CityBackdrop.FOLDER_NIGHT if night_ready else CityBackdrop.FOLDER_MENU)
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR


func test_menu_shows_dark_city_until_a_game_starts() -> void:
	CityOutage.turn(true)
	var night_ready: bool = CityBackdrop.has_set(CityBackdrop.FOLDER_NIGHT)
	assert_eq(MenuPanel.is_city_dark(), night_ready)
	assert_eq(MenuPanel.city_folder(), CityBackdrop.FOLDER_NIGHT if night_ready else CityBackdrop.FOLDER_MENU)
	var city: CityBackdrop = _open(Screens.MAIN_MENU).find_child("City", true, false) as CityBackdrop
	assert_eq(city.moonlit, night_ready)
	CityOutage.turn(false)
	assert_false(MenuPanel.is_city_dark())


func test_continue_is_disabled_until_saves_exist() -> void:
	# Свой пустой каталог: настоящие сохранения разработчика тест не видит и не трогает.
	SaveSystem.dir = "user://test_saves_menu"
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	var menu: Node = _open(Screens.MAIN_MENU)
	var button: Button = menu.get_node("Rows/Continue") as Button
	assert_true(button.disabled, "сейвов нет — «Продолжить» серая")
	assert_true((menu.get_node("Rows/Load") as Button).disabled)
	GameState.reset()
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	menu = _open(Screens.MAIN_MENU)
	assert_false((menu.get_node("Rows/Continue") as Button).disabled, "есть сейв — можно продолжить")
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR


func test_load_screen_lists_days_and_own_save() -> void:
	SaveSystem.dir = "user://test_saves_menu"
	GameState.reset()
	for day: int in [2, 3, 4, 5]:
		Clock.set_time(day, 8 * 60)
		SaveSystem.save_day()
	Clock.set_time(5, 21 * 60 + 5)
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	var screen: Node = _open(Screens.LOAD)
	var texts: Array = screen.get_node("Rows").get_children().filter(func(n: Node) -> bool:
		return str(n.name).begins_with("Save_")).map(func(n: Node) -> String: return (n as Button).text)
	assert_eq(texts.size(), 4, "три дня и ручное")
	for text: String in ["День 3, 08:00", "День 4, 08:00", "День 5, 08:00", "Своё сохранение: День 5, 21:05"]:
		assert_has(texts, text)
	for save: Dictionary in SaveSystem.list():
		SaveSystem.delete(str(save["slot"]))
	SaveSystem.dir = SaveSystem.DEFAULT_DIR


func test_new_game_lists_four_difficulties() -> void:
	var screen: Node = _open(Screens.NEW_GAME)
	var levels: VBoxContainer = screen.get_node("Rows/Levels") as VBoxContainer
	assert_eq(levels.get_child_count(), 4, "четыре уровня из docs/gameplay/difficulty.md")


func test_new_game_selects_normal_by_default() -> void:
	var screen: Node = _open(Screens.NEW_GAME)
	var levels: VBoxContainer = screen.get_node("Rows/Levels") as VBoxContainer
	var pressed: Array = []
	for child: Node in levels.get_children():
		var button: Button = child as Button
		if button != null and button.button_pressed:
			pressed.append(int(button.get_meta(&"difficulty")))
	assert_eq(pressed, [int(GameState.Difficulty.NORMAL)], "по умолчанию средний, и только он")


func test_new_game_hint_is_filled() -> void:
	var screen: Node = _open(Screens.NEW_GAME)
	var hint: Label = screen.get_node("Rows/Hint") as Label
	assert_false(hint.text.is_empty(), "пояснение к выбранному уровню показано")


func test_settings_screen_shows_current_values() -> void:
	var screen: Node = _open(Screens.SETTINGS)
	var volume: HSlider = screen.get_node("Rows/VolumeRow/Volume") as HSlider
	assert_not_null(volume)
	assert_between(volume.value, 0.0, 1.0)
	var value_label: Label = screen.get_node("Rows/VolumeRow/Value") as Label
	assert_true(value_label.text.ends_with("%"), "громкость подписана процентами")
	assert_not_null(screen.get_node_or_null("Rows/Fullscreen") as CheckButton)
	assert_not_null(screen.get_node_or_null("Rows/TextSound") as CheckButton, "звук набора текста можно выключить")

	var scale: OptionButton = screen.get_node("Rows/ScaleRow/Scale") as OptionButton
	assert_not_null(scale)
	assert_eq(scale.item_count, AppSettings.UI_SCALES.size() + 1, "авто плюс фиксированные")
	assert_eq(scale.get_item_text(0), "Авто")
	assert_gt(scale.selected, -1, "что-то выбрано")

	var resolution: OptionButton = screen.get_node("Rows/ResolutionRow/Resolution") as OptionButton
	assert_not_null(resolution)
	assert_gt(resolution.item_count, 1, "«по размеру окна» плюс хотя бы одно разрешение")
	assert_gt(resolution.selected, -1, "что-то выбрано")
	assert_string_contains(resolution.get_item_text(1), "×", "размер подписан как ширина×высота")


func test_group_slider_plays_a_sample_of_its_group() -> void:
	var screen: Node = _open(Screens.SETTINGS)
	GameSound.played.clear()
	UiSound.clicks = 0
	(screen.get_node("Rows/MusicRow/Volume") as HSlider).value = 0.5
	await wait_seconds(0.3)
	assert_eq(GameSound.played.size() + UiSound.clicks, 0, "музыке образца нет")
	(screen.get_node("Rows/InterfaceRow/Volume") as HSlider).value = 0.5
	await wait_seconds(0.3)
	assert_eq(UiSound.clicks, 1)
	for value: float in [0.7, 0.6, 0.5]:
		(screen.get_node("Rows/SoundsRow/Volume") as HSlider).value = value
	await wait_seconds(0.3)
	assert_eq(Array(GameSound.played), ["door"], "ползунок остановился — образец один")
	assert_eq((screen.get_node("Rows/SoundsRow/Value") as Label).text, "50%")
	for row: String in ["MusicRow", "InterfaceRow", "SoundsRow"]:
		(screen.get_node("Rows/%s/Volume" % row) as HSlider).value = 1.0


func test_about_shows_version() -> void:
	var screen: Node = _open(Screens.ABOUT)
	var text: Label = screen.get_node("Rows/Text") as Label
	assert_string_contains(text.text, "Версия")
	assert_string_contains(text.text, str(ProjectSettings.get_setting("application/config/version")))


func test_every_screen_has_a_way_back() -> void:
	# Экран без выхода — тупик, из которого игрок уходит только Alt+F4.
	for path: String in [Screens.NEW_GAME, Screens.SETTINGS, Screens.ABOUT]:
		var screen: Node = _open(path)
		assert_not_null(screen.get_node_or_null("Rows/Back") as Button, "есть «Назад»: " + path)


func test_desktop_opens() -> void:
	var desktop: Node = _open(Screens.DESKTOP)
	assert_true(desktop is Desktop)


## Сцена в кадре со столом героя (монитор, системный блок).
func _room(location: String = "loc_room_desk") -> Node:
	GameState.reset()
	Locations.enter(location)
	return _open(Screens.ROOM)


func test_game_starts_at_the_bed() -> void:
	GameState.reset()
	var room: Node = _open(Screens.ROOM)
	assert_eq(room.call("title_text"), "Комната", "игра начинается в комнате героя")
	assert_not_null(room.call("object_button", "bed"), "проснулся — общий кадр с кроватью")
	assert_not_null(room.call("object_button", "to_desk"), "к ПК — из общего кадра")
	assert_not_null(room.call("object_button", "back"), "полоса «В коридор» — из общего кадра")
	assert_eq((room.call("object_button", "back") as Button).text, "В коридор")


func test_room_has_its_objects() -> void:
	var room: Node = _room()
	for id: String in ["monitor", "system_block", "back"]:
		assert_not_null(room.call("object_button", id), "на месте: " + id)
	for node_name: String in ["Clock", "Output", "Menu"]:
		assert_not_null(room.find_child(node_name, true, false), "на месте: " + node_name)


func test_room_object_follows_its_rect() -> void:
	var room: Node = _room("loc_room")
	var bed: Button = room.call("object_button", "bed") as Button
	assert_true(bed is MaskButton, "у кровати форма по маске, а не прямоугольник")
	assert_eq(bed.tooltip_text, "Кровать", "подпись — подсказка у курсора, не надпись на кнопке")
	assert_eq(bed.text, "")


## Плашки перехода: «назад» внизу по центру, поворот у своего края, все целиком на экране.
func test_passages_stand_at_their_edges() -> void:
	# Без экрана окно тестов 64×64: плашке нужен настоящий размер.
	var root: Window = get_tree().root
	var was: Vector2i = root.size
	root.size = Vector2i(1280, 720)
	for place: Array in [["loc_room_desk", "back"], ["loc_kitchen", "turn_living"], ["loc_living", "turn_kitchen"]]:
		var room: Control = _room(str(place[0])) as Control
		await wait_process_frames(2)
		var button: PassageButton = room.call("object_button", str(place[1])) as PassageButton
		var rect: Rect2 = button.get_global_rect()
		var screen: Rect2 = room.get_global_rect()
		assert_true(screen.encloses(rect), "%s на экране: %s" % [place[1], rect])
		assert_lt(rect.size.x, screen.size.x * 0.3, "плашка по размеру подписи")
		match str(place[1]):
			"back":
				assert_almost_eq(rect.get_center().x, screen.get_center().x, 1.0)
				assert_gt(rect.position.y, screen.size.y * 0.85)
			"turn_living":
				assert_lt(rect.end.x, screen.size.x * 0.3)
			"turn_kitchen":
				assert_gt(rect.position.x, screen.size.x * 0.7)
	root.size = was


## Идёт разговор — плашки гаснут вместе с интерфейсом комнаты.
func test_passages_hide_during_a_talk() -> void:
	var room: Node = _room()
	DialogueManager.think("Мысль.")
	await wait_process_frames(2)
	assert_false((room.call("object_button", "back") as Button).visible)
	DialogueManager.clear()
	while not DialogueOverlay.is_settled():
		await get_tree().process_frame
	await wait_process_frames(2)
	assert_true((room.call("object_button", "back") as Button).visible)


func test_background_follows_time_of_day() -> void:
	GameState.reset()
	Clock.set_time(1, 12 * 60)
	var room: Node = _open(Screens.ROOM)
	assert_string_contains(str(room.call("background_path")), "bg_room_main_day")
	Clock.set_time(1, 23 * 60)
	EventBus.time_advanced.emit(GameState.minute, 1)
	assert_string_contains(str(room.call("background_path")), "bg_room_main_night")


## Мысль героя, которая сейчас в окне диалога.
func _thought() -> String:
	var run: DialogueRun = DialogueManager.current
	return str(run.node().get("text", "")) if run != null and bool(run.node().get("thought", false)) else ""


func test_system_block_opens_a_menu() -> void:
	var room: Node = _room()
	room.call("click", "system_block")
	assert_false(InventoryOverlay.is_open(), "инвентарь для питания не нужен")
	var menu: SystemBlockMenu = InventoryOverlay.pc_menu
	assert_true(menu.visible)
	assert_true(menu.row("Parts").disabled, "деталей пока нет")
	menu.row("Usb").emit_signal("pressed")
	assert_false(menu.visible)
	assert_true(InventoryOverlay.is_open(), "слева — инвентарь")
	assert_true(InventoryOverlay.is_usb_open(), "справа — гнездо USB")
	(InventoryOverlay.usb_panel.find_child("Close", true, false) as Button).emit_signal("pressed")
	assert_false(InventoryOverlay.is_open(), "закрыл гнездо — закрылся и инвентарь")


func test_room_bed_sleeps_until_alarm() -> void:
	GameState.reset()
	Clock.set_time(1, 22 * 60)
	var room: Node = _open(Screens.ROOM)
	room.call("click", "bed")
	assert_eq(PhoneOverlay.current_app(), "alarm", "кровать — телефон с будильником")
	var alarm: AlarmApp = PhoneOverlay.app_node() as AlarmApp
	assert_true((alarm.find_child("Sleep", true, false) as Button).visible, "у кровати можно спать")
	alarm.set_alarm(9, 0)
	(alarm.find_child("Sleep", true, false) as Button).emit_signal("pressed")
	assert_eq(GameState.day, 2)
	assert_eq(GameState.minute, 9 * 60)
	assert_false(PhoneOverlay.is_open(), "проснулся — телефон убран")
	assert_string_contains(str(room.call("clock_text")), "вс, 5 апреля 09:00")
	assert_string_contains(str(room.call("output_text")), "09:00")


func test_room_fades_in_once_after_pass_out() -> void:
	GameState.reset()
	Locations.enter("loc_kitchen")
	PassOutCurtain.animate = false
	Clock.pause(PassOutCurtain.PAUSE_REASON)
	GameState.set_var(Needs.VAR_WOKE_AFTER_PASS_OUT, true)
	var room: Node = _open(Screens.ROOM)
	PassOutCurtain.animate = true
	assert_false(bool(GameState.get_var_or(Needs.VAR_WOKE_AFTER_PASS_OUT, false)), "проявляется один раз")
	assert_false(Clock.is_paused(), "картинка вернулась — часы снова идут")
	assert_eq(Locations.current(), "loc_room", "упал на кухне — проснулся у себя в комнате")
	assert_eq(room.call("title_text"), "Комната")
	assert_false(str(room.call("output_text")).contains(Clock.format_now()), "время пробуждения герой вслух не называет")


func test_kitchen_fridge_opens_inventory_beside() -> void:
	GameState.reset()
	Inventory.add(Inventory.FRIDGE, "food_noodles")
	Locations.enter("loc_kitchen")
	var room: Node = _open(Screens.ROOM)
	room.call("click", "fridge")
	assert_true(InventoryOverlay.is_open())
	assert_eq(InventoryOverlay.other_container(), Inventory.FRIDGE, "рядом с инвентарём — холодильник")
	InventoryOverlay.close()


func test_usb_window_inserts_flash_and_ejects() -> void:
	_room()
	var noodles: String = Inventory.add(Inventory.HERO, "food_noodles")
	Inventory.give("item_flash_backup")
	var uid: String = Inventory.first_uid("item_flash_backup")
	InventoryOverlay.open_usb()
	var usb: UsbPanel = InventoryOverlay.usb_panel
	assert_true(usb.can_insert({"inventory_uid": uid}), "флешку — в гнездо USB")
	assert_false(usb.can_insert({"inventory_uid": noodles}), "лапшу — нет")
	assert_true(usb.cell().fits(), "флешка выбрана сразу, гнездо светится")
	InventoryOverlay.select(noodles)
	assert_false(usb.cell().fits())
	assert_null(InventoryOverlay.detail("Insert"))
	InventoryOverlay.select(uid)
	InventoryOverlay.detail("Insert").emit_signal("pressed")
	assert_eq(str(Room.inserted().get("kind", "")), "item_flash_backup", "флешка в гнезде ПК")
	assert_eq(Inventory.count("item_flash_backup", Inventory.HERO), 0)
	assert_false(usb.can_insert({"inventory_uid": uid}), "гнездо занято")
	InventoryOverlay.open_usb()
	InventoryOverlay.select(str(Room.inserted()["uid"]))
	InventoryOverlay.detail("Eject").emit_signal("pressed")
	assert_eq(Inventory.count("item_flash_backup", Inventory.HERO), 1, "вынул — снова в инвентаре")
	InventoryOverlay.close()


func test_flash_stays_in_the_pc_when_the_inventory_is_full() -> void:
	_room()
	Inventory.give("item_flash_backup")
	Room.insert(Inventory.first_uid("item_flash_backup"), Filesystem.for_node(Network.HOME_ID))
	for i: int in Inventory.capacity(Inventory.HERO):
		Inventory.add(Inventory.HERO, "food_noodles")
	InventoryOverlay.open_usb()
	InventoryOverlay.select(str(Room.inserted()["uid"]))
	InventoryOverlay.detail("Eject").emit_signal("pressed")
	assert_false(Room.inserted().is_empty())
	assert_string_contains(InventoryOverlay.status_text(), "заполнен")
	InventoryOverlay.close()


func test_flash_dropped_on_system_block() -> void:
	GameState.reset()
	Inventory.give("item_flash_backup")
	Locations.enter("loc_room_desk")
	var room: Node = _open(Screens.ROOM)
	var data: Dictionary = {"inventory_uid": Inventory.first_uid("item_flash_backup")}
	var noodles: Dictionary = {"inventory_uid": Inventory.add(Inventory.HERO, "food_noodles")}
	assert_true(bool(room.call("_can_drop_on_pc", Vector2.ZERO, data)), "флешку на системник — можно")
	assert_false(bool(room.call("_can_drop_on_pc", Vector2.ZERO, noodles)), "лапшу — нет")
	room.call("_drop_on_pc", Vector2.ZERO, data)
	assert_false(Room.inserted().is_empty())


func test_room_hears_the_courier() -> void:
	var room: Node = _room()
	EventBus.order_delivered.emit("food_lunch")
	assert_string_contains(_thought(), "Курьер", "герой дома — слышит курьера здесь")


func test_power_is_in_the_system_block_menu() -> void:
	var room: Node = _room()
	room.call("click", "system_block")
	assert_eq((InventoryOverlay.pc_menu.row("Power").find_child("Title", true, false) as Label).text, "Выключить")
	InventoryOverlay.pc_menu.row("Power").emit_signal("pressed")
	assert_false(PcPower.is_on())
	assert_false(InventoryOverlay.is_case_open(), "меню закрылось")
	room.call("click", "system_block")
	assert_eq((InventoryOverlay.pc_menu.row("Power").find_child("Title", true, false) as Label).text, "Включить")
	InventoryOverlay.pc_menu.row("Power").emit_signal("pressed")
	assert_true(PcPower.is_on())


func test_second_click_closes_the_system_block() -> void:
	var room: Node = _room()
	room.call("click", "system_block")
	room.call("click", "system_block")
	assert_false(InventoryOverlay.is_case_open())


func test_doors_walk_through_the_flat() -> void:
	var room: Node = _room()
	assert_eq((room.call("object_button", "back") as Button).text, "Отойти от ПК")
	(room.call("object_button", "back") as Button).emit_signal("pressed")
	await wait_process_frames(1)
	assert_eq(Locations.current(), "loc_room", "отошёл от стола")
	assert_null(room.call("object_button", "monitor"), "монитор остался в кадре с ПК")
	assert_eq((room.call("object_button", "back") as Button).text, "В коридор", "из общего кадра полоса ведёт в коридор")
	room.call("click", "back")
	assert_eq(room.call("title_text"), "Коридор")
	room.call("click", "door_neighbor")
	assert_string_contains(_thought(), "Закрыто")
	DialogueManager.advance()
	room.call("click", "door_kitchen")
	await wait_process_frames(1)
	assert_eq(room.call("title_text"), "Кухня")
	assert_not_null(room.call("object_button", "fridge"))
	# с порога кухни-гостиной — поворот к дивану и полоса назад в коридор
	room.call("click", "turn_living")
	await wait_process_frames(1)
	assert_eq(room.call("title_text"), "Гостиная")
	room.call("click", "back")
	await wait_process_frames(1)
	assert_eq(room.call("title_text"), "Коридор")
	room.call("click", "door_street")
	assert_eq(room.call("title_text"), "Коридор", "на улицу пока не выйти")
	assert_string_contains(_thought(), "незачем")
	assert_eq(room.call("output_text"), "", "полоски внизу нет")
	DialogueManager.advance()
	assert_false(DialogueManager.is_active())


func test_scene_reopens_where_the_hero_is() -> void:
	GameState.reset()
	Locations.enter("loc_living")
	var room: Node = _open(Screens.ROOM)
	assert_eq(room.call("title_text"), "Гостиная", "загрузили сейв или отошли — та же локация")


func test_room_pause_menu_saves_and_stops_time() -> void:
	GameState.reset()
	SaveSystem.dir = "user://test_saves_pause"
	var room: Node = _open(Screens.ROOM)
	(room.find_child("Menu", true, false) as Button).emit_signal("pressed")
	var menu: PauseMenu = room.pause_menu()
	assert_true(menu.visible)
	assert_true(Clock.is_paused(), "в меню время стоит")
	var load_button: Button = menu.find_child("Load", true, false) as Button
	assert_true(load_button.disabled, "загружать нечего")
	(menu.find_child("Save", true, false) as Button).emit_signal("pressed")
	assert_eq(menu.notice_text(), "Игра сохранена.")
	assert_true(SaveSystem.exists(SaveSystem.SLOT_MANUAL))
	assert_false(load_button.disabled, "есть что загрузить")
	menu.back()
	assert_true(menu.visible, "Esc закрыл сообщение, а не меню")
	await wait_seconds(MenuNotice.FADE_SECONDS + 0.2)
	assert_eq(menu.notice_text(), "")
	(menu.find_child("Continue", true, false) as Button).emit_signal("pressed")
	assert_false(menu.visible)
	assert_false(Clock.is_paused())
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR


## Сохранить нельзя — кнопка неактивна, подсказка одна на все случаи (разработчик, 25.12.2026).
func test_save_is_disabled_while_saving_is_blocked() -> void:
	GameState.reset()
	Clock.reset_pauses()
	Clock.start()
	var menu := PauseMenu.new()
	add_child_autofree(menu)
	var button: Button = menu.find_child("Save", true, false) as Button
	menu.open()
	assert_false(button.disabled)
	assert_eq(button.tooltip_text, "")
	menu.close()
	Clock.fast_forward(30, true)
	menu.open()
	assert_true(button.disabled, "идёт полоска")
	assert_eq(button.tooltip_text, "Сейчас сохранение недоступно")
	menu.close()
	Clock.cancel_fast_forward()
	GameState.set_var(GameEnding.VAR_ENDING, "dlg_x")
	menu.open()
	assert_true(button.disabled, "наступает конец игры")
	menu.close()
	Clock.stop()
	GameState.reset()


## Удачное сообщение уходит само, ошибка ждёт клика; клик достаётся сообщению, а не кнопке под ним.
func test_menu_notice_closes_by_itself_or_by_click() -> void:
	var screen := Control.new()
	add_child_autofree(screen)
	var done: MenuNotice = MenuNotice.show_over(screen, "да", false)
	var error: MenuNotice = MenuNotice.show_over(screen, "нет", true)
	assert_eq(error.mouse_filter, Control.MOUSE_FILTER_STOP)
	await wait_seconds(MenuNotice.SECONDS + MenuNotice.FADE_SECONDS + 0.3)
	assert_false(is_instance_valid(done))
	assert_true(is_instance_valid(error))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	error._gui_input(click)
	await wait_seconds(MenuNotice.FADE_SECONDS + 0.2)
	assert_false(is_instance_valid(error))


func test_menu_panel_fades_over_the_city_only() -> void:
	assert_true(_open(Screens.MAIN_MENU).has_node("MenuPanel/Veil"), "за меню город — панель уходит в прозрачность")
	var paused: Node = (load(Screens.SETTINGS) as PackedScene).instantiate()
	paused.set("in_game", true)
	add_child_autofree(paused)
	assert_false(paused.has_node("MenuPanel/Veil"), "поверх игры панель прежняя, глухая")
