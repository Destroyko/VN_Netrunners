class_name CharacterNames
extends RefCounted
## Подпись персонажа для игрока (docs/tech/dialogue-format.md, «Персонажи»): одна на все места —
## окно диалога, журнал, мессенджер, уведомления, плашка в кадре.
##
## У персонажа может быть скрытая подпись (`"hidden_name": "???"`): пока игрок не знает имени, везде
## она. Узнал — эффект `{"reveal_name": "<персонаж>"}` в реплике знакомства, отметка в сейве.
## Персонаж без `hidden_name` известен с самого начала. Герой известен, как только игрок ввёл имя.

const VAR_PREFIX: String = "name_known."


static func _def(character: String) -> Dictionary:
	var raw: Variant = DataLoader.characters().get(character, {})
	return raw as Dictionary if raw is Dictionary else {}


static func is_known(character: String) -> bool:
	if character == DialogueRun.HERO and not str(GameState.get_var_or("hero.name", "")).is_empty():
		return true
	return not _def(character).has("hidden_name") or bool(GameState.get_var_or(VAR_PREFIX + character, false))


static func reveal(character: String) -> void:
	GameState.set_var(VAR_PREFIX + character, true)


## Что написать в подписи: имя (с подстановкой `{name_*}`) или скрытая подпись.
static func display(character: String) -> String:
	var def: Dictionary = _def(character)
	if not is_known(character):
		return str(def.get("hidden_name", "???"))
	return DialogueText.with_names(str(def.get("name", character)))
