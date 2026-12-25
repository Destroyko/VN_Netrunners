class_name DialogueValidator
extends RefCounted
## Проверка диалогов (docs/tech/dialogue-format.md): у узла ровно одно продолжение, ссылки ведут
## в существующие узлы, все узлы достижимы, говорящие и эмоции известны, термины есть в
## глоссарии. Условия и эффекты проверяет общий `Validator`.

## Эмоции и позы спрайтов на MVP (art/characters-in-scenes.md, «Спрайты для диалога»). Последние пять
## нарисованы только у соседки; у другого персонажа вместо них встанет нейтральная (`DialogueSprite`).
const EMOTIONS: PackedStringArray = ["neutral", "smile", "serious", "look_away",
	"soft", "smirk", "doubt", "worried", "surprise"]
const POSES: PackedStringArray = ["calm", "cross", "hold"]
const ENDINGS: PackedStringArray = ["next", "choices", "branch", "end"]
## Переменные, куда узел `input` может писать (имена, которые вводит игрок).
const INPUT_VARS: PackedStringArray = ["hero.name", "hero.nick"]

var errors: PackedStringArray = []
var warnings: PackedStringArray = []


func validate(dialogues: Dictionary, characters: Dictionary, notes: Dictionary) -> void:
	errors.clear()
	warnings.clear()
	for id: String in dialogues.keys():
		_validate_one(id, dialogues[id] as Dictionary, characters, notes)


func _validate_one(id: String, dlg: Dictionary, characters: Dictionary, notes: Dictionary) -> void:
	var where: String = "диалог " + id
	if not id.begins_with("dlg_"):
		errors.append("%s: id должен начинаться с 'dlg_'" % where)
	var nodes: Dictionary = dlg.get("nodes", {}) as Dictionary
	var start: String = str(dlg.get("start", ""))
	if not nodes.has(start):
		errors.append("%s: нет стартового узла '%s'" % [where, start])
		return
	for node_id: String in nodes.keys():
		var node: Dictionary = nodes[node_id] as Dictionary
		var at: String = "%s, узел %s" % [where, node_id]
		var ways: int = 0
		for key: String in ENDINGS:
			if node.has(key):
				ways += 1
		if ways != 1:
			errors.append("%s: нужно ровно одно из next / choices / branch / end" % at)
		if node.has("speaker") and not characters.has(str(node["speaker"])):
			errors.append("%s: неизвестный говорящий '%s'" % [at, node["speaker"]])
		if node.has("emotion") and not EMOTIONS.has(str(node["emotion"])):
			errors.append("%s: неизвестная эмоция '%s'" % [at, node["emotion"]])
		if node.has("pose") and not POSES.has(str(node["pose"])):
			errors.append("%s: неизвестная поза '%s'" % [at, node["pose"]])
		if node.has("topics"):
			var who: Dictionary = characters.get(str(node["topics"]), {}) as Dictionary
			if not who.has("topics"):
				errors.append("%s: у персонажа '%s' нет тем разговора" % [at, node["topics"]])
			# Темы могут кончиться — без своего выбора игрок застрял бы в узле.
			if not (node.get("choices", []) as Array).any(func(c: Dictionary) -> bool: return not c.has("requires")):
				errors.append("%s: рядом с topics нужен выбор без условий («Ничего»)" % at)
		if node.has("input"):
			var spec: Variant = node["input"]
			if not (spec is Dictionary) or not INPUT_VARS.has(str((spec as Dictionary).get("var", ""))):
				errors.append("%s: у input нужна переменная из %s" % [at, ", ".join(INPUT_VARS)])
			if not node.has("next") and not node.has("end"):
				errors.append("%s: после ввода нужен next или end" % at)
		if node.has("fade") and int(node.get("minutes", 0)) < 0:
			errors.append("%s: minutes у затемнения не может быть меньше нуля" % at)
		if node.has("clock") and not (node["clock"] is bool and node.has("fade") and int(node.get("minutes", 0)) > 0):
			errors.append("%s: clock — true или false, рядом нужны fade и minutes" % at)
		if node.has("sound") and not GameSound.known(str(node["sound"])):
			errors.append("%s: нет звука '%s' в data/sounds.json" % [at, node["sound"]])
		if node.has("image"):
			var image: String = str(node["image"])
			# Картинки может ещё не быть — арт идёт параллельно: предупреждение, не ошибка.
			if not image.is_empty() and not ResourceLoader.exists(image):
				warnings.append("%s: нет картинки фона '%s'" % [at, image])
		if bool(node.get("through_black", false)) and not (node.has("image") or node.has("pc_view")):
			errors.append("%s: through_black меняет кадр, рядом нужен image или pc_view" % at)
		if node.has("pc_view") and not (str(node["pc_view"]).is_empty() or PcViewPage.VIEWS.has(str(node["pc_view"]))):
			errors.append("%s: неизвестный экран ПК '%s'" % [at, node["pc_view"]])
		if bool(node.get("below", false)) and not (node.has("fade") and _after_fade(nodes, node_id)):
			errors.append("%s: below — строка под прежней на чёрном экране, нужен fade и fade перед ним" % at)
		if node.has("cut") and not node.has("fade"):
			errors.append("%s: cut бывает только у fade" % at)
		if node.has("blur") and not (node["blur"] is bool and node.has("image")):
			errors.append("%s: blur — true или false и только рядом с image" % at)
		for target: String in _targets(node):
			if not nodes.has(target):
				errors.append("%s: ссылка на несуществующий узел '%s'" % [at, target])
		var texts: Array = [str(node.get("text", ""))]
		for choice: Variant in node.get("choices", []) as Array:
			texts.append(str((choice as Dictionary).get("text", "")))
		for text: String in texts:
			for term: String in DialogueText.terms(text):
				if not notes.has(term) and not Notes.is_command(term):
					errors.append("%s: статьи '%s' нет в data/notes" % [at, term])
	for node_id: String in nodes.keys():
		if not _reachable(nodes, start).has(node_id):
			warnings.append("%s: узел '%s' недостижим" % [where, node_id])


func _targets(node: Dictionary) -> PackedStringArray:
	var found: PackedStringArray = []
	if node.has("next"):
		found.append(str(node["next"]))
	for choice: Variant in node.get("choices", []) as Array:
		if (choice as Dictionary).has("next"):
			found.append(str((choice as Dictionary)["next"]))
	for rule: Variant in node.get("branch", []) as Array:
		found.append(str((rule as Dictionary).get("next", "")))
	return found


func _reachable(nodes: Dictionary, start: String) -> Dictionary:
	var seen: Dictionary = {}
	var stack: Array = [start]
	while not stack.is_empty():
		var current: String = str(stack.pop_back())
		if seen.has(current) or not nodes.has(current):
			continue
		seen[current] = true
		for target: String in _targets(nodes[current] as Dictionary):
			stack.append(target)
	return seen


func _after_fade(nodes: Dictionary, id: String) -> bool:
	return nodes.values().any(func(node: Dictionary) -> bool: return node.has("fade") and str(node.get("next", "")) == id)
