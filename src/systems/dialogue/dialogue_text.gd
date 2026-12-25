class_name DialogueText
extends RefCounted
## Текст реплики для экрана (docs/tech/dialogue-format.md): подстановка имён `{name_*}` и
## термины `[[id]]` / `[[id|текст]]` — выделены цветом и показывают подсказку из справочника (`Notes`).
##
## Чистые правила: на вход строка из данных, на выход BBCode для RichTextLabel. Ссылка термина —
## `[url=term:<id>]`, окно по наведению показывает `hint(id)`.

const TERM_COLOR: String = "#9fd4ff"
const TERM_PREFIX: String = "term:"
## Границы имени героя в тексте: окно красит его цветом героя, чтобы обращение по имени было видно.
const HERO_OPEN: String = "\u0003"
const HERO_CLOSE: String = "\u0004"


## Имена, которые вводит игрок: метка → переменная состояния. Пока не введено — значение из
## `data/names.json` (заглушка).
const PLAYER_NAMES: Dictionary = {"name_hero": "hero.name", "name_nick_hero": "hero.nick"}


## Подставить имена из `data/names.json`. Неизвестная подстановка остаётся как есть — видно ошибку.
## `mark_hero` — обвести имя героя границами `HERO_OPEN` / `HERO_CLOSE`.
static func with_names(text: String, mark_hero: bool = false) -> String:
	var result: String = text
	if mark_hero:
		result = result.replace("{name_hero}", HERO_OPEN + "{name_hero}" + HERO_CLOSE)
	for key: String in PLAYER_NAMES.keys():
		var entered: String = str(GameState.get_var_or(str(PLAYER_NAMES[key]), ""))
		if not entered.is_empty():
			result = result.replace("{%s}" % key, entered)
	var names: Dictionary = DataLoader.names()
	for key: String in names.keys():
		if key.begins_with("_"):
			continue
		result = result.replace("{%s}" % key, str(names[key]))
	return result


## Текст для окна: имена подставлены, термины — цветные ссылки, остальной BBCode экранирован.
## `term_color` — цвет терминов; окно передаёт цвет роли своей темы. `mono_commands` — команды терминала
## шрифтом консоли (справочник). `hero_color` — цвет имени героя: с ним красятся и остальные имена (`NameColors`); пусто —
## имена как остальной текст.
static func to_bbcode(text: String, term_color: String = TERM_COLOR, mono_commands: bool = false, hero_color: String = "") -> String:
	var source: String = with_names(text, not hero_color.is_empty()).replace("[", "\u0001").replace("]", "\u0002")
	var out: String = ""
	var rest: String = source
	while true:
		var open: int = rest.find("\u0001\u0001")
		if open < 0:
			break
		var close: int = rest.find("\u0002\u0002", open)
		if close < 0:
			break
		out += tint_names(_escape(rest.substr(0, open)), hero_color)
		var inner: String = rest.substr(open + 2, close - open - 2)
		var parts: PackedStringArray = inner.split("|", true, 1)
		var id: String = parts[0].strip_edges()
		var label: String = parts[1] if parts.size() > 1 else title(id)
		label = _tint_hero(_escape(label), hero_color)
		if mono_commands and Notes.is_command(id):
			label = "[code]%s[/code]" % label
		out += "[color=%s][url=%s%s]%s[/url][/color]" % [term_color, TERM_PREFIX, id, label]
		rest = rest.substr(close + 2)
	return out + tint_names(_escape(rest), hero_color)


## Имена цветом: герой — по границам, остальные — по списку. Текст уже экранирован. Имя героя ввёл игрок, и
## оно может совпасть с чужим, поэтому внутри границ список не ищем.
static func tint_names(bb: String, hero_color: String) -> String:
	if hero_color.is_empty():
		return bb
	var out: String = ""
	for part: String in bb.split(HERO_CLOSE):
		var open: int = part.find(HERO_OPEN)
		if open < 0:
			out += NameColors.tint(part)
			continue
		out += NameColors.tint(part.substr(0, open)) + _tint_hero(part.substr(open) + HERO_CLOSE, hero_color)
	return out


static func _tint_hero(bb: String, hero_color: String) -> String:
	return bb.replace(HERO_OPEN, "[color=%s]" % hero_color).replace(HERO_CLOSE, "[/color]")


## Текст без разметки — для журнала и тестов: «[[passhound]]» → «passhound».
static func plain(text: String, mark_hero: bool = false) -> String:
	var source: String = with_names(text, mark_hero)
	var regex := RegEx.create_from_string("\\[\\[([^\\]|]+)(\\|([^\\]]*))?\\]\\]")
	var out: String = ""
	var from: int = 0
	for m: RegExMatch in regex.search_all(source):
		out += source.substr(from, m.get_start() - from)
		out += m.get_string(3) if m.get_string(2) != "" else title(m.get_string(1).strip_edges())
		from = m.get_end()
	return out + source.substr(from)


static func title(id: String) -> String:
	return str(Notes.definition(id).get("title", id))


static func hint(id: String) -> String:
	return str(Notes.definition(id).get("hint", ""))


## Все термины в тексте — для валидатора.
static func terms(text: String) -> PackedStringArray:
	var found: PackedStringArray = []
	var regex := RegEx.create_from_string("\\[\\[([^\\]|]+)(\\|[^\\]]*)?\\]\\]")
	for m: RegExMatch in regex.search_all(text):
		found.append(m.get_string(1).strip_edges())
	return found


## Квадратные скобки в обычном тексте — не разметка: показываем их как есть.
static func _escape(text: String) -> String:
	return text.replace("\u0001", "[lb]").replace("\u0002", "[rb]")
