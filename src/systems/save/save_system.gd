class_name SaveSystem
extends RefCounted
## Сохранения (docs/tech/architecture.md, «Сохранения»): сейв = сериализованный `GameState` +
## снимок `Rng` + версия формата. Слоты — файлы в `user://saves/`: `day_N` (утро дня N, хранятся
## три последних), двенадцать ручных и сохранение при выходе. Рядом с сейвом — его картинка
## (`picture_path`, делает `SavePictures`).
##
## Чистые правила без сцен; кнопки меню и стола только зовут их, автосейв — `SaveManager`.
##
## Что НЕ сохраняется — то, что живёт в интерфейсе: открытые окна, история терминала, открытая
## головоломка, буфер проводника. После загрузки игрок в комнате, стол собирается заново, а
## живое подключение к чужому узлу сброшено (как `dc` без записи в лог): иначе после загрузки
## «соединение» висело бы без терминала. Трейс на узле при этом остаётся (он живёт на узле).
## Идущий разговор в сейв попадает: его снимок — переменная `GameState` (`DialogueManager`).
##
## Запись атомарная: сначала во временный файл, потом переименование — оборванная запись не
## портит прежний сейв.

## Автосейв дня: `day_3`. Прежний единственный автосейв `auto` считается таким же и уходит в свою очередь.
const DAY_PREFIX: String = "day_"
const OLD_AUTO: String = "auto"
## Сколько последних дней хранится (разработчик, 23.12.2026).
const DAYS_KEPT: int = 3
## За какой день утро уже записано (в сейве). Проснулся среди ночи — утром запись обновится.
const VAR_SAVED_DAY: String = "save.day"
const MORNING: int = 5 * 60
## Первая ручная ячейка: до 25.12.2026 ручное сохранение было одно, под этим именем.
const SLOT_MANUAL: String = "manual"
const MANUAL_SLOTS: int = 12
## Выход в главное меню (разработчик, 25.12.2026): своё место, ручное и утренние не затирает.
const SLOT_EXIT: String = "exit"
const DEFAULT_DIR: String = "user://saves"

## Каталог сейвов. Тесты подменяют его, чтобы не трогать настоящие сохранения.
static var dir: String = DEFAULT_DIR


static func path_of(slot: String) -> String:
	return dir.path_join("%s.json" % slot)


static func picture_path(slot: String) -> String:
	return dir.path_join("%s.jpg" % slot)


## Ручная ячейка по порядку, с нуля: `manual`, `manual_2` … `manual_12`.
static func manual_slot(index: int) -> String:
	return SLOT_MANUAL if index == 0 else "%s_%d" % [SLOT_MANUAL, index + 1]


static func is_manual(slot: String) -> bool:
	return slot == SLOT_MANUAL or slot.begins_with(SLOT_MANUAL + "_")


static func slot_of_day(day: int) -> String:
	return DAY_PREFIX + str(day)


static func is_auto(slot: String) -> bool:
	return slot == OLD_AUTO or slot.begins_with(DAY_PREFIX)


static func is_day_saved() -> bool:
	return int(GameState.get_var_or(VAR_SAVED_DAY, 0)) == GameState.day


## Автосейв текущего дня; лишние, самые давние по времени записи, убираются. Ручной не трогаем.
static func save_day() -> String:
	if not can_save():
		return block_reason()
	if GameState.minute >= MORNING:
		GameState.set_var(VAR_SAVED_DAY, GameState.day)
	var slot: String = slot_of_day(GameState.day)
	var error: String = save(slot)
	if error.is_empty():
		var old: Array = list().filter(func(s: Dictionary) -> bool: return is_auto(str(s["slot"])) and str(s["slot"]) != slot)
		for extra: Dictionary in old.slice(DAYS_KEPT - 1):
			delete(str(extra["slot"]))
	return error


static func exists(slot: String) -> bool:
	return FileAccess.file_exists(path_of(slot))


## Сохранить текущую игру в слот. Возвращает "" или текст ошибки.
## Сохранить нельзя, пока идёт полоска программы (ISS-003, И-21): её живое состояние в сейв не
## попадает, а мир посреди неё был бы несогласован. Долгие программы — фоновые задачи с сейвом.
const BUSY_ERROR: String = "идёт программа"
## Нельзя и посреди отсчёта срочной цели: загрузка рвёт соединение, и сейв стал бы выходом из неё.
## Так же, пока наступает конец игры (`GameEnding`).
const URGENT_ERROR: String = "идёт отсчёт"
## Игроку — одно на все случаи: причину он и так видит (разработчик, 25.12.2026).
const BLOCKED_TEXT: String = "Сейчас сохранение недоступно"


## Что сказать игроку после сохранения.
static func result_text(error: String) -> String:
	if error.is_empty():
		return Loc.t("Игра сохранена.")
	if error == BUSY_ERROR or error == URGENT_ERROR:
		return Loc.t(BLOCKED_TEXT)
	return Loc.t("Ошибка сохранения: ") + error


static func can_save() -> bool:
	return block_reason().is_empty()


## Почему сейчас нельзя сохранить ("" — можно).
static func block_reason() -> String:
	# Вырубился, а сон ещё не начался: сейв запомнил бы ноль сил без сна, и герой больше не вырубился бы.
	if Clock.is_fast_forwarding() or Rest.is_running() or NeedsManager.is_pass_out_pending():
		return BUSY_ERROR
	return URGENT_ERROR if QuestTimer.any_running() or GameEnding.is_running() else ""


static func save(slot: String) -> String:
	if not can_save():
		return block_reason()
	if not DirAccess.dir_exists_absolute(dir):
		var made: int = DirAccess.make_dir_recursive_absolute(dir)
		if made != OK:
			return Loc.t("не удалось создать каталог сейвов (%d)") % made
	var data: Dictionary = {
		"meta": {
			"slot": slot,
			"day": GameState.day,
			"minute": GameState.minute,
			"date": Clock.format_now(),
			"money": GameState.money,
			"saved_at": int(Time.get_unix_time_from_system()),
		},
		"state": GameState.to_dict(),
		"rng": Rng.snapshot(),
	}
	var tmp: String = path_of(slot) + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return Loc.t("не удалось записать сейв (%d)") % FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	if FileAccess.file_exists(path_of(slot)):
		DirAccess.remove_absolute(path_of(slot))
	var moved: int = DirAccess.rename_absolute(tmp, path_of(slot))
	if moved != OK:
		return Loc.t("не удалось сохранить сейв (%d)") % moved
	# Картинка прежнего сейва новому не подходит; новую сделают по сигналу.
	_delete_picture(slot)
	EventBus.game_saved.emit(slot)
	return ""


## Прочитать сейв, не применяя: {ok, data, error}. Битый файл или версия из будущего — ok=false.
static func read(slot: String) -> Dictionary:
	return read_file(path_of(slot))


static func read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "data": {}, "error": Loc.t("сейва нет")}
	var text: String = FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if text.is_empty() or json.parse(text) != OK or not (json.data is Dictionary):
		return {"ok": false, "data": {}, "error": Loc.t("сейв повреждён")}
	var data: Dictionary = json.data as Dictionary
	if not (data.get("state") is Dictionary):
		return {"ok": false, "data": {}, "error": Loc.t("в сейве нет состояния игры")}
	var migrated: Dictionary = SaveMigrations.migrate(data["state"] as Dictionary)
	if not bool(migrated["ok"]):
		return {"ok": false, "data": {}, "error": str(migrated["error"])}
	data["state"] = migrated["state"]
	return {"ok": true, "data": data, "error": ""}


## Загрузить сейв в игру. Возвращает "" или текст ошибки; при ошибке текущая игра не тронута.
static func load_slot(slot: String) -> String:
	var got: Dictionary = read(slot)
	if not bool(got["ok"]):
		return str(got["error"])
	apply(got["data"] as Dictionary, slot)
	return ""


## Прочитанный сейв (`read`) становится игрой.
static func apply(data: Dictionary, slot: String) -> void:
	GameState.from_dict(data["state"] as Dictionary)
	Rng.restore(data.get("rng", {}) as Dictionary)
	# Живое подключение сбрасываем: терминала, к которому оно относилось, больше нет.
	var network: Dictionary = GameState.network_state()
	if network.has("session"):
		network["session"] = {}
	Clock.reset_pauses()
	EventBus.game_loaded.emit(slot)


## Сейвы, новые сверху: [{slot, meta}]. Битые пропускаются. Место (`location`) берётся из состояния: оно
## есть и в старых сейвах.
static func list() -> Array:
	var found: Array = []
	if not DirAccess.dir_exists_absolute(dir):
		return found
	for name: String in DirAccess.get_files_at(dir):
		if not name.ends_with(".json"):
			continue
		var slot: String = name.get_basename()
		var got: Dictionary = read(slot)
		if bool(got["ok"]):
			var data: Dictionary = got["data"] as Dictionary
			var meta: Dictionary = data["meta"] as Dictionary if data.get("meta") is Dictionary else {}
			var vars: Dictionary = (data["state"] as Dictionary).get("vars", {}) as Dictionary
			var place: String = str(vars.get(Locations.VAR_LOCATION, ""))
			meta["location"] = place if Locations.all().has(place) else Locations.home()
			found.append({"slot": slot, "meta": meta})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var at: int = int((a["meta"] as Dictionary).get("saved_at", 0))
		var other: int = int((b["meta"] as Dictionary).get("saved_at", 0))
		# Записаны в одну секунду — новее тот, где игра ушла дальше.
		return at > other if at != other else int((a["meta"] as Dictionary).get("day", 0)) > int((b["meta"] as Dictionary).get("day", 0)))
	return found


## Самый свежий слот ("" — сейвов нет). Его загружает «Продолжить».
static func latest() -> String:
	var all: Array = list()
	return str((all[0] as Dictionary)["slot"]) if not all.is_empty() else ""


static func delete(slot: String) -> void:
	if exists(slot):
		DirAccess.remove_absolute(path_of(slot))
	_delete_picture(slot)


static func _delete_picture(slot: String) -> void:
	if FileAccess.file_exists(picture_path(slot)):
		DirAccess.remove_absolute(picture_path(slot))
