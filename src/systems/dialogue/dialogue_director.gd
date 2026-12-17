class_name DialogueDirector
extends RefCounted
## Режиссёр диалогов (docs/tech/dialogue-format.md, «Режиссёр диалогов»): инструмент разработчика.
## Поза и эмоция под реплику пишутся прямо в файл диалога, в поля `pose` и `emotion` узла.
##
## Поля «липкие»: в узле стоит только то, что меняется. Выбрали то же, что держится с прошлых
## реплик, — поле из узла убирается. Файл читается сырым (без перевода) и пишется целиком
## (`JsonWriter`): порядок полей сохраняется, новое поле встаёт сразу за `speaker`.

const DIR: String = "res://data/dialogues"
const FIELDS: PackedStringArray = ["pose", "emotion"]
## Папка, где режиссёр ищет файл диалога ("" — `DIR`). Тесты пишут в копию в user://.
static var dir_override: String = ""


## Файл диалога по id ("" — не нашли). Обычно имя файла и есть id.
static func file_of(dialogue_id: String, dir: String = "") -> String:
	if dir.is_empty():
		dir = dir_override if not dir_override.is_empty() else DIR
	var guess: String = dir.path_join(dialogue_id + ".json")
	if str(_read(guess).get("id", "")) == dialogue_id:
		return guess
	for file_name: String in DirAccess.get_files_at(dir):
		if file_name.ends_with(".json") and str(_read(dir.path_join(file_name)).get("id", "")) == dialogue_id:
			return dir.path_join(file_name)
	return ""


## Записать поле узла: `value` совпадает с `inherited` (держится с прошлых реплик) — поле убирается.
## Возвращает "" или причину отказа.
static func write_field(path: String, node_id: String, field: String, value: String, inherited: String) -> String:
	if not FIELDS.has(field):
		return "поле %s не пишется режиссёром" % field
	var data: Dictionary = _read(path)
	var nodes: Dictionary = data.get("nodes", {}) as Dictionary
	if not nodes.has(node_id):
		return "в %s нет узла %s" % [path, node_id]
	nodes[node_id] = with_field(nodes[node_id] as Dictionary, field, "" if value == inherited else value)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "не удалось записать %s (%d)" % [path, FileAccess.get_open_error()]
	file.store_string(JsonWriter.stringify(data))
	file.close()
	DataLoader.forget(path)
	return ""


## Узел с полем `field` = `value` ("" — без поля). Новое поле — сразу за `speaker` (или первым).
static func with_field(node: Dictionary, field: String, value: String) -> Dictionary:
	var result: Dictionary = {}
	var placed: bool = value.is_empty() or node.has(field)
	if not placed and not node.has("speaker"):
		result[field] = value
		placed = true
	for key: Variant in node.keys():
		if str(key) == field:
			if not value.is_empty():
				result[field] = value
			continue
		result[key] = node[key]
		if not placed and str(key) == "speaker":
			result[field] = value
			placed = true
	return result


## Наряды, в которых есть спрайты персонажа (по файлам `chr_<портрет>_<наряд>_…`).
static func outfits(portrait: String, files: PackedStringArray = DirAccess.get_files_at(DialogueSprite.DIR)) -> PackedStringArray:
	var found: PackedStringArray = []
	var prefix: String = "chr_%s_" % portrait
	for file_name: String in files:
		if not file_name.begins_with(prefix) or not file_name.ends_with(".png"):
			continue
		var outfit: String = file_name.trim_prefix(prefix).get_slice("_", 0)
		if not found.has(outfit):
			found.append(outfit)
	found.sort()
	return found


## Точный файл спрайта сочетания (без отступа к спокойной позе — миниатюра честно пустая).
static func sprite_file(portrait: String, outfit: String, pose: String, emotion: String) -> String:
	return "%s/chr_%s_%s_%s_%s.png" % [DialogueSprite.DIR, portrait, outfit, pose, emotion]


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed as Dictionary if parsed is Dictionary else {}
