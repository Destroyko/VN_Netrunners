class_name PotBuilder
extends RefCounted
## Сборщик шаблона перевода `game.pot` (docs/tech/localization.md): все тексты для игрока из кода
## и данных в одном файле gettext. Переводчик копирует шаблон в `translations/<язык>/game.po` и
## заполняет; новая версия игры — шаблон пересобирается, новые строки видны (Poedit: «обновить
## из шаблона»).
##
## Текст для игрока узнаётся по кириллице: исходный язык — русский, а id, пути и числа — латиницей.
## Сообщения разработчику (`push_error`, валидаторы, консоль F1) в шаблон не идут.

## Код, который видит только разработчик: проверки данных и консоль разработчика.
const SKIP_CODE: PackedStringArray = ["res://src/debug/", "validator.gd", "puzzle_report.gd", "balance_sim.gd"]
## Строки кода с этими вызовами — сообщения разработчику.
const DEV_CALLS: PackedStringArray = ["push_error", "push_warning", "printerr", "print(", "assert"]

## msgid → места, где встречается ("файл:строка").
var entries: Dictionary = {}

var _literal := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")


## Все строки для игрока из скрипта: литералы с кириллицей вне комментариев и сообщений разработчику.
func add_code(path: String, source: String) -> void:
	for skip: String in SKIP_CODE:
		if path.contains(skip):
			return
	var lines: PackedStringArray = source.split("\n")
	for i: int in lines.size():
		var line: String = lines[i]
		var code: String = line.strip_edges()
		if code.begins_with("#") or is_dev_line(code):
			continue
		for found: RegExMatch in _literal.search_all(line):
			# Литерал внутри комментария в конце строки — не текст для игрока.
			if line.substr(0, found.get_start()).contains("#") and not _inside_string(line, found.get_start()):
				continue
			var raw: String = found.get_string(1)
			if Loc.is_source_text(raw):
				_add(raw, "%s:%d" % [path, i + 1])


## Все строки для игрока из данных (JSON): значения с кириллицей, кроме служебных полей `_…`.
func add_data(path: String, value: Variant) -> void:
	if value is String:
		if Loc.is_source_text(value):
			_add(escape(value), path)
	elif value is Array:
		for item: Variant in value as Array:
			add_data(path, item)
	elif value is Dictionary:
		var dict: Dictionary = value as Dictionary
		for key: Variant in dict.keys():
			if not str(key).begins_with("_"):
				add_data(path, dict[key])


## Шаблон целиком: заголовок и строки по алфавиту мест, где встретились впервые.
func render() -> String:
	var out: PackedStringArray = [
		"# Шаблон перевода VN-netrunners. Собран tools/build_pot.gd, руками не править.",
		"msgid \"\"",
		"msgstr \"\"",
		"\"Content-Type: text/plain; charset=UTF-8\\n\"",
		"\"Source-Language: ru\\n\"",
		"",
	]
	for msgid: String in entries.keys():
		for place: String in entries[msgid] as Array:
			out.append("#: %s" % place)
		out.append("msgid \"%s\"" % msgid)
		out.append("msgstr \"\"")
		out.append("")
	return "\n".join(out)


## Строка в виде msgid: те же экранирования, что в GDScript (\n, \", \\).
static func escape(text: String) -> String:
	return text.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n").replace("\t", "\\t")


func _add(msgid: String, place: String) -> void:
	# Array, а не PackedStringArray: тот копируется по значению, и дописанное место потерялось бы.
	if not entries.has(msgid):
		entries[msgid] = []
	(entries[msgid] as Array).append(place)


static func is_dev_line(code: String) -> bool:
	for call: String in DEV_CALLS:
		if code.contains(call):
			return true
	return false


## Стоит ли позиция `at` внутри строкового литерала (по счёту кавычек до неё).
func _inside_string(line: String, at: int) -> bool:
	var hash_at: int = line.find("#")
	var quotes: int = 0
	for i: int in hash_at:
		if line[i] == "\"" and (i == 0 or line[i - 1] != "\\"):
			quotes += 1
	# Решётка внутри строки (нечётное число кавычек до неё) — не комментарий.
	return quotes % 2 == 1
