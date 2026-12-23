extends Node
## Инвентарь, меню системного блока и гнездо USB в настоящем окне, клики — событиями мыши:
##   godot --path . res://tools/shot_inventory.tscn -- [fhd]
## Проходит кусок дня 1: включить ПК с ошибкой, флешка, установка, вынуть. Кладёт tools/out/inventory/<что>.png
## и печатает, что ожидалось. Свои сейвы не трогать — запускать с другой папкой APPDATA.

const OUT: String = "res://tools/out/inventory/"
const FLASH: String = "item_flash_backup"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	root.borderless = true
	root.mouse_passthrough = true
	root.size = Vector2i(1920, 1080) if OS.get_cmdline_user_args().has("fhd") else Vector2i(1280, 720)
	GameStart.begin()
	_drain()
	Locations.enter("loc_room")
	_drain()
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(1.0)
	_check("этап «Включить ПК»", _stage() == "pc")
	InventoryOverlay.open()
	await _shot("empty")
	InventoryOverlay.close()
	Locations.enter("loc_room_desk")
	await _wait(1.0)
	await _object("system_block")
	_check("меню открыто, инвентаря нет", InventoryOverlay.pc_menu.visible and not InventoryOverlay.is_open())
	_move(_center(InventoryOverlay.pc_menu.row("Power")))
	await _shot("menu")
	await _click(_center(InventoryOverlay.pc_menu.row("Parts")))
	_check("«Детали» не нажимаются", not InventoryOverlay.is_open())
	# Меню встаёт у настоящего курсора — мимо него берём точку сбоку.
	var menu: Rect2 = (InventoryOverlay.pc_menu.row("Usb") as Control).get_global_rect()
	await _click(Vector2(menu.position.x - 60 if menu.position.x > 100 else menu.end.x + 60, menu.position.y))
	_check("клик мимо закрыл меню", not InventoryOverlay.is_case_open())
	await _power()
	_check("ПК включён", PcPower.is_on())
	await _shot("pc_error")
	await _object("monitor")
	await _wait(0.8)
	_drain()
	_check("этап «Спросить»", _stage() == "ask")
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(0.8)
	DialogueManager.request("dlg_day1_usb")
	_drain()
	await _wait(0.8)
	_check("этап «Установить», флешка у героя", _stage() == "install" and Inventory.has(FLASH))
	Inventory.add(Inventory.HERO, "food_noodles")
	Inventory.add(Inventory.HERO, "drink_energy")
	Inventory.add(Inventory.HERO, "item_book_test_1")
	InventoryOverlay.open()
	await _wait(0.1)
	_move(_center(InventoryOverlay.slot(Inventory.HERO, 0)))
	await _wait(1.2)
	await _shot("items")
	await _click(_center(InventoryOverlay.slot(Inventory.HERO, 0)))
	await _shot("item_menu")
	await _click(_center(InventoryOverlay.slot(Inventory.HERO, 3)))
	_check("клик по другой вещи — сразу её меню", InventoryOverlay.detail("Rename") != null and InventoryOverlay.slot(Inventory.HERO, 3).button_pressed)
	InventoryOverlay.close()
	await _object("system_block")
	await _click(_center(InventoryOverlay.pc_menu.row("Usb")))
	await _shot("usb")
	await _drag(_center(InventoryOverlay.slot(Inventory.HERO, 0)), _center(InventoryOverlay.usb_panel.cell()), "usb_drag")
	_check("перетащил — вставлена", not Room.inserted().is_empty())
	await _click(_center(InventoryOverlay.usb_panel.cell()))
	await _click(_center(InventoryOverlay.detail("Eject")))
	_check("вынул кнопкой, этап прежний", Room.inserted().is_empty() and _stage() == "install")
	await _click(_center(InventoryOverlay.slot(Inventory.HERO, 3)))
	await _click(_center(InventoryOverlay.detail("Insert")))
	await _shot("usb_in")
	_check("вставил кнопкой", not Room.inserted().is_empty())
	InventoryOverlay.close()
	await _object("system_block")
	await _shot("menu_on")
	InventoryOverlay.close()
	await _power()
	_check("ПК выключен", not PcPower.is_on())
	await _power()
	_drain()
	_check("система установлена, этап «Вынуть»", _stage() == "eject" and Room.os_level() == Terminal.OS_NORMAL)
	await _wait(0.8)
	await _object("system_block")
	await _click(_center(InventoryOverlay.pc_menu.row("Usb")))
	await _click(_center(InventoryOverlay.usb_panel.cell()))
	await _click(_center(InventoryOverlay.detail("Eject")))
	await _wait(0.3)
	_drain()
	_check("этап «Вернуть флешку»", _stage() == "return_usb")
	await _wait(0.8)
	await _shot("after")
	InventoryOverlay.close()
	Inventory.add(Inventory.FRIDGE, "food_lunch")
	Inventory.add(Inventory.FRIDGE, "drink_energy")
	Inventory.add(Inventory.FRIDGE, "drink_coffee")
	InventoryOverlay.open(Inventory.FRIDGE)
	await _wait(0.1)
	await _click(_center(InventoryOverlay.slot(Inventory.HERO, 0)))
	await _shot("fridge")
	await _click(_center(InventoryOverlay.detail("Move")))
	_check("лапша в холодильнике", Inventory.count("food_noodles", Inventory.FRIDGE) == 1)
	await _drag(_center(InventoryOverlay.slot(Inventory.FRIDGE, 0)), _center(InventoryOverlay.slot(Inventory.HERO, 5)), "fridge_drag")
	_check("обед перетащен в инвентарь", Inventory.count("food_lunch", Inventory.HERO) == 1)
	InventoryOverlay.open(Inventory.STORAGE)
	await _wait(0.1)
	await _click(_center(InventoryOverlay.slot(Inventory.HERO, 1)))
	await _click(_center(InventoryOverlay.detail("Rename")))
	await _shot("rack_rename")
	await _click(_center(InventoryOverlay.item_menu.row("RenameCancel")))
	await _click(_center(InventoryOverlay.slot(Inventory.HERO, 1)))
	await _click(_center(InventoryOverlay.detail("Move")))
	_check("книга на стеллаже", Inventory.count("item_book_test_1", Inventory.STORAGE) == 1)
	get_tree().quit()


func _stage() -> String:
	return GameState.get_quest_stage("main_settling")


func _unit() -> float:
	return RoomHud.unit_for(get_viewport().get_visible_rect().size)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["ок  " if ok else "ОШИБКА", what])
	if not ok:
		get_tree().quit(1)


func _drain() -> void:
	while DialogueManager.is_active():
		if DialogueManager.current.has_input():
			DialogueManager.submit("Макс")
		elif DialogueManager.current.has_choices():
			DialogueManager.choose(0)
		else:
			DialogueManager.advance()


## Питание — через меню мышью; заставка идёт в реальном времени.
func _power() -> void:
	var was: bool = PcPower.is_on()
	await _object("system_block")
	await _click(_center(InventoryOverlay.pc_menu.row("Power")))
	for i: int in 900:
		await _wait(0.1)
		if PcPower.is_on() != was and not PcPower.is_booting() and not Clock.is_fast_forwarding():
			break
	await _wait(0.5)


func _object(id: String) -> void:
	var button: Button = get_tree().current_scene.call("object_button", id) as Button
	# Кнопка по маске занимает весь кадр: сам предмет — занятый прямоугольник маски (она 1280×720).
	var at: Vector2 = _center(button)
	if button is MaskButton:
		var used: Rect2 = (button as MaskButton).used_rect()
		at = button.get_global_rect().position + used.get_center() * button.size.x / 1280.0
	await _click(at)


func _center(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _move(at: Vector2, held: bool = false) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = Vector2(20, 0)
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	get_viewport().push_input(event, true)


func _button(at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)


func _click(at: Vector2) -> void:
	_move(at)
	_button(at, true)
	await get_tree().process_frame
	_button(at, false)
	await _wait(0.2)


func _drag(from: Vector2, to: Vector2, file: String) -> void:
	_move(from)
	_button(from, true)
	for i: int in 5:
		_move(from.lerp(to, (i + 1) / 5.0), true)
		await get_tree().process_frame
	await _shot(file)
	_button(to, false)
	await _wait(0.2)


func _shot(file: String) -> void:
	for i: int in 4:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png("%s%s.png" % [OUT, file])
