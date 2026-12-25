extends "res://test/invariants/story_fixture.gd"
## Первая глава подряд (docs/tech/m3-playtest.md, «Проход на гейте»): от новой игры до последнего диалога.
## Дни 1–2 по отдельности проверяет test_chaos_bot.gd, здесь — дни 3–5 и ночь.

const END: String = "dlg_chapter1_end"
const CAUGHT: String = "dlg_day5_caught"
## Этапы, на которых игрок может застрять; отсчёт ловушки не в счёт — там время работает против него.
const STAGES: Array = [
	"start", "offer", "accept", "hired_wait", "job_1", "side_job_1:mail", "side_job_1:do", "side_job_1:report",
	"job_2", "side_job_2:do", "wait_1", "side_job_3:mail", "side_job_3:do", "job_4", "side_job_4:mail", "side_job_4:do",
	"job_5", "side_job_5:mail", "side_job_5:do", "side_job_5:report", "wait_evening", "side_job_6:mail",
	"side_job_6:do", "side_job_6:pc_off", "night:kitchen", "night:sleep",
]
const STEPS: int = 80

var week: WeekWalker


func before_each() -> void:
	super()
	week = WeekWalker.new(walker)


static func _stage_parts() -> Array:
	var parts: Array = [STAGES.slice(0, 8), STAGES.slice(8, 14), STAGES.slice(14, 20), STAGES.slice(20)]
	var only: String = OS.get_environment("CHAOS_PART")
	return parts if only.is_empty() else [parts[int(only)]]


static func _seeds() -> Array:
	var bounds: PackedStringArray = OS.get_environment("CHAOS_SEEDS").split("-", false)
	return [1, 2, 3] if bounds.is_empty() else range(int(bounds[0]), int(bounds[bounds.size() - 1]) + 1)


## Сразу утро дня 3: дни 1–2 сыграны, работу герой уже искал.
func _skip_to_week() -> void:
	DialogueManager.clear()
	for id: String in [StoryWalker.DAY_ONE, StoryWalker.DAY_TWO]:
		GameState.set_quest_completed(id, Quests.OUTCOME_DONE)
	for flag: String in GameState.quest_ids().map(func(id: String) -> String: return id):
		for name: String in ["roommate_home", "no_sleep", "no_visit", "knock", "return_usb", "bedtime"]:
			GameState.set_flag("quest.%s.%s" % [flag, name], false)
	GameState.set_flag("gate.room_settled")
	GameState.set_var("pc.os", Terminal.OS_NORMAL)
	Inventory.give(StoryWalker.FLASH)
	CharacterNames.reveal("roommate")
	Clock.set_time(3, 8 * 60)
	GameState.set_flag("story.first_job_started")
	Locations.enter("loc_room")
	DialogueManager.clear()


func _ending() -> String:
	return str(GameState.get_var_or(GameEnding.VAR_ENDING, ""))


## Играть до этапа; "" — до конца игры.
func _play_to(target: String = "", limit: int = 900) -> bool:
	for i: int in limit:
		if GameEnding.is_running():
			if not target.is_empty():
				fail_test("глава кончилась раньше «%s»" % target)
			return target.is_empty()
		if not target.is_empty() and week.stage() == target and not DialogueManager.is_active():
			return true
		week.step()
		await _settle()
	fail_test("не дойти до «%s»: %s, играет %s, путь: %s" % [target, week.moment(), walker.playing(), ", ".join(walker.trail.slice(-40))])
	return false


func test_whole_chapter_from_new_game() -> void:
	assert_true(await _play_until(), "дни 1–2")
	var days: Dictionary = {}
	var seen: Array = []
	for i: int in 900:
		if GameEnding.is_running():
			break
		var stage: String = week.stage()
		if not seen.has(stage):
			seen.append(stage)
			days[stage] = GameState.day
		var talk: String = walker.playing()
		if not talk.is_empty() and not seen.has(talk):
			seen.append(talk)
			days[talk] = GameState.day
		week.step()
		await _settle()
	gut.p("глава 1: %s" % [days])
	assert_eq(_ending(), END, week.moment())
	for pair: Array in [["side_job_1:do", 3], ["side_job_2:do", 3], ["side_job_3:do", 4], ["dlg_day4_mom_call", 4],
			["side_job_4:do", 4], ["side_job_5:do", 5], ["side_job_6:do", 5], ["dlg_day5_night_talk", 5]]:
		assert_eq(int(days.get(pair[0], 0)), int(pair[1]), str(pair[0]))


## Опоздал с отключением — арест, и эта игра кончается, а не висит.
func test_caught_in_the_chain() -> void:
	_skip_to_week()
	assert_true(await _play_to("side_job_6:leave"))
	QuestTimer.tick(60.0)
	assert_eq(_ending(), CAUGHT)
	assert_false(SaveSystem.can_save())
	Clock.advance(2)
	assert_eq(walker.playing(), CAUGHT)


## Ушёл на сутки на каждом этапе: история ждёт там же и доигрывается.
func test_a_day_away_at_every_stage(at_first: Array = use_parameters(_stage_parts())) -> void:
	_skip_to_week()
	for at: String in at_first:
		# За сутки на «Дождаться ответа» проходит и ожидание первой заявки: отдельно на нём не уйти.
		if at == "job_1":
			continue
		if not await _play_to(at):
			return
		week._stand_up()
		var until: int = Clock.total_minutes() + DAY
		while Clock.total_minutes() < until and not GameEnding.is_running():
			Rest.pass_time(until - Clock.total_minutes(), Rest.MODE_WAIT)
			await _settle()
			while DialogueManager.is_active() and not GameEnding.is_running():
				walker.step()
		# Ожидание этап проходит сам, дело — ждёт игрока. Вырубился ночью перед сном — глава кончилась.
		if at.contains(":") and at != "night:sleep":
			assert_eq(week.stage(), at, "этап ждёт игрока")
	assert_true(await _play_to())
	assert_eq(_ending(), END)


## Закончил дела за полночь: «дождаться утра» — это ближайшее утро, а не через сутки.
func test_night_owl_does_not_lose_a_day(at: String = use_parameters(["side_job_2:report", "side_job_4:do"])) -> void:
	_skip_to_week()
	if not await _play_to(at):
		return
	# Подремал днём: иначе свалился бы ещё до часа ночи.
	Needs.set_energy(100.0)
	Clock.advance(posmod(60 - GameState.minute, DAY))
	await _settle()
	var day: int = GameState.day
	if not await _play_to("side_job_3:mail" if at == "side_job_2:report" else "side_job_5:mail"):
		return
	assert_eq(GameState.day, day, "следующая заявка — в тот же день")


## Вместо «Выключить» нажал «Перезагрузить» (ISS-031): ПК выключился и больше не включается.
func test_reboot_instead_of_power_off() -> void:
	_skip_to_week()
	if not await _play_to("side_job_6:pc_off"):
		return
	PcPower.reboot()
	assert_eq(week.stage(), "night:kitchen")
	assert_false(PcSwitch.is_running())
	assert_true(await _play_to())
	assert_eq(_ending(), END)


## Стёр на ПК Норы отчёт, который надо исправить: заказ всё равно можно сдать.
func test_deleted_report_comes_back() -> void:
	_skip_to_week()
	if not await _play_to("side_job_5:do"):
		return
	week.run("dc")
	# Войти, но не править: `step` исправил бы отчёт сразу после входа.
	var login: Array = WeekWalker.LOGINS["side_job_5"]
	for i: int in 30:
		if week.t.is_remote() or week._login(str(login[0]), str(login[1]), str(login[2])):
			break
	assert_eq(week.stage(), "side_job_5:do")
	gut.p(week.run("rm " + WeekWalker.MARCH))
	assert_false(Filesystem.for_node("node_job5_pc").has_file(WeekWalker.MARCH))
	assert_true(await _play_to("side_job_5:report", 60))


## Что попало с сидом, с сейвом и загрузкой посередине. Конец главы или арест в ловушке — тоже конец.
func test_random_play_never_breaks_the_week(seed_value: int = use_parameters(_seeds())) -> void:
	walker.rng.seed = seed_value
	_skip_to_week()
	if not await _play_to(STAGES[seed_value * 7 % STAGES.size()]):
		return
	for i: int in STEPS:
		if GameEnding.is_running():
			break
		week.chaos()
		await _settle()
		if week.stage().is_empty() and not GameEnding.is_running():
			fail_test("сид %d, шаг %d: сюжет пропал, путь: %s" % [seed_value, i, ", ".join(walker.trail.slice(-30))])
			return
		if week.stage().begins_with("night:"):
			assert_false(PcSwitch.is_running(), "сид %d: ПК ночью не включить" % seed_value)
		if i % 30 == 29 and SaveSystem.can_save():
			var before: Array = [week.stage(), walker.playing(), Locations.current(), Clock.total_minutes()]
			assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), "")
			assert_eq(SaveSystem.load_slot(SaveSystem.SLOT_MANUAL), "")
			_open_room()
			week.t = Terminal.new()
			week.at_pc = false
			await _settle()
			assert_eq([week.stage(), walker.playing(), Locations.current(), Clock.total_minutes()], before, "сид %d" % seed_value)
	gut.p("сид %d: после хаоса %s, конец «%s»" % [seed_value, week.moment(), _ending()])
	assert_true(await _play_to(), "сид %d" % seed_value)
	assert_true(_ending() in [END, CAUGHT])
