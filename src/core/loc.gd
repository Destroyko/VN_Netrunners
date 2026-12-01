class_name Loc
extends RefCounted
## Языки и переводы (docs/tech/localization.md). Исходный язык — русский: ключ перевода — сам
## русский текст, перевода нет — показывается он же (как у Godot и Ren'Py, «old → new»).
##
## Переводы — gettext `.po` в папках `translations/<язык>/`: в игре (`res://`), рядом с exe и в
## папке пользователя. Мододел кладёт туда папку — язык появляется в настройках без сборки игры.
##
## Почему static, а не автозагрузка: перевод нужен в чистой логике, тестах и инструментах, а
## состояние у него одно и живёт в `TranslationServer` движка.

const SOURCE: String = "ru"
const FOLDER: String = "translations"

## Какие языки уже загружены в `TranslationServer` (чтобы не грузить дважды).
static var _loaded: Dictionary = {}


## Перевести строку кода или данных. Работает и в static-функциях, где `tr()` недоступен.
static func t(text: String) -> String:
	if text.is_empty() or not is_translating():
		return text
	return String(TranslationServer.translate(text))


## С числом: формы множественного числа берутся из `.po` («найдено узлов: %d»). Без перевода —
## исходная строка (русские формы задаёт сам текст «… : N», без склонения).
static func tn(text: String, plural: String, n: int) -> String:
	if not is_translating():
		return text
	return String(TranslationServer.translate_plural(text, plural, n))


## Переводит ли сейчас игра: язык не исходный и для него загружен перевод.
static func is_translating() -> bool:
	var locale: String = TranslationServer.get_locale().substr(0, 2)
	return locale != SOURCE and _loaded.has(locale)


## Название языка для списка выбора — на самом этом языке: игрок узнаёт свой, даже не понимая
## текущего. Неизвестный код — название из движка.
static func language_name(lang: String) -> String:
	const NAMES: Dictionary = {"ru": "Русский", "en": "English"}
	if NAMES.has(lang):
		return str(NAMES[lang])
	return TranslationServer.get_locale_name(lang)


## Где искать папку переводов: в игре, рядом с exe (мододел), в папке пользователя.
static func folders() -> PackedStringArray:
	return PackedStringArray([
		"res://".path_join(FOLDER),
		OS.get_executable_path().get_base_dir().path_join(FOLDER),
		"user://".path_join(FOLDER),
	])


## Языки, которые можно выбрать: исходный и все, у кого нашлась папка с `.po`.
static func available() -> PackedStringArray:
	var found: PackedStringArray = [SOURCE]
	for root: String in folders():
		if not DirAccess.dir_exists_absolute(root):
			continue
		for lang: String in DirAccess.get_directories_at(root):
			if not found.has(lang) and not _po_files(root.path_join(lang)).is_empty():
				found.append(lang)
	return found


## Язык по умолчанию при первом запуске: русский, если система русская, иначе английский —
## если он есть; нет — русский (решено 26.11.2026).
static func system_default() -> String:
	if OS.get_locale_language() == SOURCE:
		return SOURCE
	return "en" if available().has("en") else SOURCE


## Включить язык. Пусто — по умолчанию системы. Тексты данных переводятся при чтении, поэтому
## при смене языка кэш данных сбрасывается — следующее чтение уже на новом языке.
static func set_language(lang: String) -> void:
	var wanted: String = lang if not lang.is_empty() else system_default()
	if wanted != SOURCE and not _loaded.has(wanted):
		_load_language(wanted)
	if TranslationServer.get_locale() == wanted:
		return
	TranslationServer.set_locale(wanted)
	DataLoader.clear_cache()


## Перевести тексты в данных, прочитанных из JSON: все строки на исходном языке, кроме служебных
## полей `_…` (заметки для людей). Id и пути латиницей не трогаются — в них нет кириллицы.
static func translate_data(data: Variant) -> Variant:
	if not is_translating():
		return data
	return _walk(data)


static func _walk(value: Variant) -> Variant:
	if value is String:
		return t(value) if is_source_text(value) else value
	if value is Array:
		var list: Array = value as Array
		for i: int in list.size():
			list[i] = _walk(list[i])
		return list
	if value is Dictionary:
		var dict: Dictionary = value as Dictionary
		for key: Variant in dict.keys():
			if not str(key).begins_with("_"):
				dict[key] = _walk(dict[key])
		return dict
	return value


## Строка на исходном языке — в ней есть кириллица. По этому признаку сборщик шаблона и перевод
## данных отличают текст для игрока от id, путей и чисел.
static func is_source_text(text: String) -> bool:
	for i: int in text.length():
		var code: int = text.unicode_at(i)
		if (code >= 0x0400 and code <= 0x04FF):
			return true
	return false


static func _load_language(lang: String) -> void:
	for root: String in folders():
		for path: String in _po_files(root.path_join(lang)):
			var translation: Translation = load(path) as Translation
			if translation == null:
				push_warning("Loc: не читается перевод %s" % path)
				continue
			translation.locale = lang
			TranslationServer.add_translation(translation)
			_loaded[lang] = true


static func _po_files(dir: String) -> PackedStringArray:
	var files: PackedStringArray = []
	if not DirAccess.dir_exists_absolute(dir):
		return files
	for name: String in DirAccess.get_files_at(dir):
		if name.ends_with(".po"):
			files.append(dir.path_join(name))
	return files
