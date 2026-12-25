class_name NameColors
extends RefCounted
## Имена и названия внутри реплик своим цветом (docs/tech/dialogue-format.md, «Персонажи»): список с
## падежами — `data/name_colors.json`, поэтому новые тексты красятся сами, без разметки в реплике.
##
## Имя, которого игрок ещё не знает (`CharacterNames`), и запись с невыполненным `when` не красятся:
## цвет не должен рассказывать раньше сюжета.

const THEME_ID: String = "dialogue"


## Покрасить имена в тексте, где скобки уже экранированы и своих тегов нет.
static func tint(bb: String) -> String:
	var colors: Dictionary = _active()
	if colors.is_empty():
		return bb
	var forms: Array = colors.keys()
	# Длинные раньше: «Макс Миллер» целиком, а не одно «Макс».
	forms.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	var quoted: PackedStringArray = []
	for form: String in forms:
		quoted.append("\\Q%s\\E" % form)
	# Границы слова — по буквам любого алфавита: `\b` кириллицу может не считать буквами.
	var regex := RegEx.create_from_string("(?<![\\p{L}\\p{N}_])(?:%s)(?![\\p{L}\\p{N}_])" % "|".join(quoted))
	var out: String = ""
	var from: int = 0
	for m: RegExMatch in regex.search_all(bb):
		out += bb.substr(from, m.get_start() - from)
		out += "[color=%s]%s[/color]" % [colors[m.get_string()], m.get_string()]
		from = m.get_end()
	return out + bb.substr(from)


## Форма имени → цвет, только то, что красить уже можно.
static func _active() -> Dictionary:
	var found: Dictionary = {}
	for entry: Dictionary in DataLoader.name_colors():
		var who: String = str(entry.get("character", ""))
		if not who.is_empty() and not CharacterNames.is_known(who):
			continue
		if not Conditions.check_all(entry.get("when", []) as Array):
			continue
		var color: Color = GameTheme.color(str(entry.get("role", "text")), THEME_ID)
		if not who.is_empty():
			color = Color(str((DataLoader.characters().get(who, {}) as Dictionary).get("color", "")))
		for form: Variant in entry.get("forms", []) as Array:
			found[DialogueText.with_names(str(form))] = "#" + color.to_html(false)
	return found
