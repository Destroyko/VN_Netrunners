class_name DialogueRun
extends RefCounted
## Один идущий диалог (docs/tech/dialogue-format.md): где мы, какие выборы доступны, что дальше.
## Чистые правила без сцен: окно только показывает `node()` и зовёт `advance()` / `choose()`.
##
## Вход в узел: развилка (`branch`) проходится сразу до первого подходящего узла; эффекты узла
## применяются; реплика пишется в журнал. Узел с `end` — последний.
##
## Спрайт: `pose` и `emotion` узла относятся к тому, кто в кадре (`stage`), — так и на реплике героя
## можно показать реакцию собеседника.
##
## Голос без спрайта: `voice` у узла (реплика из-за двери) или `voice_only` у персонажа — подпись и
## текст есть, в кадр говорящий не встаёт.
##
## Узлы новеллы (решено 12.12.2026): `image` — свой фон диалога (держится до следующего `image`,
## пустая строка — снова сцена); `through_black` рядом с ним — сменить кадр через чёрное, `blur` — размыть или нет; `input` — поле ввода вместо выборов, значение — в переменную
## состояния; `fade` — чёрный экран со строкой, часы проматываются на `minutes`, `below` — строка под прежней. Звонок — `call`
## у самого диалога: на месте собеседника телефон.
##
## Разговор по клику: `topics` у узла с выборами — id персонажа, чьи доступные темы (`CharacterTopics`)
## встают перед собственными выборами узла. Выбранная тема — свой диалог, идёт следом за этим.
##
## Режиссёр (`directing`, tech/dialogue-format.md, «Режиссёр диалогов»): диалог идёт «вхолостую» —
## эффекты, часы и журнал не трогаются, видны все выборы, ввод пропускается; реплики листаются назад.
##
## Сейв посреди диалога (tech/dialogue-format.md): `snapshot()` — где мы и как выглядит кадр,
## `resume()` — вернуться туда же без повторных эффектов (они уже в сейве).

const VAR_JOURNAL: String = "dialogue.journal"
const JOURNAL_LIMIT: int = 300
## Предел переходов подряд без показа реплики: защита от развилок, ведущих по кругу.
const MAX_HOPS: int = 64
## Герой — это игрок: в кадре он не стоит, его реплики собеседника не сменяют.
const HERO: String = "hero"
const DEFAULT_POSE: String = "calm"
## Одиночная мысль героя (`hero_thought`, клик по предмету): диалог из одной реплики, которого нет в данных.
const THOUGHT_ID: String = "hero_thought"
const THOUGHT_NODE: String = "thought"
const DEFAULT_EMOTION: String = "neutral"

## Время и силы до промотки на узле с часами (`clock`); пусто — разговор поднят из сейва, показывать нечего.
var skip_from: Dictionary = {}
var id: String = ""
var node_id: String = ""
var _def: Dictionary = {}
var _finished: bool = false
## Фон диалога сейчас (путь к картинке) — от последнего узла с `image`; "" — поверх сцены.
var background: String = ""
## Размытие кадра под окном (`blur` рядом с `image`, держится вместе с ним); null — как обычно.
var blur: Variant = null
## Экран своего ПК под окном (`pc_view`, держится до следующего); "" — нет.
var pc_view: String = ""
## Кто стоит в кадре: последний говоривший со спрайтом. На репликах героя, автора и мыслях
## собеседник остаётся — видно, как он слушает (решение 14.12.2026). "" — никого.
var stage: String = ""
## Поднят из сейва: окно ставит кадр сразу, без перехода.
var resumed: bool = false
## Поза и эмоция каждого персонажа в этом диалоге — «липкие»: держатся до узла, где их сменили.
var _looks: Dictionary = {}
## Режиссёр: прогон без последствий, с шагом назад.
var directing: bool = false
## Режиссёр: наряд для предпросмотра ("" — по расписанию персонажа).
var preview_outfit: String = ""
## Режиссёр: состояние перед каждым узлом — для шага назад и «что держится с прошлых реплик».
var _history: Array = []


static func definition(dialogue_id: String) -> Dictionary:
	return DataLoader.dialogues().get(dialogue_id, {}) as Dictionary


static func exists(dialogue_id: String) -> bool:
	return not definition(dialogue_id).is_empty()


## Начать диалог. Нет в данных — null.
static func begin(dialogue_id: String, direct: bool = false) -> DialogueRun:
	var def: Dictionary = definition(dialogue_id)
	if def.is_empty():
		push_error("DialogueRun: нет диалога в data/dialogues: %s" % dialogue_id)
		return null
	var run := DialogueRun.new()
	run.id = dialogue_id
	# Режиссёр правит узлы — своя копия, кэш данных не трогается.
	run._def = def.duplicate(true) if direct else def
	run.directing = direct
	run._enter(str(def.get("start", "")))
	return run


## Одна мысль героя в окне диалога.
static func think(text: String) -> DialogueRun:
	var run := DialogueRun.new()
	run.id = THOUGHT_ID
	run._def = _thought_def(text)
	run._enter(THOUGHT_NODE)
	return run


static func _thought_def(text: String) -> Dictionary:
	return {"start": THOUGHT_NODE, "nodes": {THOUGHT_NODE: {"speaker": HERO, "thought": true, "text": text, "end": true}}}


## Где идёт диалог и что в кадре — для сейва. У одиночной мысли в данных текста нет — он тоже здесь.
func snapshot() -> Dictionary:
	var saved: Dictionary = {"id": id, "node": node_id, "stage": stage, "looks": _looks.duplicate(true), "background": background, "blur": blur, "pc_view": pc_view}
	if id == THOUGHT_ID:
		saved["thought"] = str(node().get("text", ""))
	return saved


## Вернуться в диалог по снимку из сейва: тот же узел и кадр, эффекты узла, часы и журнал не
## трогаются. Диалога или узла больше нет (данные поменялись) — null.
static func resume(saved: Dictionary) -> DialogueRun:
	var dialogue_id: String = str(saved.get("id", ""))
	var def: Dictionary = _thought_def(str(saved["thought"])) if saved.has("thought") else definition(dialogue_id)
	var at: String = str(saved.get("node", ""))
	if def.is_empty() or not (def.get("nodes", {}) as Dictionary).has(at):
		return null
	var run := DialogueRun.new()
	run.id = dialogue_id
	run.resumed = true
	run._def = def
	run.node_id = at
	run.stage = str(saved.get("stage", ""))
	run._looks = (saved.get("looks", {}) as Dictionary).duplicate(true)
	run.background = str(saved.get("background", ""))
	run.blur = saved.get("blur")
	run.pc_view = str(saved.get("pc_view", ""))
	return run


func node() -> Dictionary:
	return (_def.get("nodes", {}) as Dictionary).get(node_id, {}) as Dictionary


## Чёрный экран: строки группы, в которой стоит текущий узел `fade`, и номер его строки. Группа — узел и
## следующие за ним по `next` с `below`.
func black_group() -> Dictionary:
	var nodes: Dictionary = _def.get("nodes", {}) as Dictionary
	var first: String = node_id
	var index: int = 0
	while bool((nodes[first] as Dictionary).get("below", false)) and index < nodes.size():
		var before: String = _black_before(nodes, first)
		if before.is_empty():
			break
		first = before
		index += 1
	var lines: Array[String] = [str((nodes[first] as Dictionary)["fade"])]
	var at: String = str((nodes[first] as Dictionary).get("next", ""))
	while nodes.has(at) and bool((nodes[at] as Dictionary).get("below", false)) and lines.size() < nodes.size():
		lines.append(str((nodes[at] as Dictionary).get("fade", "")))
		at = str((nodes[at] as Dictionary).get("next", ""))
	return {"lines": lines, "index": index}


static func _black_before(nodes: Dictionary, id: String) -> String:
	for other: String in nodes:
		var node: Dictionary = nodes[other] as Dictionary
		if node.has("fade") and str(node.get("next", "")) == id:
			return other
	return ""


## Кто первым войдёт в кадр, если сейчас там никого: дальше по `next` до выбора, развилки или
## чёрного экрана. "" — никто.
func coming_on_stage() -> String:
	var nodes: Dictionary = _def.get("nodes", {}) as Dictionary
	var at: String = node_id
	for i: int in nodes.size():
		var step: Dictionary = nodes.get(at, {}) as Dictionary
		var speaker: String = str(step.get("speaker", ""))
		if step.is_empty() or step.has("fade"):
			return ""
		if not speaker.is_empty() and speaker != HERO and not _voice_only(speaker, step):
			return speaker
		at = str(step.get("next", ""))
	return ""


func is_finished() -> bool:
	return _finished


## Выборы, которые игрок видит сейчас (с выполненными `requires`), в порядке данных.
func choices() -> Array:
	var own: Array = node().get("choices", []) as Array
	var who: String = str(node().get("topics", ""))
	if not directing:
		own = own.filter(func(c: Dictionary) -> bool: return Conditions.check_all(c.get("requires", []) as Array))
	var list: Array = []
	for topic: Dictionary in CharacterTopics.all(who) if directing else CharacterTopics.available(who):
		list.append({"text": str(topic["title"]), "topic": str(topic["id"])})
	return list + own


func has_choices() -> bool:
	return node().has("choices")


## Узел ждёт ввода текста (имя героя): дальше — только через `submit`.
func has_input() -> bool:
	return node().has("input") and not directing


## Звонок: весь диалог идёт по телефону — на месте собеседника телефон у уха.
func is_call() -> bool:
	return bool(_def.get("call", false))


## Ввести текст в узел `input`. "" — принято (значение в переменной, диалог пошёл дальше), иначе
## причина для игрока.
func submit(text: String) -> String:
	if _finished or not has_input():
		return ""
	var spec: Dictionary = node().get("input", {}) as Dictionary
	var result: Dictionary = DialogueInput.clean(text, int(spec.get("min", DialogueInput.DEFAULT_MIN)),
		int(spec.get("max", DialogueInput.DEFAULT_MAX)))
	if not bool(result["ok"]):
		return str(result["error"])
	GameState.set_var(str(spec.get("var", "")), str(result["value"]))
	_journal("hero", str(result["value"]), true)
	var current: Dictionary = node()
	if current.has("next"):
		_enter(str(current["next"]))
	else:
		_finished = true
	return ""


## Дальше по `next` (у узла с выборами или вводом — ничего: ждём игрока). Узел с `end` — конец.
func advance() -> void:
	if _finished or has_choices() or has_input():
		return
	var current: Dictionary = node()
	if bool(current.get("end", false)) or not current.has("next"):
		_finished = true
		return
	_enter(str(current["next"]))


## Выбрать ответ: номер среди видимых `choices()`. Пишется в журнал, эффекты применяются.
func choose(index: int) -> bool:
	var visible: Array = choices()
	if _finished or index < 0 or index >= visible.size():
		return false
	var choice: Dictionary = visible[index]
	if not directing:
		_journal("hero", str(choice.get("text", "")), true)
		Effects.apply_all(choice.get("effects", []) as Array)
		if choice.has("topic"):
			CharacterTopics.choose(str(node().get("topics", "")), str(choice["topic"]))
	if choice.has("next"):
		_enter(str(choice["next"]))
	else:
		_finished = true
	return true


func _enter(target: String) -> void:
	if directing and not node_id.is_empty():
		_history.append({"node_id": node_id, "stage": stage, "looks": _looks.duplicate(true), "background": background, "blur": blur, "pc_view": pc_view})
	var nodes: Dictionary = _def.get("nodes", {}) as Dictionary
	var hops: int = 0
	node_id = target
	while hops < MAX_HOPS:
		hops += 1
		var current: Dictionary = nodes.get(node_id, {}) as Dictionary
		if current.is_empty():
			push_error("DialogueRun: в %s нет узла %s" % [id, node_id])
			_finished = true
			return
		if not current.has("branch"):
			break
		var next_id: String = ""
		for rule: Dictionary in current["branch"] as Array:
			if Conditions.check_all(rule.get("requires", []) as Array):
				next_id = str(rule.get("next", ""))
				break
		if next_id.is_empty():
			_finished = true
			return
		node_id = next_id
	var shown: Dictionary = node()
	if shown.has("image"):
		background = str(shown["image"])
		blur = shown.get("blur")
	if shown.has("pc_view"):
		pc_view = str(shown["pc_view"])
	_update_stage(shown)
	if directing:
		return
	skip_from = {}
	# Часы вместо подписи: сперва время, потом последствия — на экране «стало» ровно то, что осталось игроку.
	if bool(shown.get("clock", false)):
		skip_from = TimeSkip.now()
		Clock.advance(int(shown.get("minutes", 0)))
	Effects.apply_all(shown.get("effects", []) as Array)
	# Затемнение: время идёт сразу, окно только показывает подпись на чёрном.
	if shown.has("fade") and not bool(shown.get("clock", false)):
		Clock.advance(int(shown.get("minutes", 0)))
	if shown.has("text"):
		_journal(str(shown.get("speaker", "")), str(shown["text"]), false)


func _update_stage(shown: Dictionary) -> void:
	var speaker: String = str(shown.get("speaker", ""))
	if not speaker.is_empty() and speaker != HERO and not bool(shown.get("thought", false)) and not _voice_only(speaker, shown):
		stage = speaker
	if stage.is_empty():
		return
	var look: Dictionary = _looks.get(stage, {"pose": DEFAULT_POSE, "emotion": DEFAULT_EMOTION}) as Dictionary
	for field: String in ["pose", "emotion"]:
		if shown.has(field):
			look[field] = str(shown[field])
	_looks[stage] = look


static func _voice_only(speaker: String, shown: Dictionary) -> bool:
	var def: Variant = DataLoader.characters().get(speaker, {})
	return bool(shown.get("voice", false)) or (def is Dictionary and bool((def as Dictionary).get("voice_only", false)))


# --- Режиссёр ---------------------------------------------------------------------------

func can_go_back() -> bool:
	return directing and not _history.is_empty()


## Шаг назад к предыдущей показанной реплике.
func back() -> bool:
	if not can_go_back():
		return false
	var state: Dictionary = _history.pop_back()
	node_id = str(state["node_id"])
	stage = str(state["stage"])
	_looks = state["looks"] as Dictionary
	background = str(state["background"])
	blur = state["blur"]
	pc_view = str(state["pc_view"])
	_finished = false
	return true


## Поза и эмоция, которые держатся с прошлых реплик (без полей текущего узла).
func inherited_look() -> Dictionary:
	var before: Dictionary = (_history.back() as Dictionary).get("looks", {}) as Dictionary if not _history.is_empty() else {}
	# Говорящий только что вошёл в кадр — у него ничего не держится: поза и эмоция по умолчанию.
	var look: Dictionary = before.get(stage, {}) as Dictionary
	return {"pose": str(look.get("pose", DEFAULT_POSE)), "emotion": str(look.get("emotion", DEFAULT_EMOTION))}


## Режиссёр выбрал позу или эмоцию для текущего узла: узел в памяти меняется так же, как в файле
## (совпало с тем, что держится, — поле убирается), спрайт пересчитывается.
func set_look(field: String, value: String) -> void:
	var nodes: Dictionary = _def.get("nodes", {}) as Dictionary
	var inherited: String = str(inherited_look()[field])
	nodes[node_id] = DialogueDirector.with_field(node(), field, "" if value == inherited else value)
	var look: Dictionary = inherited_look()
	for f: String in ["pose", "emotion"]:
		if node().has(f):
			look[f] = str(node()[f])
	if not stage.is_empty():
		_looks[stage] = look


## Поза и эмоция того, кто в кадре: {pose, emotion}; никого — пусто.
func look() -> Dictionary:
	return (_looks.get(stage, {}) as Dictionary).duplicate()


## Журнал реплик (`H`): последние `JOURNAL_LIMIT` строк, в сейве.
static func journal() -> Array:
	return GameState.get_var_or(VAR_JOURNAL, []) as Array


func _journal(speaker: String, text: String, is_choice: bool) -> void:
	# Реплика прозвучала — её термины уже в справочнике (gameplay/notebook.md).
	for term: String in DialogueText.terms(text):
		Notes.add(term)
	var list: Array = journal().duplicate()
	var entry: Dictionary = {"day": GameState.day, "minute": GameState.minute, "speaker": speaker,
		"text": DialogueText.plain(text), "choice": is_choice}
	# Где в реплике имя героя — для цвета в истории; без имени поля нет.
	var marked: String = DialogueText.plain(text, true)
	if marked != str(entry["text"]):
		entry["marked"] = marked
	# Подпись на момент реплики: узнали имя позже — в журнале остаётся «???».
	if not speaker.is_empty():
		entry["name"] = CharacterNames.display(speaker)
	list.append(entry)
	while list.size() > JOURNAL_LIMIT:
		list.pop_front()
	GameState.set_var(VAR_JOURNAL, list)
