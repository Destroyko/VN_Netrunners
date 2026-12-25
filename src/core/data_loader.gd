class_name DataLoader
extends RefCounted
## Загрузка и кэш JSON из data/. Один файл читается с диска один раз.
##
## Почему static: это не система и не узел сцены — просто доступ к данным,
## нужен и в тестах, и в инструментах без запуска игры.
##
## ВНИМАНИЕ (на этап экспорта, M4): Godot не импортирует .json как ресурс,
## поэтому в настройках экспорта нужно добавить фильтр "*.json", иначе в собранной
## игре файлов не будет.

const DATA_ROOT: String = "res://data"
const BALANCE_PATH: String = "res://data/balance.json"

static var _cache: Dictionary = {}


## Прочитать один файл. Ошибка чтения или разбора → null и сообщение в консоль
## (молча падать нельзя: данные правит человек, он должен видеть, что не так).
static func load_json(path: String) -> Variant:
	if _cache.has(path):
		return _cache[path]
	if not FileAccess.file_exists(path):
		push_error("DataLoader: файл не найден: %s" % path)
		return null
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("DataLoader: файл пустой или не читается: %s" % path)
		return null
	var json := JSON.new()
	var err: int = json.parse(text)
	if err != OK:
		push_error("DataLoader: ошибка JSON в %s, строка %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	# Тексты для игрока — сразу на выбранном языке (docs/tech/localization.md).
	var data: Variant = Loc.translate_data(json.data)
	_cache[path] = data
	return data


## Все *.json из папки, сложенные по полю "id" (или по имени файла, если id нет).
static func load_dir(dir_path: String) -> Dictionary:
	var result: Dictionary = {}
	if not DirAccess.dir_exists_absolute(dir_path):
		return result
	for file_name: String in DirAccess.get_files_at(dir_path):
		# В собранной игре к имени может прилипнуть .remap — учитываем.
		var clean: String = file_name.trim_suffix(".remap")
		if not clean.ends_with(".json"):
			continue
		var data: Variant = load_json(dir_path.path_join(clean))
		if data is Dictionary:
			var dict: Dictionary = data as Dictionary
			var id: String = dict.get("id", clean.get_basename()) as String
			if result.has(id):
				push_error("DataLoader: повторяющийся id '%s' в %s" % [id, dir_path])
			result[id] = dict
	return result


## Числа баланса. Пустой словарь, если файла нет — системы работают на заглушках.
static func balance() -> Dictionary:
	var data: Variant = load_json(BALANCE_PATH) if FileAccess.file_exists(BALANCE_PATH) else null
	return (data as Dictionary) if data is Dictionary else {}


## Словарь головоломки «пароль» (docs/tech/puzzles-spec.md). Пустой словарь, если файла нет.
static func puzzle_words() -> Dictionary:
	var path: String = DATA_ROOT.path_join("puzzles").path_join("words_ru.json")
	var data: Variant = load_json(path) if FileAccess.file_exists(path) else null
	return (data as Dictionary) if data is Dictionary else {}


## Программы героя (docs/tech/terminal-spec.md). Пустой словарь, если файла нет.
static func programs() -> Dictionary:
	var path: String = DATA_ROOT.path_join("programs.json")
	var data: Variant = load_json(path) if FileAccess.file_exists(path) else null
	return (data as Dictionary) if data is Dictionary else {}


## Предметы инвентаря (docs/gameplay/hacking.md). Пустой словарь, если файла нет.
## Оформление терминала: заставка по уровню ОС. Нет файла — пустой словарь, терминал не ломается.
static func terminal() -> Dictionary:
	var data: Variant = load_json("res://data/terminal.json")
	return data as Dictionary if data is Dictionary else {}


static func items() -> Dictionary:
	var path: String = DATA_ROOT.path_join("items.json")
	var data: Variant = load_json(path) if FileAccess.file_exists(path) else null
	return (data as Dictionary) if data is Dictionary else {}


## Мысли героя о потребностях. Нет файла — пустой словарь: реплики просто не показываются.
static func needs() -> Dictionary:
	var data: Variant = load_json("res://data/needs.json")
	return data as Dictionary if data is Dictionary else {}


## Каталог доставки еды. Нет файла — пустой словарь: магазин пуст.
static func shop() -> Dictionary:
	var data: Variant = load_json("res://data/shop.json")
	return data as Dictionary if data is Dictionary else {}


## Письма: один файл — одно письмо, по полю id.
static func mail() -> Dictionary:
	return load_dir(DATA_ROOT.path_join("mail"))


## Диалоги (docs/tech/dialogue-format.md): один файл — один диалог, по полю id.
static func dialogues() -> Dictionary:
	return load_dir(DATA_ROOT.path_join("dialogues"))


## Кто говорит в диалогах: подпись, портрет, цвет.
static func characters() -> Dictionary:
	return _dict("res://data/characters.json")


## Имена — подстановки {name_*} в текстах.
static func names() -> Dictionary:
	return _dict("res://data/names.json")


## Имена и названия, которые красятся внутри реплик: [{character | role, forms, when}].
static func name_colors() -> Array:
	return _dict("res://data/name_colors.json").get("names", []) as Array


## Статьи справочника, они же термины с подсказкой (docs/gameplay/notebook.md). Кэшируются целиком: их
## спрашивает каждая реплика и каждая буква поиска (и тест может подложить свои).
static func notes() -> Dictionary:
	if not _cache.has("@notes"):
		_cache["@notes"] = load_dir(DATA_ROOT.path_join("notes"))
	return _cache["@notes"] as Dictionary


## Разделы справочника по порядку: [{id, title}].
static func note_sections() -> Array:
	return _dict("res://data/note_sections.json").get("sections", []) as Array


static func _dict(path: String) -> Dictionary:
	var data: Variant = load_json(path) if FileAccess.file_exists(path) else null
	return (data as Dictionary) if data is Dictionary else {}


## Сообщения мессенджера (docs/gameplay/messages.md): один файл — одно сообщение.
static func messages() -> Dictionary:
	return load_dir(DATA_ROOT.path_join("messages"))


## Локации (docs/gameplay/locations.md): один файл — одна локация.
## Кэшируются целиком: сцена спрашивает их на каждый клик (и тест может подложить свою).
static func locations() -> Dictionary:
	if not _cache.has("@locations"):
		_cache["@locations"] = load_dir(DATA_ROOT.path_join("locations"))
	return _cache["@locations"] as Dictionary


## Квесты и узлы кэшируются целиком: строка цели с отсчётом спрашивает квесты каждый кадр, а обход папок на
## диске стоил 2 мс за вызов (кадр растягивался с 4 до 36 мс, 25.12.2026).
static func quests() -> Dictionary:
	if not _cache.has("@quests"):
		var all: Dictionary = {}
		for sub: String in ["main", "side", "radiant"]:
			all.merge(load_dir(DATA_ROOT.path_join("quests").path_join(sub)))
		_cache["@quests"] = all
	return _cache["@quests"] as Dictionary


static func nodes() -> Dictionary:
	if not _cache.has("@nodes"):
		_cache["@nodes"] = load_dir(DATA_ROOT.path_join("nodes"))
	return _cache["@nodes"] as Dictionary


static func news() -> Dictionary:
	return load_dir(DATA_ROOT.path_join("news"))


static func triggers() -> Dictionary:
	return load_dir(DATA_ROOT.path_join("triggers"))


## Сбросить кэш: после правки JSON в отладке и между тестами.
## Забыть один прочитанный файл: его переписали (режиссёр диалогов), следующее чтение — с диска.
static func forget(path: String) -> void:
	_cache.erase(path)
	# Папки, собранные целиком, могли держать этот файл.
	for key: String in _cache.keys():
		if key.begins_with("@"):
			_cache.erase(key)


static func clear_cache() -> void:
	_cache.clear()
