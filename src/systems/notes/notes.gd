class_name Notes
extends RefCounted
## Справочник (docs/gameplay/notebook.md): статьи из `data/notes/`, какие из них игрок уже встретил и
## какие прочитал. Подсказка у кликабельного слова в диалоге — строка `hint` той же статьи.
##
## Чистые правила без сцен. Статья появляется эффектом `add_note`, вместе с термином в показанной
## реплике, с открытой памяткой из письма и по ссылке из открытой статьи. Остальных статей для
## интерфейса и поиска нет: их названия выдали бы, что ждёт впереди.
##
## Команды терминала лежат в одной статье `commands`: у каждой своя запись `cmd_dc` (подсказка в диалоге,
## строка в статье), но открывается, встречается и читается вся статья. Запись собирается из справки
## `TerminalHelp`, поэтому `help dc` и справочник говорят одно и то же; файл `data/notes/cmd_dc.json`
## добавляет к ней пример и полный текст.

## Встреченные статьи: {id: прочитана ли}.
const VAR_KNOWN: String = "notes.known"
const COMMAND_PREFIX: String = "cmd_"
## Статья со всеми командами; в её данных — группы `groups`: [{title, commands: [cmd_…]}].
const COMMANDS: String = "commands"
## С какой длины слово запроса ищется и в тексте статьи, а не только в названии.
const FULL_TEXT_FROM: int = 3


## Статья: {id, title, hint, section, text, syntax, example}. Нет такой — пусто.
static func definition(id: String) -> Dictionary:
	var data: Dictionary = DataLoader.notes().get(id, {}) as Dictionary
	if data.is_empty() and not is_command(id):
		return {}
	var note: Dictionary = {"id": id, "title": id, "hint": "", "section": "", "text": "", "syntax": "", "example": ""}
	if is_command(id):
		var command: String = id.trim_prefix(COMMAND_PREFIX)
		var help: Array = TerminalHelp.COMMANDS[command] as Array
		var about: String = Loc.t(str(help[1]))
		note.merge({"title": command, "hint": about.left(1).to_upper() + about.substr(1) + ".",
			"syntax": Loc.t(str(help[0]))}, true)
	note.merge(data, true)
	for field: String in ["title", "hint", "text"]:
		note[field] = DialogueText.with_names(str(note[field]))
	return note


static func exists(id: String) -> bool:
	return DataLoader.notes().has(id) or is_command(id)


static func is_command(id: String) -> bool:
	return id.begins_with(COMMAND_PREFIX) and TerminalHelp.COMMANDS.has(id.trim_prefix(COMMAND_PREFIX))


## Статья, в которой лежит запись: у команды — общая, у остальных — своя.
static func article_of(id: String) -> String:
	return COMMANDS if is_command(id) else id


## Группы статьи о командах: [{title, commands: [cmd_…]}].
static func command_groups() -> Array:
	return (DataLoader.notes().get(COMMANDS, {}) as Dictionary).get("groups", []) as Array


## Команды статьи подряд, в порядке групп.
static func listed_commands() -> PackedStringArray:
	var result: PackedStringArray = []
	for group: Dictionary in command_groups():
		for id: String in group["commands"] as Array:
			result.append(id)
	return result


# --- Что игрок уже встретил -----------------------------------------------------------

## Добавить статью. true — её раньше не было. Команда добавляет общую статью о командах.
static func add(note_id: String) -> bool:
	var id: String = article_of(note_id)
	if not exists(id):
		push_error("Notes: нет статьи в data/notes: %s" % id)
		return false
	if is_known(id):
		return false
	_set_read(id, false)
	EventBus.note_added.emit(id)
	return true


static func is_known(id: String) -> bool:
	return _known().has(article_of(id))


static func is_read(id: String) -> bool:
	return bool(_known().get(article_of(id), false))


## Игрок открыл статью: она прочитана, а всё, на что она ссылается, тоже появилось — каждая ссылка
## работает. Незнакомую статью открыть нельзя.
static func open(note_id: String) -> bool:
	var id: String = article_of(note_id)
	if not is_known(id) or not exists(id):
		return false
	if not is_read(id):
		_set_read(id, true)
		EventBus.note_read.emit(id)
	for part: String in ([id] if id != COMMANDS else Array(listed_commands())):
		for link: String in DialogueText.terms(str(definition(part)["text"])):
			add(link)
	return true


static func unread_count() -> int:
	return Array(known()).filter(func(id: String) -> bool: return not is_read(id)).size()


## Встреченные статьи в порядке появления; пропавшие из данных (старый сейв) и отдельные
## команды не показываются.
static func known() -> PackedStringArray:
	var result: PackedStringArray = []
	for id: String in _known().keys():
		if exists(id) and not is_command(id):
			result.append(id)
	return result


# --- Список и поиск ---------------------------------------------------------------------

## Разделы со встреченными статьями: [{id, title, notes: [id]}], статьи по алфавиту. Пустых разделов нет.
## `query` — фильтр: остаются только подходящие статьи (`matches`).
static func sections(query: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for section: Dictionary in DataLoader.note_sections():
		var ids: Array = Array(known()).filter(func(id: String) -> bool:
			return str(definition(id)["section"]) == str(section["id"]) and matches(id, query))
		if not ids.is_empty():
			ids.sort_custom(_by_title)
			result.append({"id": str(section["id"]), "title": str(section["title"]), "notes": ids})
	return result


static func section_title(section_id: String) -> String:
	for section: Dictionary in DataLoader.note_sections():
		if str(section["id"]) == section_id:
			return str(section["title"])
	return ""


## Подходит ли статья под запрос: каждое слово есть в названии, а от трёх букв — и в подсказке, синтаксисе
## или тексте. Одна буква нашлась бы почти в любом тексте, и фильтр ничего бы не сужал. Статью о командах
## находит и любая её команда.
static func matches(id: String, query: String) -> bool:
	return _matches(id, query) or (id == COMMANDS and not find_command(query).is_empty())


## Команда, к которой ведёт запрос: сначала имя целиком, потом его начало, потом остальное. Нет — "".
static func find_command(query: String) -> String:
	var name: String = _plain(query).strip_edges()
	if name.is_empty():
		return ""
	var listed: Array = Array(listed_commands())
	if listed.has(COMMAND_PREFIX + name):
		return COMMAND_PREFIX + name
	for id: String in listed:
		if id.begins_with(COMMAND_PREFIX + name):
			return id
	for id: String in listed:
		if _matches(id, query):
			return id
	return ""


static func _matches(id: String, query: String) -> bool:
	var note: Dictionary = definition(id)
	var title: String = _plain(str(note["title"]))
	var rest: String = _plain("%s %s %s" % [note["hint"], note["syntax"], DialogueText.plain(str(note["text"]))])
	for word: String in _plain(query).split(" ", false):
		if not title.contains(word) and (word.length() < FULL_TEXT_FROM or not rest.contains(word)):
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
