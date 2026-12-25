extends GutTest
## Экран своего ПК при выключении, загрузке и установке системы с флешки (шаг 7.5): виден, пока
## идут минуты под полоской; «Выключить» в меню системного блока прерывает загрузку и установку.

const FLASH: String = "item_flash_backup"


func before_each() -> void:
	GameState.reset()
	Clock.configure({"real_seconds_per_minute": 4, "program_speedup": 3, "program_min_minutes": 2})
	Clock.start()


func after_each() -> void:
	PcPower.abort_boot()
	Clock.stop()
	Clock.reload_config()


func _wait_until_done() -> void:
	for i: int in 400:
		if not Clock.is_fast_forwarding():
			break
		Clock.tick(0.5)
	BootOverlay._process(0.0)


func test_boot_screen_shows_while_booting() -> void:
	PcPower.shut_down()
	assert_eq(BootOverlay.mode(), BootOverlay.SHUTDOWN, "завершение работы")
	_wait_until_done()
	assert_eq(BootOverlay.mode(), "", "выключился — экрана нет")
	PcPower.power_on()
	assert_eq(BootOverlay.mode(), BootOverlay.BOOT)
	_wait_until_done()
	assert_true(PcPower.is_on())
	assert_eq(BootOverlay.mode(), "", "загрузился — экрана нет")


func test_install_screen_and_power_off() -> void:
	Inventory.give(FLASH)
	Room.insert(Inventory.first_uid(FLASH), Filesystem.for_node(Network.HOME_ID))
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_OLD)
	PcPower.shut_down()
	_wait_until_done()
	PcPower.power_on()
	assert_eq(BootOverlay.mode(), BootOverlay.INSTALL, "флешка в гнезде — установка")
	assert_string_contains((BootOverlay.find_child("Text", true, false) as RichTextLabel).text, "USB")
	PcSwitch.turn_off()
	BootOverlay._process(0.0)
	assert_eq(BootOverlay.mode(), "", "выключил питание — экран погас")
	assert_false(PcPower.is_on())
	assert_eq(Room.os_level(), Terminal.OS_OLD, "ничего не поставлено")


## Флешку вынули посреди установки: на мониторе сразу ошибка, а не полоска.
func test_pulled_flash_shows_the_error_on_the_monitor() -> void:
	var room: Control = _desk()
	Inventory.give(FLASH)
	Room.insert(Inventory.first_uid(FLASH), Filesystem.for_node(Network.HOME_ID))
	PcPower.shut_down()
	_wait_until_done()
	PcPower.power_on()
	Clock.tick(5.0)
	Room.eject()
	BootOverlay._process(0.0)
	assert_eq(BootOverlay.mode(), BootOverlay.FAILED)
	assert_string_contains(BootOverlay._error.text(), "interrupted")
	assert_false(BootOverlay._error.text().contains("fatal error"), "не тот экран, что у старой ОС")
	_leave_desk(room)


# --- Загрузка в комнате: монитор, ошибка, клик по монитору -------------------------------

var _scene_before: Node


func _desk() -> Control:
	Locations.enter("loc_room_desk")
	var room: Control = (load(Screens.ROOM) as PackedScene).instantiate() as Control
	get_tree().root.add_child(room)
	_scene_before = get_tree().current_scene
	get_tree().current_scene = room
	return room


func _leave_desk(room: Control) -> void:
	get_tree().current_scene = _scene_before
	room.free()
	BootOverlay._process(0.0)


func _boot_old() -> void:
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_OLD)
	GameState.set_var(PcPower.VAR_POWER, PcPower.OFF)
	PcPower.power_on()


func test_failed_boot_leaves_the_error_on_the_monitor() -> void:
	var room: Control = _desk()
	_boot_old()
	assert_eq(BootOverlay.mode(), BootOverlay.BOOT, "сначала обычная загрузка")
	assert_true(BootOverlay.on_monitor())
	_wait_until_done()
	assert_eq(BootOverlay.mode(), BootOverlay.FAILED, "потом ошибка — там же")
	assert_true(BootOverlay.on_monitor())
	assert_false(DialogueManager.is_active())
	var text: String = (BootOverlay.find_child("BootError", true, false) as BootErrorScreen).text()
	assert_string_contains(text, "Boot aborted")
	assert_false(text.contains("help"), "подсказки нет: вводить некуда")
	Locations.enter("loc_corridor")
	BootOverlay._process(0.0)
	assert_eq(BootOverlay.mode(), "", "в коридоре монитора нет")
	Locations.enter("loc_room")
	BootOverlay._process(0.0)
	assert_eq(BootOverlay.mode(), BootOverlay.FAILED, "вернулся — ошибка на месте")
	_leave_desk(room)
	assert_eq(BootOverlay.mode(), "", "вне комнаты экрана нет")


## Меню паузы и то, что из него открыто, — над экраном ПК на мониторе (баг разработчика 25.12.2026).
func test_pause_menu_is_above_the_monitor() -> void:
	var room: Control = _desk()
	_boot_old()
	_wait_until_done()
	var pause: PauseMenu = room.call("pause_menu") as PauseMenu
	pause.open()
	assert_gt((pause.get_canvas_layer_node() as CanvasLayer).layer, BootOverlay.layer)
	pause.open_load()
	assert_eq((pause._over as Control).get_canvas_layer_node(), pause.get_canvas_layer_node())
	pause.close()
	_leave_desk(room)


func test_click_on_monitor_while_booting_opens_it_large() -> void:
	var opened: Array[bool] = []
	var usual: Callable = BootOverlay.enter_pc
	BootOverlay.enter_pc = func() -> void: opened.append(PcPower.is_on())
	var room: Control = _desk()
	_boot_old()
	room.call("click", "monitor")
	assert_true(BootOverlay.is_seated())
	assert_false(BootOverlay.on_monitor(), "на весь экран")
	assert_true(PcPower.is_booting(), "загрузка идёт дальше")
	_wait_until_done()
	assert_eq(opened, [true] as Array[bool], "загрузка кончилась — открылся стол, один раз")
	BootOverlay._hide()
	BootOverlay.enter_pc = usual
	_leave_desk(room)


## Перезагрузка со стола: от экрана загрузки можно отойти (кнопку питания с него убрали, 25.12.2026).
func test_leave_button_while_rebooting_at_the_desk() -> void:
	_scene_before = get_tree().current_scene
	var desktop: Desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	get_tree().root.add_child(desktop)
	get_tree().current_scene = desktop
	PcPower.reboot()
	var leave: Button = BootOverlay.find_child("StandUp", true, false) as Button
	BootOverlay._process(0.0)
	assert_false(leave.visible, "ещё выключается")
	while Clock.is_fast_forwarding() and Clock.fast_progress() < 0.6:
		Clock.tick(0.2)
	BootOverlay._process(0.0)
	assert_true(PcPower.is_booting())
	assert_true(leave.visible)
	leave.pressed.emit()
	await wait_until(func() -> bool: return get_tree().current_scene != null and not get_tree().current_scene is Desktop, 3.0)
	var room: Node = get_tree().current_scene
	assert_true(room.has_method("monitor_screen_quad"), "в комнате")
	assert_true(PcPower.is_booting(), "загрузка идёт дальше")
	_wait_until_done()
	assert_true(PcPower.is_on())
	Desktop.discard_kept()
	get_tree().current_scene = _scene_before
	room.free()


func test_stand_up_while_booting_returns_to_the_room() -> void:
	var room: Control = _desk()
	_boot_old()
	room.call("click", "monitor")
	BootOverlay.stand_up()
	_wait_until_done()
	assert_eq(BootOverlay.mode(), BootOverlay.FAILED)
	assert_true(BootOverlay.on_monitor())
	_leave_desk(room)


func test_old_os_screen_has_no_terminal_but_broken_file_does() -> void:
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_OLD)
	var desktop: Desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child_autofree(desktop)
	assert_true(desktop.is_emergency())
	assert_null(desktop._emergency.find_child("*TerminalView*", true, false))
	assert_not_null(desktop._emergency.find_child("BackToRoom", true, false))
	assert_false(bool(Room.monitor(Filesystem.for_node(Network.HOME_ID))["console"]))
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_NORMAL)
	Filesystem.for_node(Network.HOME_ID).remove("/sys", "x-server.sys", true, true)
	assert_true(bool(Room.monitor(Filesystem.for_node(Network.HOME_ID))["console"]))
