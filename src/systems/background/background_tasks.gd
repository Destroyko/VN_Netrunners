class_name BackgroundTasks
extends RefCounted
## Фоновые задачи героя (docs/gameplay/hacking-loop.md, «Расшифровка файлов»): расшифровка
## зашифрованного файла на своём ПК. Идёт по игровому времени — в том числе пока герой спит, —
## без сети и трейса. Одновременно — один файл. Перезагрузка своего ПК её останавливает.
##
## Зашифрованный файл (решено 01.12.2026, разработчик): `encrypted: true`, а в поле `decrypted` —
## файл, который получится (`name` — его имя, остальное — данные файла: текст, картинка, `file_id`).
## Один зашифрованный — всегда один расшифрованный, рядом с ним; исходный остаётся. Ключ —
## не пароль: игрок его не вводит. Необязательный файл ключа (`key_id` у обоих файлов) —
## расшифровка сразу, без ожидания.
##
## Чистые правила без сцен. Ход часов подаёт автозагрузка `BackgroundManager`. Очередь —
## переменная состояния `bg.tasks` (сейв помнит): [{path, finish_at}] — путь файла на ПК героя
## и игровая минута (`Clock.total_minutes`), когда расшифровка закончится.

const VAR_TASKS: String = "bg.tasks"
const ENC_EXT: String = ".enc"


static func tasks() -> Array:
	return GameState.get_var_or(VAR_TASKS, []) as Array


static func is_running(path: String) -> bool:
	for t: Dictionary in tasks():
		if str(t["path"]) == path:
			return true
	return false


## Сколько игровых минут займёт расшифровка файла: по размеру, в пределах [min, max]
## (`background` в balance.json). Большой файл — на ночь, маленький — за час-два.
static func decrypt_minutes(size_kb: int) -> int:
	var section: Dictionary = DataLoader.balance().get("background", {}) as Dictionary
	var per_minute: float = maxf(0.001, float(section.get("decrypt_kb_per_minute", 5.0)))
	var low: int = int(section.get("decrypt_min_minutes", 60))
	var high: int = int(section.get("decrypt_max_minutes", 720))
	return clampi(ceili(float(size_kb) / per_minute), low, high)


## Поставить расшифровку файла `path` на ПК героя. Отказ — {ok: false, reason}.
static func start_decrypt(path: String) -> Dictionary:
	var home: Filesystem = Filesystem.for_node(Network.HOME_ID)
	var checked: String = _check_encrypted(home, path)
	if not checked.is_empty():
		return {"ok": false, "reason": checked}
	# Одна расшифровка за раз (разработчик): выбор, что вскрывать первым, — часть игры.
	if not tasks().is_empty():
		return {"ok": false, "reason": Loc.t("ошибка: уже выполняется расшифровка: %s") % FsPath.name_of(str(tasks()[0]["path"]))}
	var minutes: int = decrypt_minutes(int(home.file_data(path).get("size_kb", 0)))
	GameState.set_var(VAR_TASKS, [{"path": path, "finish_at": Clock.total_minutes() + minutes}])
	return {"ok": true, "minutes": minutes}


## Расшифровать сразу файлом ключа. {ok, reason} или {ok, path} — путь расшифрованного файла.
static func decrypt_with_key(path: String, key_path: String) -> Dictionary:
	var home: Filesystem = Filesystem.for_node(Network.HOME_ID)
	var checked: String = _check_encrypted(home, path)
	if not checked.is_empty():
		return {"ok": false, "reason": checked}
	if not home.has_file(key_path):
		return {"ok": false, "reason": Loc.t("файл не найден: %s") % FsPath.name_of(key_path)}
	var key_id: String = str(home.file_data(key_path).get("key_id", ""))
	if key_id.is_empty() or key_id != str(home.file_data(path).get("key_id", "")):
		return {"ok": false, "reason": Loc.t("ошибка: ключ не подходит к файлу %s") % FsPath.name_of(path)}
	return {"ok": true, "path": _produce(home, path)}


## Ключ шифрования для вывода: 32 шестнадцатеричных знака. Только вид — игрок его не вводит;
## считается из данных файла, чтобы у одного файла ключ всегда был один и тот же.
static func key_text(data: Dictionary) -> String:
	var source: String = str(data.get("key_id", "")) + str((data.get("decrypted", {}) as Dictionary).get("name", ""))
	return source.sha256_text().substr(0, 32)


## Прошло время: завершить расшифровку, если срок пришёл.
static func on_time_passed() -> void:
	var list: Array = tasks()
	if list.is_empty():
		return
	var now: int = Clock.total_minutes()
	var left: Array = []
	var done: Array = []
	for t: Dictionary in list:
		(done if int(t["finish_at"]) <= now else left).append(t)
	if done.is_empty():
		return
	GameState.set_var(VAR_TASKS, left)
	var home: Filesystem = Filesystem.for_node(Network.HOME_ID)
	for t: Dictionary in done:
		if home.has_file(str(t["path"])):
			_produce(home, str(t["path"]))


## Перезагрузка своего ПК: расшифровка сбрасывается (запускать заново). Сколько было прервано.
static func cancel_all() -> int:
	var count: int = tasks().size()
	GameState.set_var(VAR_TASKS, [])
	return count


## Имя расшифрованного файла: из данных, иначе имя без `.enc`.
static func result_name(path: String, data: Dictionary) -> String:
	var name: String = str((data.get("decrypted", {}) as Dictionary).get("name", ""))
	if not name.is_empty():
		return name
	return FsPath.name_of(path).trim_suffix(ENC_EXT)


static func _check_encrypted(home: Filesystem, path: String) -> String:
	if not home.has_file(path):
		return Loc.t("файл не найден: %s") % FsPath.name_of(path)
	if not bool(home.file_data(path).get("encrypted", false)):
		return Loc.t("ошибка: файл не зашифрован")
	return ""


## Положить расшифрованный файл рядом с зашифрованным (исходный остаётся). Имя занято — к нему
## дописывается номер: игрок не теряет свой файл молча.
static func _produce(home: Filesystem, path: String) -> String:
	var data: Dictionary = home.file_data(path)
	var content: Dictionary = (data.get("decrypted", {}) as Dictionary).duplicate(true)
	content.erase("name")
	var dir: String = FsPath.parent(path)
	var name: String = result_name(path, data)
	var out: String = dir.path_join(name)
	var n: int = 1
	while home.has_file(out) or home.has_dir(out):
		var dot: int = name.rfind(".")
		var numbered: String = ("%s_%d%s" % [name.substr(0, dot), n, name.substr(dot)]) if dot > 0 else "%s_%d" % [name, n]
		out = dir.path_join(numbered)
		n += 1
	home.put_file(out, content)
	EventBus.decrypt_done.emit(path, out)
	return out
