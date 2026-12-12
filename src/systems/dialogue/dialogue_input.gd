class_name DialogueInput
extends RefCounted
## Ввод текста в диалоге (docs/tech/dialogue-format.md, «Ввод текста»): проверка и приведение того,
## что набрал игрок. Чистые правила: на вход строка из поля, на выход {ok, value, error}.
##
## Решено 12.12.2026: 2–16 символов, буквы любого алфавита, пробел и дефис; пробелы по краям
## обрезаются, первая буква — заглавная. Пустое не проходит; значения по умолчанию нет.

const DEFAULT_MIN: int = 2
const DEFAULT_MAX: int = 16


## Пропустить ли строку. `min_len` / `max_len` — из узла диалога (по умолчанию 2 и 16).
static func clean(text: String, min_len: int = DEFAULT_MIN, max_len: int = DEFAULT_MAX) -> Dictionary:
	var value: String = text.strip_edges()
	if value.length() < min_len:
		return {"ok": false, "value": value, "error": Loc.t("слишком коротко")}
	if value.length() > max_len:
		return {"ok": false, "value": value, "error": Loc.t("слишком длинно")}
	for i: int in value.length():
		var ch: String = value[i]
		if ch == " " or ch == "-":
			continue
		# Буква любого алфавита: у неё есть верхний и нижний регистр.
		if ch.to_upper() == ch.to_lower():
			return {"ok": false, "value": value, "error": Loc.t("только буквы, пробел и дефис")}
	value = value.substr(0, 1).to_upper() + value.substr(1)
	return {"ok": true, "value": value, "error": ""}
