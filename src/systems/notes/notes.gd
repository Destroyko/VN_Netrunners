class_name Notes
extends RefCounted
## Справочник (docs/gameplay/notebook.md): статьи из `data/notes/`, какие из них игрок уже встретил и
## какие прочитал. Подсказка у кликабельного слова в диалоге — строка `hint` той же статьи.
##
## Чистые правила без сцен. Статья появляется эффектом `add_note`, вместе с термином в показанной
## реплике, с открытой памяткой из письма и по ссылке из открытой статьи. Остальных статей для
## интерфейса и поиска нет: их названия выдали бы, что ждёт впереди.
##
## Статьи о командах терминала (`cmd_dc`) собираются из справки `TerminalHelp`, поэтому `help dc` и
## справочник говорят одно и то же. Файл `data/notes/cmd_dc.json` может добавить к ним текст.

## Встреченные статьи: {id: прочитана ли}.
const VAR_KNOWN: String = "notes.known"
const COMMAND_PREFIX: String = "cmd_"
const COMMANDS_SECTION: String = "commands"


## Статья: {id, title, hint, section, text, syntax}. Нет такой — пусто.
static func definition(id: String) -> Dictionary:
	var data: Dictionary = DataLoader.notes().get(id, {}) as Dictionary
	if data.is_empty() and not is_command(id):
		return {}
	var note: Dictionary = {"id": id, "title": id, "hint": "", "section": "", "text": "", "syntax": ""}
	if is_command(id):
		var command: String = id.trim_prefix(COMMAND_PREFIX)
		var help: Array = TerminalHelp.COMMANDS[command] as Array
		var about: String = Loc.t(str(help[1]))
		note.merge({"title": command, "hint": about.left(1).to_upper() + about.substr(1) + ".",
			"section": COMMANDS_SECTION, "syntax": Loc.t(str(help[0]))}, true)
	note.merge(data, true)
	for field: String in ["title", "hint", "text"]:
		note[field] = DialogueText.with_names(str(note[field]))
	return note


static func exists(id: String) -> bool:
	return DataLoader.notes().has(id) or is_command(id)


static func is_command(id: String) -> bool:
	return id.begins_with(COMMAND_PREFIX) and TerminalHelp.COMMANDS.has(id.trim_prefix(COMMAND_PREFIX))


# --- Что игрок уже встретил -----------------------------------------------------------

## Добавить статью. true — её раньше не было.
static func add(id: String) -> bool:
	if not exists(id):
		push_error("Notes: нет статьи в data/notes: %s" % id)
		return false
	if is_known(id):
		return false
	_set_read(id, false)
	EventBus.note_added.emit(id)
	return true


static func is_known(id: String) -> bool:
	return _known().has(id)


static func is_read(id: String) -> bool:
	return bool(_known().get(id, false))


## Игрок открыл статью: она прочитана, а всё, на что она ссылается, тоже появилось — каждая ссылка
## работает. Незнакомую статью открыть нельзя.
static func open(id: String) -> bool:
	if not is_known(id) or not exists(id):
		return false
	if not is_read(id):
		_set_read(id, true)
		EventBus.note_read.emit(id)
	for link: String in DialogueText.terms(str(definition(id)["text"])):
		add(link)
	return true


static func unread_count() -> int:
	return Array(known()).filter(func(id: String) -> bool: return not is_read(id)).size()


## Встреченные статьи в порядке появления; пропавшие из данных (старый сейв) не показываются.
static func known() -> PackedStringArray:
	var result: PackedStringArray = []
	for id: String in _known().keys():
		if exists(id):
			result.append(id)
	return result


# --- Список и поиск ---------------------------------------------------------------------

## Разделы со встреченными статьями: [{title, notes: [id]}], статьи по алфавиту. Пустых разделов нет.
static func sections() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for section: Dictionary in DataLoader.note_sections():
		var ids: Array = Array(known()).filter(func(id: String) -> bool:
			return str(definition(id)["section"]) == str(section["id"]))
		if not ids.is_empty():
			ids.sort_custom(_by_title)
			result.append({"title": str(section["title"]), "notes": ids})
	return result


static func section_title(section_id: String) -> String:
	for section: Dictionary in DataLoader.note_sections():
		if str(section["id"]) == section_id:
			return str(section["title"])
	return ""


## Встреченные статьи, где есть все слова запроса: сначала совпавшие названием.
static func search(query: String) -> PackedStringArray:
	var words: PackedStringArray = _plain(query).split(" ", false)
	var by_title: Array = []
	var by_text: Array = []
	for id: String in known():
		var note: Dictionary = definition(id)
		var title: String = _plain(str(note["title"]))
		var all: String = _plain("%s %s %s %s" % [title, note["hint"], note["syntax"], DialogueText.plain(str(note["text"]))])
		if _has_all(title, words):
			by_title.append(id)
		elif _has_all(all, words):
			by_text.append(id)
	by_title.sort_custom(_by_title)
	by_text.sort_custom(_by_title)
	return PackedStringArray(by_title + by_text)


static func _has_all(text: String, words: PackedStringArray) -> bool:
	for word: String in words:
		if not text.contains(word):
			return false
	return true


## Для поиска: регистр и «ё» не важны.
static func _plain(text: String) -> String:
	return text.to_lower().replace("ё", "е")


static func _by_title(a: String, b: String) -> bool:
	return _plain(str(definition(a)["title"])) < _plain(str(definition(b)["title"]))


static func _known() -> Dictionary:
	return GameState.get_var_or(VAR_KNOWN, {}) as Dictionary


static func _set_read(id: String, read: bool) -> void:
	var all: Dictionary = _known().duplicate()
	all[id] = read
	GameState.set_var(VAR_KNOWN, all)
