extends GutTest
## Quests и Triggers: квест из JSON целиком — старт, цели по событиям шины, необязательная цель,
## выбор ответом на письмо, срок и исходы; триггеры по событиям (docs/tech/quest-format.md).
## Квест — пробный `side_test_courier` из data/quests/side.

const QUEST: String = "side_test_courier"
const NODE: String = "node_training_pc"
const DAY: int = 24 * 60


func before_each() -> void:
	GameState.reset()
	Clock.reload_config()


func _mail_ids() -> Array:
	return Mailbox.inbox().map(func(e: Dictionary) -> String: return str(e["id"]))


func _reach_decide() -> void:
	Quests.start(QUEST)
	EventBus.node_connected.emit(NODE)
	EventBus.file_downloaded.emit(NODE, "/home/zametka.txt")


# --- Старт ----------------------------------------------------------------------

func test_unlock_quest_effect_starts_first_stage_and_sends_brief() -> void:
	assert_true(Effects.apply({"unlock_quest": QUEST}))
	assert_true(Quests.is_active(QUEST))
	assert_eq(GameState.get_quest_stage(QUEST), "get_in")
	assert_true(_mail_ids().has("mail_test_courier_brief"), "эффект этапа: письмо с заданием")


func test_quest_starts_once() -> void:
	assert_true(Quests.start(QUEST))
	assert_false(Quests.start(QUEST))


# --- Цели -----------------------------------------------------------------------

func test_objectives_close_by_bus_events() -> void:
	Quests.start(QUEST)
	EventBus.node_connected.emit("node_home_router")
	assert_eq(GameState.get_quest_stage(QUEST), "get_in", "не тот узел")
	EventBus.node_connected.emit(NODE)
	assert_eq(GameState.get_quest_stage(QUEST), "collect")
	EventBus.file_downloaded.emit(NODE, "/home/privet.txt")
	assert_eq(GameState.get_quest_stage(QUEST), "collect", "не тот файл")
	EventBus.file_downloaded.emit(NODE, "/home/zametka.txt")
	assert_eq(GameState.get_quest_stage(QUEST), "decide")
	assert_true(_mail_ids().has("mail_test_courier_decide"))


func test_optional_wipe_logs_pays_bonus_only_when_clean() -> void:
	Quests.start(QUEST)
	EventBus.node_connected.emit(NODE)
	GameState.set_money(0)
	var book: Logbook = Logbook.for_node(NODE)
	book.append(Logbook.CATEGORY_FILE_DELETED, "удалён x", 1, 600, false, "x")
	EventBus.node_disconnected.emit(NODE)
	assert_eq(GameState.money, 0, "наследил — бонуса нет")
	assert_false(Quests.is_done(QUEST, "p0"))
	Logbook.for_node(NODE).clear()
	book = Logbook.for_node(NODE)
	book.append(Logbook.CATEGORY_SESSION, "выход", 1, 610, false, "logout")
	EventBus.node_disconnected.emit(NODE)
	assert_true(Quests.is_done(QUEST, "p0"), "почистил — осталась только запись о сеансе")
	assert_eq(GameState.money, 10, "бонус из on_done")


# --- Выбор и исходы -------------------------------------------------------------

func test_choice_by_mail_reply_finishes_with_outcome() -> void:
	_reach_decide()
	GameState.set_money(0)
	var uid: String = str(Mailbox.inbox()[0]["uid"])
	assert_true(Mailbox.reply(uid, "send"))
	assert_true(GameState.is_quest_completed(QUEST))
	assert_eq(GameState.money, 50, "исход done — оплата")


func test_other_choice_leads_to_other_outcome() -> void:
	_reach_decide()
	assert_true(Quests.choose(QUEST, "keep"))
	assert_true(GameState.has_flag("world.test_courier_kept"))


func test_choice_is_only_possible_on_its_stage() -> void:
	Quests.start(QUEST)
	assert_false(Quests.choose(QUEST, "send"), "до этапа выбора — нельзя")
	assert_false(Quests.choose(QUEST, "nonsense"))


# --- Срок -----------------------------------------------------------------------

func test_deadline_expires_into_expired_outcome() -> void:
	Quests.start(QUEST)
	assert_eq(Quests.due_day(QUEST), 3)
	Clock.advance(3 * DAY - GameState.minute - 1)
	assert_true(Quests.is_active(QUEST), "весь третий день — ещё в срок")
	Clock.advance(1)
	assert_false(Quests.is_active(QUEST))
	assert_true(GameState.has_flag("world.test_courier_expired"))


func test_finished_quest_ignores_events() -> void:
	_reach_decide()
	Quests.choose(QUEST, "send")
	var money: int = GameState.money
	EventBus.node_disconnected.emit(NODE)
	Clock.advance(5 * DAY)
	assert_eq(GameState.money, money, "законченный квест больше ничего не платит")


func test_quest_progress_is_saved() -> void:
	Quests.start(QUEST)
	EventBus.node_connected.emit(NODE)
	var saved: Dictionary = GameState.to_dict()
	GameState.reset()
	GameState.from_dict(saved)
	assert_eq(GameState.get_quest_stage(QUEST), "collect")


func test_schedule_news_effect_queues_for_morning() -> void:
	Effects.apply({"schedule_news": {"id": "news_x", "delay_days": 2}})
	var queue: Array = GameState.get_var_or(Effects.VAR_NEWS_QUEUE, []) as Array
	assert_eq(queue.size(), 1)
	assert_eq(int(queue[0]["day"]), 3)


# --- Цели «по состоянию» --------------------------------------------------------

func test_deliver_objective_closes_by_sent_letter() -> void:
	var objective: Dictionary = {"type": "deliver", "what": "file_test_instruction", "to": "dispatch@example.local"}
	var sent := {"event": "mail_sent", "to": "dispatch@example.local", "file_ids": PackedStringArray(["file_x", "file_test_instruction"])}
	assert_true(QuestObjectives.matches(objective, sent))
	sent["to"] = "boss@client.local"
	assert_false(QuestObjectives.matches(objective, sent), "не тому")


func test_file_at_objective_checks_path_on_node() -> void:
	var objective: Dictionary = {"type": "file_at", "node": "node_training_pc", "path": "/home/zametka.txt"}
	assert_true(QuestObjectives.satisfied(objective))
	objective["path"] = "/home/nope.txt"
	assert_false(QuestObjectives.satisfied(objective))


# --- Триггеры -------------------------------------------------------------------

func test_rent_reminder_letter_comes_on_overdue() -> void:
	GameState.set_flag(Gates.RENT)
	Clock.advance(11 * DAY - GameState.minute - (GameState.day - 1) * DAY)
	assert_true(_mail_ids().has("mail_rent_reminder"), "аренда просрочена — письмо домовладельца")


func test_once_trigger_fires_only_once_and_checks_requires() -> void:
	var list: Dictionary = {
		"trigger_a": {"id": "trigger_a", "on": "day_started", "once": true, "effects": [{"money": 5}]},
		"trigger_b": {"id": "trigger_b", "on": "day_started", "requires": [{"flag": "world.never"}], "effects": [{"money": 100}]},
	}
	GameState.set_money(0)
	assert_eq(Triggers.fire("day_started", list), PackedStringArray(["trigger_a"]))
	assert_eq(Triggers.fire("day_started", list).size(), 0, "once — один раз")
	assert_eq(GameState.money, 5)


func test_quest_console_commands() -> void:
	assert_string_contains(DebugCommands.run("quest start " + QUEST), "начат")
	assert_string_contains(DebugCommands.run("quest"), "этап get_in")
	assert_string_contains(DebugCommands.run("quest choose %s send" % QUEST), "нет")


func test_validator_refuses_hidden_mandatory_objective() -> void:
	var v := Validator.new()
	v.validate_data({}, {}, {"side_x": {"id": "side_x", "type": "side", "stages": [
		{"id": "a", "objectives": [{"type": "read_file", "hidden": true}]}]}}, {})
	assert_string_contains("\n".join(v.errors), "только необязательная")


# --- Двигатель сюжета (docs/tech/story-engine.md) --------------------------------------

func test_trigger_matches_event_arguments() -> void:
	var list: Dictionary = {
		"trigger_log": {"id": "trigger_log", "on": "file_read", "match": {"path": "/log/auth/x.txt"}, "effects": [{"money": 7}]},
	}
	GameState.set_money(0)
	assert_eq(Triggers.fire({"event": "file_read", "path": "/home/other.txt"}, list).size(), 0, "чужой файл — мимо")
	assert_eq(Triggers.fire({"event": "file_read", "path": "/log/auth/x.txt"}, list), PackedStringArray(["trigger_log"]))
	assert_eq(GameState.money, 7)


func test_attempt_can_be_blocked_by_a_rule() -> void:
	var list: Dictionary = {
		"trigger_no_pc": {"id": "trigger_no_pc", "on": "attempt.pc_power_on", "requires": [{"flag": "story.test_hold"}],
			"block": "Меня просили его не включать."},
	}
	assert_true(bool(Triggers.check_attempt("attempt.pc_power_on", list)["ok"]), "условие не выполнено — можно")
	GameState.set_flag("story.test_hold")
	var answer: Dictionary = Triggers.check_attempt("attempt.pc_power_on", list)
	assert_false(bool(answer["ok"]))
	assert_eq(str(answer["text"]), "Меня просили его не включать.")
	assert_eq(Triggers.fire("attempt.pc_power_on", list).size(), 0, "запрет не срабатывает как обычный триггер")


func test_abandon_restarts_the_quest() -> void:
	assert_true(Quests.start(QUEST))
	var first: String = GameState.get_quest_stage(QUEST)
	GameState.set_quest_stage(QUEST, "stage_that_hangs")
	assert_true(Quests.abandon(QUEST), "отказ — защита от зависшего этапа")
	assert_eq(GameState.get_quest_stage(QUEST), first, "квест начат заново с первого этапа")
	assert_true(Quests.is_active(QUEST))


func test_rule_loop_is_cut_off() -> void:
	# Правило, которое шлёт своё же событие: разбор останавливается на лимите, игра не виснет.
	StoryQueue.reset()
	StoryQueue.hold()
	for i: int in 500:
		StoryQueue.post({"event": "noise"})
	StoryQueue.release()
	assert_false(StoryQueue.is_busy(), "очередь разобрана и отпущена")



func test_attempt_with_effects_runs_instead_of_action() -> void:
	# Перехват с эффектами (12.12.2026): вместо стола — диалог героя; once — один раз.
	var list: Dictionary = {
		"trigger_pc_talk": {"id": "trigger_pc_talk", "on": "attempt.open_pc", "block": "", "once": true,
			"effects": [{"set_flag": "world.test_talked"}]},
	}
	var found: Dictionary = Triggers.check_attempt("attempt.open_pc", list)
	assert_false(bool(found["ok"]), "стол перехвачен")
	assert_eq((found["effects"] as Array).size(), 1)


func test_attempt_matches_details() -> void:
	var list: Dictionary = {"trigger_door": {"id": "trigger_door", "on": "attempt.enter_location",
		"match": {"location": "loc_kitchen"}, "block": "Закрыто."}}
	assert_false(bool(Triggers.check_attempt("attempt.enter_location", list, {"location": "loc_kitchen"})["ok"]))
	assert_true(bool(Triggers.check_attempt("attempt.enter_location", list, {"location": "loc_room"})["ok"]), "другая дверь")


func test_attempt_effects_apply_once() -> void:
	var list: Dictionary = {"trigger_test_open_pc": {"id": "trigger_test_open_pc", "on": "attempt.open_pc",
		"block": "", "once": true, "effects": [{"set_flag": "world.test_talked"}]}}
	Triggers.apply_attempt(Triggers.check_attempt("attempt.open_pc", list))
	assert_true(GameState.has_flag("world.test_talked"), "эффекты перехвата применены")
	assert_true(bool(Triggers.check_attempt("attempt.open_pc", list)["ok"]), "одноразовый — второй раз стол открывается")
	assert_true(bool(StoryEngine.attempt("attempt.open_pc")["ok"]), "правила из данных закрывают стол только на своём этапе")


## Строка цели с отсчётом спрашивает квесты каждый кадр: папки на диске второй раз не обходим.
func test_quest_data_is_read_from_disk_once() -> void:
	assert_same(DataLoader.quests(), DataLoader.quests())
	assert_same(DataLoader.nodes(), DataLoader.nodes())
	var before: Dictionary = DataLoader.quests()
	DataLoader.forget("res://data/quests/side/side_job_1.json")
	assert_not_same(DataLoader.quests(), before, "файл переписали — собираем заново")
