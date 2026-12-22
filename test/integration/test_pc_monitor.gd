extends GutTest
## Экран ПК на мониторе в комнате: герой отошёл — издали видно то, что он оставил (PcScreen,
## PcMonitorView). Картинку проверяет снимок в окне (tools/shot_monitor.gd), здесь — что показано.

var _room: Control
var _scene_before: Node


func before_each() -> void:
	GameState.reset()
	Desktop.discard_kept()


func after_each() -> void:
	if is_instance_valid(_room):
		get_tree().current_scene = _scene_before
		_room.free()
	Desktop.discard_kept()
	await wait_frames(1)


func _enter_room(location: String) -> PcMonitorView:
	Locations.enter(location)
	_room = (load(Screens.ROOM) as PackedScene).instantiate() as Control
	get_tree().root.add_child(_room)
	_scene_before = get_tree().current_scene
	get_tree().current_scene = _room
	return _monitor()


func _monitor() -> PcMonitorView:
	var view: PcMonitorView = _room.find_child("PcMonitor", true, false) as PcMonitorView
	view.refresh()
	return view


func _sit() -> Desktop:
	var desktop: Desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child_autofree(desktop)
	return desktop


func test_left_desktop_is_on_the_monitor_as_it_was() -> void:
	var desktop: Desktop = _sit()
	var window: DesktopWindow = desktop.open_app("terminal")
	desktop.open_app("mail")
	desktop.hide_pc()
	var view: PcMonitorView = _enter_room("loc_room_desk")
	assert_true(view.visible)
	assert_eq(Desktop.kept(), desktop, "тот же стол, а не новый")
	var screen: PcScreen = desktop.get_viewport() as PcScreen
	assert_eq(view.texture.get_rid(), screen.get_texture().get_rid())
	assert_true(screen.live)
	assert_true(window.is_visible_in_tree(), "окна открыты")
	assert_eq(desktop.open_windows().size(), 2)
	assert_eq(screen.size, Vector2i(get_tree().root.get_visible_rect().size), "раскладка как за столом")
	Locations.enter("loc_room")
	assert_true(_monitor().visible, "виден и в общем кадре комнаты")
	Locations.enter("loc_corridor")
	assert_false(_monitor().visible, "в коридоре монитора нет")
	assert_false(screen.live, "и рисовать его незачем")


func test_monitor_shows_a_desktop_nobody_opened_yet() -> void:
	var view: PcMonitorView = _enter_room("loc_room_desk")
	assert_true(view.visible, "загрузил сейв, ПК включён — на мониторе стол")
	assert_not_null(Desktop.kept())
	assert_false(Desktop.kept().at_pc())
	assert_true(PhoneOverlay.is_available(), "телефон остаётся у комнаты")
	assert_false(Desktop.pc_sound_on())


func test_power_off_clears_the_monitor() -> void:
	_enter_room("loc_room_desk")
	PcPower.shut_down()
	assert_false(_monitor().visible)
	assert_null(Desktop.kept(), "стол закрыт вместе с ПК")
	PcPower.power_on()
	assert_true(_monitor().visible, "загрузился — свежий стол")


func test_message_on_the_monitor_is_not_read() -> void:
	var desktop: Desktop = _sit()
	var window: DesktopWindow = desktop.open_app("messenger")
	assert_true(desktop.is_reading_messages())
	desktop.hide_pc()
	assert_true(window.is_visible_in_tree())
	assert_false(desktop.is_reading_messages(), "чат на мониторе виден, но его никто не читает")
	desktop.show_pc()
	assert_true(desktop.is_reading_messages())


func test_game_hud_is_not_a_part_of_the_pc_screen() -> void:
	var desktop: Desktop = _sit()
	var hud: Control = desktop.find_child("GameHud", true, false) as Control
	assert_true(hud.visible)
	desktop.hide_pc()
	assert_false(hud.visible)
	desktop.show_pc()
	assert_true(hud.visible)


func test_login_waits_for_the_hero() -> void:
	GameState.set_var(Terminal.VAR_OS, "hacker")
	GameState.set_var(PcPassword.VAR_PASSWORD, "lisa")
	GameState.set_var(PcPassword.VAR_LOGIN_PENDING, true)
	_enter_room("loc_room_desk")
	var desktop: Desktop = Desktop.kept()
	await wait_seconds(0.9)
	assert_not_null(desktop.login_screen(), "без героя пароль не печатается")
	assert_true(PcPassword.login_pending())
	desktop.show_pc()
	assert_false(PcPassword.login_pending())
	await wait_seconds(1.0)
	assert_null(desktop.login_screen(), "сел — вошёл")
	desktop.free()


func test_broken_system_left_with_a_console_stays_on_the_monitor() -> void:
	Filesystem.for_node(Network.HOME_ID).remove("/sys", "x-server.sys", true, true)
	var desktop: Desktop = _sit()
	assert_true(desktop.is_emergency())
	desktop.hide_pc()
	var view: PcMonitorView = _enter_room("loc_room_desk")
	BootOverlay._process(0.0)
	assert_true(view.visible)
	assert_eq(BootOverlay.mode(), "", "на мониторе консоль, а не строки ошибки поверх неё")


func test_system_that_did_not_boot_is_left_to_the_boot_screen() -> void:
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_OLD)
	var view: PcMonitorView = _enter_room("loc_room_desk")
	BootOverlay._process(0.0)
	assert_false(view.visible)
	assert_null(Desktop.kept())
	assert_eq(BootOverlay.mode(), BootOverlay.FAILED)
