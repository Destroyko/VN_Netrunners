extends GutTest
## BackgroundTasks: расшифровка зашифрованного файла идёт по игровому времени, одна за раз,
## reboot её останавливает; файл ключа — сразу (docs/gameplay/hacking-loop.md, решено 01.12.2026).

const DAY: int = 24 * 60
const ENC: String = "/home/downloads/lichnoe.enc"
const OUT: String = "/home/downloads/foto.jpg"

var _done: Array[String] = []


func before_each() -> void:
	GameState.reset()
	Clock.reload_config()
	_done.clear()
	EventBus.decrypt_done.connect(_on_done)
	_home().put_file(ENC, {"encrypted": true, "size_kb": 1200, "key_id": "key_lichnoe",
		"decrypted": {"name": "foto.jpg", "text": "секрет", "file_id": "file_secret"}})


func after_each() -> void:
	EventBus.decrypt_done.disconnect(_on_done)


func _on_done(path: String, result_path: String) -> void:
	_done.append("%s→%s" % [path, result_path])


func _home() -> Filesystem:
	return Filesystem.for_node(Network.HOME_ID)


func _minutes() -> int:
	return BackgroundTasks.decrypt_minutes(1200)


func test_start_requires_encrypted_file() -> void:
	assert_false(bool(BackgroundTasks.start_decrypt("/home/downloads/nope.enc")["ok"]))
	_home().put_file("/home/downloads/plain.txt", {"text": "x"})
	assert_false(bool(BackgroundTasks.start_decrypt("/home/downloads/plain.txt")["ok"]), "не зашифрован")


func test_decrypt_makes_a_new_file_next_to_the_encrypted_one() -> void:
	assert_true(bool(BackgroundTasks.start_decrypt(ENC)["ok"]))
	Clock.advance(_minutes() - 1)
	assert_false(_home().has_file(OUT), "ещё идёт")
	Clock.advance(1)
	assert_true(_home().has_file(OUT), "расшифрованный файл — рядом, с именем из данных")
	assert_eq(str(_home().file_data(OUT).get("text", "")), "секрет")
	assert_false(_home().file_data(OUT).has("name"), "имя — путь, не поле файла")
	assert_true(_home().has_file(ENC), "зашифрованный остаётся")
	assert_true(_home().has_file_id("file_secret"), "file_id доступен для квестов")
	assert_eq(_done, ["%s→%s" % [ENC, OUT]] as Array[String])


func test_time_depends_on_size() -> void:
	assert_eq(BackgroundTasks.decrypt_minutes(1200), 240, "1200 КБ по 5 КБ в минуту")
	assert_eq(BackgroundTasks.decrypt_minutes(10), 60, "не меньше часа")
	assert_eq(BackgroundTasks.decrypt_minutes(900000), 720, "не больше 12 часов")


func test_only_one_decryption_at_a_time() -> void:
	_home().put_file("/home/downloads/drugoe.enc", {"encrypted": true, "size_kb": 10,
		"decrypted": {"name": "drugoe.txt", "text": "x"}})
	assert_true(bool(BackgroundTasks.start_decrypt(ENC)["ok"]))
	var second: Dictionary = BackgroundTasks.start_decrypt("/home/downloads/drugoe.enc")
	assert_false(bool(second["ok"]))
	assert_string_contains(str(second["reason"]), "уже выполняется расшифровка: lichnoe.enc")


func test_key_file_decrypts_at_once() -> void:
	_home().put_file("/home/downloads/lichnoe.key", {"key_id": "key_lichnoe", "size_kb": 1})
	var got: Dictionary = BackgroundTasks.decrypt_with_key(ENC, "/home/downloads/lichnoe.key")
	assert_true(bool(got["ok"]))
	assert_eq(str(got["path"]), OUT)
	assert_true(_home().has_file(OUT))


func test_wrong_key_is_refused() -> void:
	_home().put_file("/home/downloads/chuzhoy.key", {"key_id": "key_other"})
	var got: Dictionary = BackgroundTasks.decrypt_with_key(ENC, "/home/downloads/chuzhoy.key")
	assert_false(bool(got["ok"]))
	assert_string_contains(str(got["reason"]), "ключ не подходит")
	assert_false(_home().has_file(OUT))


func test_taken_name_gets_a_number() -> void:
	_home().put_file(OUT, {"text": "моё"})
	_home().put_file("/home/downloads/lichnoe.key", {"key_id": "key_lichnoe"})
	var got: Dictionary = BackgroundTasks.decrypt_with_key(ENC, "/home/downloads/lichnoe.key")
	assert_eq(str(got["path"]), "/home/downloads/foto_1.jpg")
	assert_eq(str(_home().file_data(OUT)["text"]), "моё", "свой файл не затёрт")


func test_key_text_is_stable_hex() -> void:
	var data: Dictionary = _home().file_data(ENC)
	assert_eq(BackgroundTasks.key_text(data).length(), 32)
	assert_eq(BackgroundTasks.key_text(data), BackgroundTasks.key_text(data))


func test_runs_through_sleep() -> void:
	Clock.set_time(1, 22 * 60)
	BackgroundTasks.start_decrypt(ENC)
	Rest.sleep_until(8 * 60)
	assert_true(_home().has_file(OUT), "поставил до сна — к утру готово")


func test_reboot_cancels_tasks() -> void:
	BackgroundTasks.start_decrypt(ENC)
	assert_eq(BackgroundTasks.cancel_all(), 1)
	assert_eq(BackgroundTasks.tasks().size(), 0)
	Clock.advance(DAY)
	assert_false(_home().has_file(OUT), "прервано — не расшифровано")


func test_tasks_survive_save() -> void:
	BackgroundTasks.start_decrypt(ENC)
	var saved: Dictionary = GameState.to_dict()
	GameState.reset()
	GameState.from_dict(saved)
	assert_eq(BackgroundTasks.tasks().size(), 1)
