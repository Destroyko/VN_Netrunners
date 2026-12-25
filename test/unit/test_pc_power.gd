extends "res://test/unit/terminal_fixture.gd"
## PcPower: выключить, включить, перезагрузить свой ПК — одно правило для меню стола, кнопки в
## комнате и `reboot` (docs/gameplay/hacking.md, «Комната»).

var _changes: Array[bool] = []


func before_each() -> void:
	super.before_each()
	_changes.clear()
	EventBus.pc_power_changed.connect(_on_power)


func after_each() -> void:
	EventBus.pc_power_changed.disconnect(_on_power)


func _on_power(on: bool) -> void:
	_changes.append(on)


func test_pc_is_on_in_a_new_game() -> void:
	assert_true(PcPower.is_on())


func test_shut_down_and_power_on() -> void:
	PcPower.shut_down()
	assert_false(PcPower.is_on())
	assert_eq(_changes, [false] as Array[bool])
	PcPower.power_on()
	assert_true(PcPower.is_on())
	assert_eq(_changes, [false, true] as Array[bool], "загрузка — сигнал стола собраться заново")


func test_shut_down_drops_connection_like_dc() -> void:
	enter("node_training_pc")
	assert_true(t.session.has_connection())
	var report: Dictionary = PcPower.shut_down()
	assert_eq(str(report["node"]), "node_training_pc")
	assert_false(t.session.has_connection(), "выключил — связь оборвана")
	assert_signal_emitted(EventBus, "node_disconnected", "как dc: заметность за следы посчитается")


func test_shut_down_stops_background_tasks() -> void:
	t.home_fs().put_file("/home/downloads/arhiv.enc", {"encrypted": true, "decrypted": {"name": "x.txt", "text": "x"}})
	BackgroundTasks.start_decrypt("/home/downloads/arhiv.enc")
	assert_eq(int(PcPower.shut_down()["stopped"]), 1)
	assert_eq(BackgroundTasks.tasks().size(), 0)


func test_boot_takes_time_and_applies_theme() -> void:
	t.home_fs().put_file("/sys/theme.sys", {"system": true, "file_id": "theme_corp"})
	PcPower.shut_down()
	var before: int = Clock.total_minutes()
	var report: Dictionary = PcPower.power_on()
	assert_eq(Clock.total_minutes() - before, int((DataLoader.balance()["pc"] as Dictionary)["boot_minutes"]))
	assert_true(bool(report["theme_changed"]))


func test_power_state_is_saved() -> void:
	PcPower.shut_down()
	var saved: Dictionary = GameState.to_dict()
	GameState.reset()
	GameState.from_dict(saved)
	assert_false(PcPower.is_on())


func test_terminal_reboot_goes_through_pc_power() -> void:
	run("reboot")
	assert_true(PcPower.is_on(), "перезагрузка — снова включён")
	assert_eq(_changes, [false, true] as Array[bool])


# --- Установка с резервной флешки (шаг 7.5) --------------------------------------------

const FLASH: String = "item_flash_backup"


func _home() -> Filesystem:
	return Filesystem.for_node(Network.HOME_ID)


func _old_os_with_flash_inserted() -> void:
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_OLD)
	Inventory.give(FLASH)
	assert_true(bool(Room.insert(Inventory.first_uid(FLASH), _home())["ok"]))


func test_inserting_the_flash_installs_nothing() -> void:
	_old_os_with_flash_inserted()
	assert_eq(Room.os_level(), Terminal.OS_OLD, "вставка сама ничего не ставит")


func test_power_on_with_the_flash_installs_the_system() -> void:
	_old_os_with_flash_inserted()
	PcPower.shut_down()
	var before: int = Clock.total_minutes()
	var report: Dictionary = PcPower.power_on()
	assert_true(bool(report.get("installed", false)))
	assert_eq(Room.os_level(), Terminal.OS_NORMAL)
	assert_eq(Clock.total_minutes() - before, PcPower.install_minutes(), "установка — 30 минут")
	assert_true(PcPower.is_on())


func test_forgotten_flash_installs_again_on_every_boot() -> void:
	_old_os_with_flash_inserted()
	PcPower.reboot()
	var report: Dictionary = PcPower.reboot()
	assert_true(bool(report.get("installed", false)), "флешку не вынули — снова установка")
	Room.eject()
	assert_false(bool(PcPower.reboot().get("installed", false)), "вынул — обычная загрузка")


## Полоска установки: 28 секунд вместо 40, игровых минут столько же; обычная загрузка прежняя.
func test_install_bar_runs_faster_than_a_program() -> void:
	_old_os_with_flash_inserted()
	PcPower.shut_down()
	Clock.configure({"real_seconds_per_minute": 4, "program_speedup": 3, "program_min_minutes": 2})
	Clock.start()
	PcPower.power_on()
	var before: int = Clock.total_minutes()
	Clock.tick(27.0)
	assert_true(PcPower.is_booting())
	Clock.tick(1.5)
	assert_true(PcPower.is_on())
	assert_eq(Clock.total_minutes() - before, PcPower.install_minutes())
	Room.eject()
	Clock.fast_forward(1, true)
	assert_eq(Clock.fast_speed(), 3.0, "дальше прежняя скорость")
	Clock.stop()


func _start_installing() -> void:
	Inventory.give(FLASH)
	Room.insert(Inventory.first_uid(FLASH), _home())
	PcPower.shut_down()
	Clock.configure({"real_seconds_per_minute": 4, "program_speedup": 3, "program_min_minutes": 2})
	Clock.start()
	PcPower.power_on()
	Clock.tick(5.0)
	assert_true(PcPower.is_booting())


func _assert_broken_until_reinstalled(files: Array) -> void:
	assert_true(PcPower.is_broken())
	var report: Dictionary = Room.monitor(_home())
	assert_false(bool(report["desktop"]))
	assert_false(bool(report["console"]), "вводить некуда")
	assert_string_contains("\n".join(report["lines"] as PackedStringArray), "interrupted")
	PcPower.shut_down()
	PcPower.power_on()
	Clock.tick(60.0)
	assert_true(PcPower.is_on())
	assert_false(Room.failed_screen().is_empty(), "без флешки каждое включение кончается ошибкой")
	var saved: Dictionary = GameState.to_dict()
	GameState.reset()
	GameState.from_dict(saved)
	assert_true(PcPower.is_broken(), "загрузил сейв — ПК всё ещё сломан")
	Room.insert(Inventory.first_uid(FLASH), _home())
	PcPower.reboot()
	var before: int = Clock.total_minutes()
	Clock.tick(60.0)
	Clock.stop()
	Clock.reload_config()
	assert_gt(Clock.total_minutes() - before, PcPower.install_minutes() - 1, "установка с нуля")
	assert_false(PcPower.is_broken())
	assert_true(bool(Room.monitor(_home())["desktop"]), "система на месте")
	assert_eq(_home().list("/home", true), files, "файлы игрока целы")


## Флешку вынули посреди установки (баг разработчика, 25.12.2026): установка встаёт сразу.
func test_flash_pulled_mid_install_breaks_the_system() -> void:
	var files: Array = _home().list("/home", true)
	_start_installing()
	assert_eq(Room.eject(), "")
	assert_false(PcPower.is_booting())
	assert_false(Clock.is_fast_forwarding(), "минуты установки дальше не идут")
	assert_true(PcPower.is_on(), "ПК включён, на экране ошибка")
	_assert_broken_until_reinstalled(files)


func test_power_off_mid_install_breaks_the_system() -> void:
	var files: Array = _home().list("/home", true)
	_start_installing()
	PcPower.abort_boot()
	assert_false(PcPower.is_booting())
	assert_false(PcPower.is_on())
	assert_true(Room.failed_screen().is_empty(), "ПК выключен — экран чёрный")
	Room.eject()
	PcPower.power_on()
	Clock.tick(60.0)
	_assert_broken_until_reinstalled(files)


## Старая ОС сломалась на установке: после установки заново стоит обычная.
func test_broken_old_os_becomes_normal_after_reinstall() -> void:
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_OLD)
	var files: Array = _home().list("/home", true)
	_start_installing()
	Room.eject()
	assert_eq(Room.os_level(), Terminal.OS_OLD, "новая не встала")
	_assert_broken_until_reinstalled(files)
	assert_eq(Room.os_level(), Terminal.OS_NORMAL)


## Обычную загрузку флешка в гнезде не трогает: вынул — ничего не сломалось.
func test_flash_change_during_a_plain_boot_is_harmless() -> void:
	Inventory.give(FLASH)
	PcPower.shut_down()
	Clock.configure({"real_seconds_per_minute": 4, "program_speedup": 3, "program_min_minutes": 2})
	Clock.start()
	PcPower.power_on()
	Room.insert(Inventory.first_uid(FLASH), _home())
	Room.eject()
	Clock.tick(60.0)
	Clock.stop()
	Clock.reload_config()
	assert_true(PcPower.is_on())
	assert_false(PcPower.is_broken())
