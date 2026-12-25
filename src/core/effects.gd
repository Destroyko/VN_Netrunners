class_name Effects
extends RefCounted
## Один язык эффектов для квестов, триггеров, диалогов и ивентов
## (словарь типов — docs/tech/quest-format.md).
##
## Эффект — словарь, где ключ это тип: {"money": 500}, {"set_flag": "story.x"}.
## Эффекты меняют только GameState; системы узнают об изменениях из EventBus.
## Подстановку параметров шаблонов ({reward} у radiant-квестов) делает вызывающий,
## сюда приходят уже готовые значения.

## Реализованные типы.
const KNOWN_TYPES: PackedStringArray = [
	"money",
	"heat",
	"set_flag",
	"clear_flag",
	"set_var",
	"rep",
	"reveal_node",
	"give_item",
	"take_item",
	"release_item",
	"consume_item",
	"energy",
	"set_energy",
	"satiety",
	"set_satiety",
	"send_message",
	"send_text",
	"add_note",
	"unlock_quest",
	"quest_choice",
	"schedule_news",
	"schedule",
	"add_file",
	"add_contact",
	"hero_thought",
	"forget_contact",
	"start_dialogue",
	"move_to",
	"log_entry",
	"reveal_name",
	"notice",
	"autosave",
	"end_game",
]

## Подсказки эффекта `notice`. Текст и значок — `ItemNotices.NOTICES`.
const NOTICES: PackedStringArray = ["new_location"]

## Типы из документации, которым нужны системы следующих этапов.
## Валидатор их пропускает, применение пока только пишет предупреждение.
const DEFERRED_TYPES: PackedStringArray = []

## Очередь новостей-последствий: [{id, day}] — публикует NewsManager (шаг 9 M2).
const VAR_NEWS_QUEUE: String = "news.queue"

## Репутация хранится как переменная состояния: rep.<кто>.
const VAR_REP_PREFIX: String = "rep."


## Применить один эффект. Возвращает true, если эффект действительно применён. `quest` — квест, от
## имени которого он идёт: доступ к узлу (`reveal_node`) действует, пока этот квест не кончился.
static func apply(effect: Dictionary, quest: String = "") -> bool:
	var applied: bool = false
	for type: String in effect.keys():
		applied = _apply_one(type, effect[type], quest) or applied
	return applied


static func apply_all(effects: Array, quest: String = "") -> void:
	for effect: Variant in effects:
		if effect is Dictionary:
			apply(effect as Dictionary, quest)


## Для валидатора: тип либо работает, либо запланирован — но не опечатка.
static func is_known(type: String) -> bool:
	return KNOWN_TYPES.has(type) or DEFERRED_TYPES.has(type)


static func is_implemented(type: String) -> bool:
	return KNOWN_TYPES.has(type)


## Узел, который открывает эффект reveal_node: строка или поле node у объекта.
static func reveal_target(value: Variant) -> String:
	if value is Dictionary:
		return str((value as Dictionary).get("node", ""))
	return str(value)


## Сервисы, открытые «логинами» из заказа. Пустой список, если логинов нет.
static func reveal_open(value: Variant) -> Array:
	if value is Dictionary:
		return (value as Dictionary).get("open", []) as Array
	return []


## Учётная запись из заказа {user, password}; пусто — пароля нет, узел пускает сразу.
static func reveal_login(value: Variant) -> Dictionary:
	if not value is Dictionary or str((value as Dictionary).get("password", "")).is_empty():
		return {}
	var data: Dictionary = value as Dictionary
	return {"user": str(data.get("user", "")), "password": str(data["password"])}


## Все узлы, которые открывают эффекты reveal_node где-то в данных (квесты, триггеры,
## on_hacked узлов). Нужно валидатору: такой узел не должен находиться через scan.
static func collect_revealed(data: Variant, found: Dictionary) -> void:
	if data is Dictionary:
		for key: Variant in (data as Dictionary).keys():
			if str(key) == "reveal_node":
				found[reveal_target((data as Dictionary)[key])] = true
			collect_revealed((data as Dictionary)[key], found)
	elif data is Array:
		for item: Variant in data as Array:
			collect_revealed(item, found)


static func _apply_one(type: String, value: Variant, quest: String = "") -> bool:
	match type:
		"money":
			# Через экономику — чтобы перевод остался строкой в истории банка.
			Economy.apply_delta(int(value), Loc.t("Перевод"))
			return true
		"heat":
			GameState.add_heat(int(value))
			if int(value) > 0:
				Heat.restart_quiet()
			return true
		"set_flag":
			GameState.set_flag(str(value), true)
			return true
		"clear_flag":
			GameState.set_flag(str(value), false)
			return true
		"set_var":
			# Формат: {"set_var": ["ключ", значение]}
			var pair: Array = value as Array
			if pair == null or pair.size() != 2:
				push_error("Effects: set_var ожидает [ключ, значение], получено: %s" % [value])
				return false
			GameState.set_var(str(pair[0]), pair[1])
			return true
		"rep":
			# Формат: {"rep": ["персонаж_или_фракция", изменение]}
			var pair_rep: Array = value as Array
			if pair_rep == null or pair_rep.size() != 2:
				push_error("Effects: rep ожидает [кто, изменение], получено: %s" % [value])
				return false
			var key: String = VAR_REP_PREFIX + str(pair_rep[0])
			GameState.set_var(key, int(GameState.get_var_or(key, 0)) + int(pair_rep[1]))
			return true
		# Потребности по ходу сцены (gameplay/needs.md): {"energy": -30} — прибавить или убавить,
		# {"set_energy": 100} — задать; так же сытость. Границы держит `Needs`.
		"energy":
			Needs.set_energy(Needs.energy() + float(value))
			EventBus.needs_changed.emit()
			return true
		"set_energy":
			Needs.set_energy(float(value))
			EventBus.needs_changed.emit()
			return true
		"satiety":
			Needs.set_satiety(Needs.satiety() + float(value))
			EventBus.needs_changed.emit()
			return true
		"set_satiety":
			Needs.set_satiety(float(value))
			EventBus.needs_changed.emit()
			return true
		"unlock_quest":
			# Формат: {"unlock_quest": "side_x"} — начать квест (если выполнены его requires);
			# шаблон с параметрами — {"unlock_quest": {"quest": "tpl_x", "params": {"node": "node_y"}}}.
			if value is Dictionary:
				var spec: Dictionary = value as Dictionary
				return not Quests.start_instance(str(spec.get("quest", "")), spec.get("params", {}) as Dictionary).is_empty()
			return Quests.start(str(value))
		"quest_choice":
			# Формат: {"quest_choice": ["side_x", "choice_id"]} — выбор на текущем этапе квеста;
			# обычно стоит в ответе на письмо.
			var pick: Array = value as Array
			if pick == null or pick.size() != 2:
				push_error("Effects: quest_choice ожидает [квест, выбор], получено: %s" % [value])
				return false
			return Quests.choose(str(pick[0]), str(pick[1]))
		"schedule_news":
			# Формат: {"schedule_news": {"id": "news_x", "delay_days": 1}} или просто "news_x" (на
			# завтра). Новость встаёт в очередь; публикует её NewsManager утром нужного дня (шаг 9).
			var ref: Dictionary = value as Dictionary if value is Dictionary else {"id": str(value)}
			var queue: Array = (GameState.get_var_or(VAR_NEWS_QUEUE, []) as Array).duplicate()
			queue.append({"id": str(ref.get("id", "")), "day": GameState.day + int(ref.get("delay_days", 1))})
			GameState.set_var(VAR_NEWS_QUEUE, queue)
			return true
		"schedule":
			# Формат: {"schedule": {"delay_days": 1, "at": "09:00", "effects": [...]}} — сделать позже.
			return Schedule.add(value as Dictionary if value is Dictionary else {})
		"add_file":
			# Формат: {"add_file": {"path": "/home/x.txt", "text": "...", "file_id": "file_x"}};
			# "node" — на какой узел (по умолчанию ПК героя); "if_missing" — только если по этому пути пусто.
			# Остальные поля — поля файла.
			var spec: Dictionary = (value as Dictionary).duplicate(true) if value is Dictionary else {}
			var node_id: String = str(spec.get("node", Network.HOME_ID))
			var path: String = str(spec.get("path", ""))
			if path.is_empty():
				push_error("Effects: add_file без path: %s" % [value])
				return false
			var if_missing: bool = bool(spec.get("if_missing", false))
			spec.erase("node")
			spec.erase("path")
			spec.erase("if_missing")
			var fs: Filesystem = Filesystem.for_node(node_id)
			if if_missing and fs.has_file(path):
				return true
			fs.put_file(path, spec)
			GameState.set_filesystem_state(node_id, fs.to_dict())
			return true
		"add_note":
			# Формат: {"add_note": "terminal"} или {"add_note": ["terminal", "cmd_dc"]} — статьи в справочник.
			for id: Variant in (value as Array if value is Array else [value]):
				if not Notes.exists(str(id)):
					push_error("Effects: add_note — нет статьи %s" % id)
					return false
				Notes.add(str(id))
			return true
		"add_contact":
			Mailbox.learn_contact(str(value))
			return true
		"start_dialogue":
			# Формат: {"start_dialogue": "dlg_x"} — диалог новеллы (идёт другой — встанет в очередь).
			return DialogueManager.request(str(value))
		"log_entry":
			# Формат: {"log_entry": {"node": "node_x", "category": "session", "text": "..."}} — запись
			# в журнал узла от имени сюжета (по умолчанию ПК героя): след вторжения на своём ПК.
			# Сюжетная запись (`story`) в заметность героя не идёт.
			var entry: Dictionary = value as Dictionary if value is Dictionary else {}
			var node: String = str(entry.get("node", Network.HOME_ID))
			if not DataLoader.nodes().has(node):
				push_error("Effects: log_entry — нет узла %s" % node)
				return false
			var written: String = Logbook.for_node(node).append(str(entry.get("category", Logbook.CATEGORY_SESSION)),
				DialogueText.with_names(str(entry.get("text", ""))), GameState.day, GameState.minute, true)
			return not written.is_empty()
		"reveal_name":
			# Формат: {"reveal_name": "roommate"} — игрок узнал имя: вместо скрытой подписи («???»)
			# везде настоящее имя (tech/dialogue-format.md, «Персонажи»).
			if not (DataLoader.characters().get(str(value)) is Dictionary):
				push_error("Effects: reveal_name — нет персонажа %s" % value)
				return false
			CharacterNames.reveal(str(value))
			return true
		"notice":
			# Формат: {"notice": "new_location"} — короткая подсказка слева, как «Получено». Только показ:
			# на карту и в список мест ничего не добавляет.
			if not NOTICES.has(str(value)):
				push_error("Effects: notice — нет подсказки '%s'" % value)
				return false
			EventBus.notice_requested.emit(str(value))
			return true
		"autosave":
			# Формат: {"autosave": true} — записать начало дня, когда перед ним не было сна (первый день).
			EventBus.autosave_requested.emit()
			return true
		"move_to":
			# Формат: {"move_to": "loc_x"} — перевести героя в локацию (сцена, после диалога).
			return Locations.enter(str(value))
		"end_game":
			# Формат: {"end_game": {"dialogue": "dlg_x", "after_minutes": 2}} — последний диалог и главное меню.
			return GameEnding.begin(value as Dictionary if value is Dictionary else {})
		"forget_contact":
			Mailbox.forget_contact(str(value))
			return true
		"hero_thought":
			# Формат: {"hero_thought": "текст"} — мысль вслух (намёк, не подсказка интерфейса).
			EventBus.hero_thought.emit(str(value))
			return true
		"send_message":
			# Формат: {"send_message": "mail_x"} — письмо из data/mail. Мессенджер — `send_text`.
			return Mailbox.deliver(str(value))
		"send_text":
			# Формат: {"send_text": "msg_x"} — сообщение в мессенджер сразу (docs/gameplay/messages.md);
			# {"send_text": {"id": "msg_x", "after_minutes": 2}} — через N игровых минут, пока в чате
			# собеседника «печатает…».
			return Messenger.send(value)
		"give_item":
			# Формат: "item_x" или {"item": "item_x", "quest": "quest_id"} — квестовую вещь нельзя
			# выбросить, пока квест не завершён; "keep": true — пока сюжет не снимет метку (docs/gameplay/inventory.md).
			if value is Dictionary:
				var given: Dictionary = value as Dictionary
				return Inventory.give(str(given.get("item", "")), str(given.get("quest", "")), bool(given.get("keep", false)))
			return Inventory.give(str(value))
		"take_item":
			return Inventory.take(str(value))
		"release_item":
			# Формат: {"release_item": "item_x"} — вещь больше не квестовая, её можно выбросить.
			if not Inventory.is_item(str(value)):
				push_error("Effects: release_item: нет такого предмета: '%s'" % str(value))
				return false
			Inventory.release(str(value))
			return true
		"consume_item":
			# Герой съел или выпил вещь по ходу сцены: {"consume_item": "drink_coffee"}.
			return Inventory.consume(str(value))
		"reveal_node":
			# Формат: {"reveal_node": "node_x"} или {"reveal_node": {"node": "node_x", "open": ["svc_login"], "admin": true}}.
			# Заказ даёт адрес и, если клиент знает логины, открывает часть сервисов заранее;
			# "admin": логин администратора — на узле сразу с правами.
			# "user" и "password": учётная запись — имя и пароль при входе вводит игрок.
			var target: String = reveal_target(value)
			var net: Network = Network.for_game()
			var now: int = net.abs_minute(GameState.day, GameState.minute)
			# "quest": чей это доступ, если эффект стоит не в самом квесте (ответ на письмо, триггер).
			var order: String = str((value as Dictionary).get("quest", quest)) if value is Dictionary else quest
			var admin: bool = value is Dictionary and bool((value as Dictionary).get("admin", false))
			if not net.reveal(target, reveal_open(value), now, admin, reveal_login(value), order):
				push_error("Effects: reveal_node: нет такого узла: '%s'" % target)
				return false
			return true
		_:
			if DEFERRED_TYPES.has(type):
				push_warning("Effects: эффект '%s' ещё не реализован (нужна система следующего этапа)" % type)
				return false
			push_error("Effects: неизвестный тип эффекта '%s'" % type)
			return false
