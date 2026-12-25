class_name SaveMigrations
extends RefCounted
## Миграции сейва (CLAUDE.md: «Меняешь структуру GameState — добавь миграцию»). Сейв старой
## версии поднимается до текущей по шагам: v1 → v2 → … Каждый шаг — функция, которая получает
## словарь состояния версии N и возвращает словарь версии N+1.
##
## Как добавить: поднять `GameState.SAVE_VERSION`, дописать сюда шаг для прежней версии и тест
## на него (test/unit/test_save.gd). Ключ — версия, С КОТОРОЙ шаг поднимает.
##
## Разделы, добавленные в M2 (`economy`, `mail`), `GameState.from_dict` читает пустыми, если их
## нет, — для них шаг не нужен. Шаг нужен, когда старые данные надо переложить по-новому.


## Шаги по версиям: {N: Callable(state: Dictionary) -> Dictionary}.
static func steps() -> Dictionary:
	return {1: v1_to_v2, 2: v2_to_v3, 3: v3_to_v4, 4: v4_to_v5, 5: v5_to_v6}


## v1 → v2 (M3): предмет был флагом `item.<имя>`, еда — счётчиком «запаса» у магазина
## (`economy.pantry`). Теперь это экземпляры в контейнерах: предметы — в инвентарь героя, запас —
## в холодильник (он и был «запасом дома»).
static func v1_to_v2(state: Dictionary) -> Dictionary:
	var hero: Array = []
	var fridge: Array = []
	var next: int = 1
	var flags: Dictionary = state.get("flags", {}) as Dictionary
	for flag: String in flags.keys():
		if flag.begins_with("item."):
			hero.append({"uid": "it_%d" % next, "kind": "item_" + flag.trim_prefix("item."), "label": "", "quest": ""})
			next += 1
	for flag: String in flags.keys().filter(func(f: String) -> bool: return f.begins_with("item.")):
		flags.erase(flag)
	var economy: Dictionary = state.get("economy", {}) as Dictionary
	var pantry: Dictionary = economy.get("pantry", {}) as Dictionary
	for kind: String in pantry.keys():
		for i: int in int(pantry[kind]):
			fridge.append({"uid": "it_%d" % next, "kind": kind, "label": "", "quest": ""})
			next += 1
	economy.erase("pantry")
	state["inventory"] = {"containers": {"hero": hero, "fridge": fridge}, "next": next}
	return state


## Поднять состояние до `target`. Возвращает {ok, state, error}. Версия новее текущей —
## отказ: сейв из будущей версии игры этой не прочитать.
static func migrate(state: Dictionary, target: int = GameState.SAVE_VERSION, by_version: Dictionary = {}) -> Dictionary:
	var table: Dictionary = by_version if not by_version.is_empty() else steps()
	var data: Dictionary = state.duplicate(true)
	var version: int = int(data.get("version", 1))
	if version > target:
		return {"ok": false, "state": data, "error": Loc.t("сейв из более новой версии игры (%d > %d)") % [version, target]}
	while version < target:
		if not table.has(version):
			return {"ok": false, "state": data, "error": Loc.t("нет миграции с версии %d") % version}
		data = (table[version] as Callable).call(data) as Dictionary
		version += 1
		data["version"] = version
	return {"ok": true, "state": data, "error": ""}


## v2 → v3 (M3): папка скачанного на ПК героя переименована `/home/dump` → `/home/downloads`
## («Загрузки», разработчик 25.11.2026). Файлы и подпапки переезжают с теми же именами; у чужих
## узлов своя `/home/dump` может быть частью данных — их не трогаем.
static func v2_to_v3(state: Dictionary) -> Dictionary:
	var all: Dictionary = state.get("filesystems", {}) as Dictionary
	var home: Dictionary = all.get("node_home_pc", {}) as Dictionary
	if home.is_empty():
		return state
	for key: String in ["files", "dirs"]:
		var old: Dictionary = home.get(key, {}) as Dictionary
		var moved: Dictionary = {}
		for path: String in old.keys():
			moved[_renamed(path)] = old[path]
		home[key] = moved
	return state


static func _renamed(path: String) -> String:
	if path == "/home/dump":
		return "/home/downloads"
	if path.begins_with("/home/dump/"):
		return "/home/downloads/" + path.trim_prefix("/home/dump/")
	return path


## v3 → v4 (M3): «архив с паролем» стал зашифрованным файлом (01.12.2026). Содержимое лежало в
## `locked` и раскрывалось на месте; теперь это `decrypted` с именем будущего файла — имя
## исходного без `.enc`, с `.txt`, если в нём был текст. Все узлы: файл мог остаться где угодно.
static func v3_to_v4(state: Dictionary) -> Dictionary:
	var all: Dictionary = state.get("filesystems", {}) as Dictionary
	for node: String in all.keys():
		var files: Dictionary = (all[node] as Dictionary).get("files", {}) as Dictionary
		for path: String in files.keys():
			var data: Dictionary = files[path] as Dictionary
			if not data.has("locked") or not (data["locked"] is Dictionary):
				continue
			var inner: Dictionary = (data["locked"] as Dictionary).duplicate(true)
			var name: String = path.get_file().trim_suffix(".enc")
			if inner.has("text") and name.get_extension().is_empty():
				name += ".txt"
			inner["name"] = name
			data.erase("locked")
			data["decrypted"] = inner
	return state


## v4 → v5 (M3): аренда приходит только при открытых воротах `gate.rent` (24.12.2026). Кто уже
## зарабатывал, прошёл их раньше, чем они появились, — открываем за него.
static func v4_to_v5(state: Dictionary) -> Dictionary:
	var history: Array = (state.get("economy", {}) as Dictionary).get("history", []) as Array
	if history.any(func(row: Dictionary) -> bool: return int(row.get("amount", 0)) > 0):
		var flags: Dictionary = state.get("flags", {}) as Dictionary
		flags[Gates.RENT] = true
		state["flags"] = flags
	return state


## v5 → v6 (M3): метку с флешки-резерва снимает сюжет, а не конец заселения (25.12.2026).
static func v5_to_v6(state: Dictionary) -> Dictionary:
	var containers: Dictionary = (state.get("inventory", {}) as Dictionary).get("containers", {}) as Dictionary
	for container: String in containers.keys():
		for entry: Dictionary in containers[container] as Array:
			if str(entry.get("kind", "")) == "item_flash_backup":
				entry["quest"] = ""
				entry["keep"] = true
	return state
