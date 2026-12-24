class_name DashCheck
extends RefCounted
## Длинные тире в текстах для игрока (docs/story/voice.md, «Общие правила»). Такого знака нет на
## клавиатуре, и текст с ним выглядит написанным нейросетью.
##
## Смотрит все JSON в data/ (кроме полей с «_») и строковые литералы src/. Комментарии, консоль F1 и
## сообщения разработчику пропускает: их игрок не видит.

# Кодами: иначе проверка находила бы саму себя.
const MARKS: PackedStringArray = ["\u2014", "\u2013"]

var _literal := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")


static func has_dash(text: String) -> bool:
	for mark: String in MARKS:
		if text.contains(mark):
			return true
	return false


## Все находки проекта: ["файл: строка с тире"].
func scan_project() -> PackedStringArray:
	var found: PackedStringArray = []
	for path: String in _files("res://data", ".json"):
		found.append_array(in_data(path, JSON.parse_string(FileAccess.get_file_as_string(path))))
	for path: String in _files("res://src", ".gd"):
		found.append_array(in_code(path, FileAccess.get_file_as_string(path)))
	return found


func in_data(path: String, value: Variant) -> PackedStringArray:
	var found: PackedStringArray = []
	if value is String and has_dash(value as String):
		found.append("%s: %s" % [path, (value as String).left(80)])
	elif value is Array:
		for item: Variant in value as Array:
			found.append_array(in_data(path, item))
	elif value is Dictionary:
		for key: Variant in (value as Dictionary).keys():
			if not str(key).begins_with("_"):
				found.append_array(in_data(path, (value as Dictionary)[key]))
	return found


func in_code(path: String, source: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for skip: String in PotBuilder.SKIP_CODE:
		if path.contains(skip):
			return found
	var lines: PackedStringArray = source.split("\n")
	for i: int in lines.size():
		var code: String = lines[i].strip_edges()
		if not has_dash(code) or code.begins_with("#") or PotBuilder.is_dev_line(code):
			continue
		for hit: RegExMatch in _literal.search_all(code):
			if has_dash(hit.get_string(1)) and not code.left(hit.get_start()).contains("# "):
				found.append("%s:%d: %s" % [path, i + 1, hit.get_string(1)])
	return found


func _files(root: String, ext: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for name: String in DirAccess.get_files_at(root):
		if name.ends_with(ext):
			found.append(root.path_join(name))
	for dir: String in DirAccess.get_directories_at(root):
		found.append_array(_files(root.path_join(dir), ext))
	return found
