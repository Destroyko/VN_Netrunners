extends GutTest
## SaveSystem, SaveMigrations, SaveManager: запись и загрузка всего состояния, Rng, слоты,
## битые сейвы, миграции версий, автосейв (docs/tech/architecture.md, «Сохранения»).

const TEST_DIR: String = "user://test_saves"


func before_each() -> void:
	SaveSystem.dir = TEST_DIR
	_clean()
	GameState.reset()
	Clock.reload_config()


func after_each() -> void:
	_clean()
	SaveSystem.dir = SaveSystem.DEFAULT_DIR
	Clock.stop()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(TEST_DIR):
		return
	for name: String in DirAccess.get_files_at(TEST_DIR):
		DirAccess.remove_absolute(TEST_DIR.path_join(name))


func _write_raw(slot: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var file := FileAccess.open(SaveSystem.path_of(slot), FileAccess.WRITE)
	file.store_string(text)
	file.close()


# --- Запись и загрузка ----------------------------------------------------------

func test_save_and_load_restore_the_whole_world() -> void:
	GameState.set_money(321)
	GameState.set_flag("world.test_saved")
	Clock.set_time(3, 14 * 60)
	Needs.set_energy(42.0)
	Mailbox.deliver("mail_test_order")
	Quests.start("side_test_courier")
	Economy.earn(10, "Тест")
	assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), "")

	GameState.reset()
	assert_eq(GameState.money, 0)
	assert_eq(SaveSystem.load_slot(SaveSystem.SLOT_MANUAL), "")
	assert_eq(GameState.money, 331)
	assert_true(GameState.has_flag("world.test_saved"))
	assert_eq(GameState.day, 3)
	assert_eq(GameState.minute, 14 * 60)
	assert_almost_eq(Needs.energy(), 42.0, 0.001)
	assert_true(Quests.is_active("side_test_courier"), "квест продолжается с того же этапа")
	assert_eq(Economy.history().size(), 1, "история банка")
	assert_gt(Mailbox.inbox().size(), 0, "почта")


func test_rng_continues_the_same_sequence_after_load() -> void:
	Rng.set_seed(777)
	Rng.randi_range(0, 1000)
	Rng.stream("news").randi()
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	var expected_main: int = Rng.randi_range(0, 1000000)
	var expected_stream: int = Rng.stream("news").randi()
	Rng.set_seed(1)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_eq(Rng.get_seed(), 777)
	assert_eq(Rng.randi_range(0, 1000000), expected_main, "общий поток — с того же места")
	assert_eq(Rng.stream("news").randi(), expected_stream, "именованный поток — тоже")


func test_live_connection_is_dropped_on_load() -> void:
	Effects.apply({"reveal_node": {"node": "node_training_pc", "open": ["svc_login"]}})
	var t := Terminal.new()
	t.execute("connect 10.0.0.7")
	assert_true(t.session.has_connection())
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_false(Terminal.new().session.has_connection(), "после загрузки герой дома, не на узле")
	assert_true(Network.for_game().is_known("node_training_pc"), "адресная книга осталась")


func test_load_clears_stuck_pauses() -> void:
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	Clock.pause(PassOutCurtain.PAUSE_REASON)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_false(Clock.is_paused())


# --- Слоты ----------------------------------------------------------------------

func test_latest_is_the_newest_slot() -> void:
	assert_eq(SaveSystem.latest(), "", "сейвов нет")
	SaveSystem.save(SaveSystem.OLD_AUTO)
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	var all: Array = SaveSystem.list()
	assert_eq(all.size(), 2)
	assert_true(["auto", "manual"].has(SaveSystem.latest()))
	assert_true(((all[0] as Dictionary)["meta"] as Dictionary).has("date"), "в метаданных дата для меню")


func test_saving_again_overwrites_the_slot() -> void:
	GameState.set_money(1)
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	GameState.set_money(2)
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_eq(GameState.money, 2)
	assert_false(FileAccess.file_exists(SaveSystem.path_of(SaveSystem.SLOT_MANUAL) + ".tmp"), "временный файл убран")


# --- Ошибки ---------------------------------------------------------------------

func test_missing_or_broken_save_keeps_current_game() -> void:
	GameState.set_money(50)
	assert_ne(SaveSystem.load_slot("nope"), "")
	_write_raw("broken", "{не json")
	assert_string_contains(SaveSystem.load_slot("broken"), "повреждён")
	assert_eq(GameState.money, 50, "текущая игра не тронута")
	assert_eq(SaveSystem.list().size(), 0, "битый сейв в списке не показывается")


func test_save_from_newer_version_is_refused() -> void:
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	var data: Dictionary = SaveSystem.read(SaveSystem.SLOT_MANUAL)["data"]
	(data["state"] as Dictionary)["version"] = GameState.SAVE_VERSION + 1
	_write_raw(SaveSystem.SLOT_MANUAL, JSON.stringify(data))
	assert_string_contains(SaveSystem.load_slot(SaveSystem.SLOT_MANUAL), "более новой версии")


# --- Миграции -------------------------------------------------------------------

func _times_ten(s: Dictionary) -> Dictionary:
	s["money"] = int(s.get("money", 0)) * 10
	return s


func _rename(s: Dictionary) -> Dictionary:
	s["renamed"] = true
	return s


func test_migrations_run_step_by_step() -> void:
	var steps: Dictionary = {1: _times_ten, 2: _rename}
	var got: Dictionary = SaveMigrations.migrate({"version": 1, "money": 5}, 3, steps)
	assert_true(bool(got["ok"]))
	var state: Dictionary = got["state"]
	assert_eq(int(state["money"]), 50)
	assert_true(bool(state["renamed"]))
	assert_eq(int(state["version"]), 3)


func test_missing_migration_step_is_an_error() -> void:
	var got: Dictionary = SaveMigrations.migrate({"version": 1}, 3, {1: _rename})
	assert_false(bool(got["ok"]))
	assert_string_contains(str(got["error"]), "версии 2")


func test_v4_save_with_income_keeps_paying_rent() -> void:
	var worked: Dictionary = SaveMigrations.migrate({"version": 4, "economy": {"history": [{"amount": 60}]}})["state"]
	assert_true(bool((worked["flags"] as Dictionary).get(Gates.RENT, false)))
	var idle: Dictionary = SaveMigrations.migrate({"version": 4, "flags": {}, "economy": {"history": [{"amount": -20}]}})["state"]
	assert_false((idle["flags"] as Dictionary).has(Gates.RENT))


func test_v5_flash_gets_its_mark_back() -> void:
	var entry: Dictionary = {"uid": "it_1", "kind": "item_flash_backup", "label": "", "quest": "main_settling"}
	var old: Dictionary = {"version": 5, "inventory": {"containers": {"room_storage": [entry]}, "next": 2}}
	var state: Dictionary = SaveMigrations.migrate(old)["state"]
	assert_true(Inventory.is_locked(state["inventory"]["containers"]["room_storage"][0] as Dictionary))


func test_current_version_needs_no_migration() -> void:
	assert_true(bool(SaveMigrations.migrate(GameState.to_dict())["ok"]))


# --- Автосейв -------------------------------------------------------------------

func test_waking_up_in_a_new_day_saves_it() -> void:
	Clock.start()
	Clock.set_time(1, 23 * 60)
	Rest.pass_time(2 * 60, Rest.MODE_WAIT)
	await get_tree().process_frame
	assert_true(SaveSystem.list().is_empty(), "полночь без сна день не записывает")
	Rest.sleep_until(8 * 60)
	await get_tree().process_frame
	assert_eq(int(((SaveSystem.read("day_2")["data"] as Dictionary)["meta"] as Dictionary)["minute"]), 8 * 60)


func test_nap_does_not_overwrite_the_morning() -> void:
	Clock.start()
	Clock.set_time(2, 8 * 60)
	SaveSystem.save_day()
	Clock.set_time(2, 14 * 60)
	Rest.pass_time(60, Rest.MODE_SLEEP)
	await get_tree().process_frame
	assert_eq(int(((SaveSystem.read("day_2")["data"] as Dictionary)["meta"] as Dictionary)["minute"]), 8 * 60)


func test_no_autosave_outside_the_game() -> void:
	Clock.set_time(1, 23 * 60)
	Rest.sleep_until(8 * 60)
	await get_tree().process_frame
	assert_true(SaveSystem.list().is_empty(), "часы не запущены (тест, отладка) — без автосейва")


func test_three_last_days_stay_and_manual_is_kept() -> void:
	SaveSystem.save(SaveSystem.OLD_AUTO)
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	for day: int in [2, 3, 4, 5]:
		Clock.set_time(day, 8 * 60)
		SaveSystem.save_day()
	var slots: Array = SaveSystem.list().map(func(s: Dictionary) -> String: return str(s["slot"]))
	slots.sort()
	assert_eq(slots, ["day_3", "day_4", "day_5", "manual"], "прежний auto тоже ушёл в очередь")


## Сейв помнит, где игрок, а не слова: правка текста видна в старом сохранении.
func test_old_save_shows_edited_texts() -> void:
	Mailbox.deliver("mail_job_1")
	DialogueManager.request("dlg_day1_meet")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	var mail: Dictionary = DataLoader.mail()["mail_job_1"]
	var node: Dictionary = ((DataLoader.dialogues()["dlg_day1_meet"] as Dictionary)["nodes"] as Dictionary)["l01"]
	var mail_was: String = mail["body"]
	var text_was: String = node["text"]
	mail["body"] = "новое письмо"
	node["text"] = "новая реплика"
	assert_eq(SaveSystem.load_slot(SaveSystem.SLOT_MANUAL), "")
	assert_eq(str(Mailbox.definition("mail_job_1")["body"]), "новое письмо")
	assert_eq(str(DialogueManager.current.node()["text"]), "новая реплика")
	mail["body"] = mail_was
	node["text"] = text_was
	DialogueManager.clear()


func test_v1_items_and_pantry_move_to_containers() -> void:
	var old: Dictionary = {"version": 1, "flags": {"item.flash_backup": true, "story.x": true},
		"economy": {"pantry": {"food_noodles": 2}, "bills": []}}
	var got: Dictionary = SaveMigrations.migrate(old, 2)
	assert_true(bool(got["ok"]))
	var state: Dictionary = got["state"]
	var containers: Dictionary = (state["inventory"] as Dictionary)["containers"] as Dictionary
	assert_eq(str((containers["hero"][0] as Dictionary)["kind"]), "item_flash_backup", "флаг стал предметом")
	assert_eq((containers["fridge"] as Array).size(), 2, "запас — в холодильнике, по слоту на порцию")
	assert_false((state["flags"] as Dictionary).has("item.flash_backup"))
	assert_true((state["flags"] as Dictionary).has("story.x"), "чужие флаги на месте")
	assert_false((state["economy"] as Dictionary).has("pantry"))
	GameState.from_dict(state)
	assert_true(Inventory.has("item_flash_backup"))
	assert_eq(Inventory.count("food_noodles", Inventory.FRIDGE), 2)


func test_v2_downloads_folder_renamed() -> void:
	var old: Dictionary = {"version": 2, "filesystems": {
		"node_home_pc": {"files": {"/home/dump/a.txt": {"text": "a"}, "/home/x.txt": {"text": "x"}}, "dirs": {"/home/dump": true, "/home/dump/sub": true}},
		"node_office_backup": {"files": {"/home/dump/b.arc": {}}, "dirs": {}},
	}}
	var got: Dictionary = SaveMigrations.migrate(old, 3)
	assert_true(bool(got["ok"]))
	var home: Dictionary = (got["state"]["filesystems"] as Dictionary)["node_home_pc"] as Dictionary
	assert_true((home["files"] as Dictionary).has("/home/downloads/a.txt"), "скачанное переехало в «Загрузки»")
	assert_true((home["files"] as Dictionary).has("/home/x.txt"))
	assert_true((home["dirs"] as Dictionary).has("/home/downloads/sub"))
	var other: Dictionary = (got["state"]["filesystems"] as Dictionary)["node_office_backup"] as Dictionary
	assert_true((other["files"] as Dictionary).has("/home/dump/b.arc"), "чужие узлы не трогаем")


func test_v3_locked_archive_becomes_an_encrypted_file() -> void:
	var old: Dictionary = {"version": 3, "filesystems": {
		"node_home_pc": {"files": {"/home/downloads/arhiv.enc": {"encrypted": true, "size_kb": 1200,
			"locked": {"text": "секрет", "file_id": "file_x"}}}, "dirs": {}},
	}}
	var got: Dictionary = SaveMigrations.migrate(old, 4)
	assert_true(bool(got["ok"]))
	var files: Dictionary = ((got["state"]["filesystems"] as Dictionary)["node_home_pc"] as Dictionary)["files"] as Dictionary
	var data: Dictionary = files["/home/downloads/arhiv.enc"] as Dictionary
	assert_false(data.has("locked"))
	assert_eq(str((data["decrypted"] as Dictionary)["name"]), "arhiv.txt")
	assert_eq(str((data["decrypted"] as Dictionary)["file_id"]), "file_x")


# --- Вырубание (бот-хаос, 25.12.2026) -------------------------------------------------

func _pass_out() -> void:
	var claim := func() -> void: NeedsManager.claim_pass_out()
	EventBus.passed_out.connect(claim)
	NeedsManager.always_on = true
	Needs.set_energy(0.1)
	Clock.advance(10)
	await get_tree().process_frame
	NeedsManager.always_on = false
	EventBus.passed_out.disconnect(claim)


## Сейв, записанный под занавесом вырубания, хранил ноль сил без сна: герой больше не вырубался никогда.
func test_no_saving_while_passing_out() -> void:
	await _pass_out()
	assert_true(NeedsManager.is_pass_out_pending())
	assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), SaveSystem.BUSY_ERROR)
	NeedsManager.sleep_after_pass_out()
	assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), "", "проснулся - можно")


## Загрузил игру под занавесом: сон прежнего мира в новый не переходит.
func test_loading_drops_the_pass_out() -> void:
	Needs.set_energy(55.0)
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	await _pass_out()
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_false(NeedsManager.is_pass_out_pending())
	NeedsManager.sleep_after_pass_out()
	assert_eq(Needs.energy(), 55.0)
