extends GutTest
## Бот-хаос (docs/tech/interactions.md, «Дальше»): игрок делает что попало, а сюжет дней 1–2 ждёт его на
## том же месте. Что бы ни случилось, от любого момента до первой подработки можно дойти обычной игрой.

const DIR: String = "user://test_saves_chaos"
const JOB: String = "side_first_job"
const DAY: int = 24 * 60
## Все этапы дней 1–2, на которых игрок свободен.
const STAGES: Array = [
	"to_room", "pc", "ask", "install", "eject", "return_usb", "sleep",
	"kitchen", "breakfast", "job", "jog", "run", "sleep2",
]
const STEPS: int = 90

var walker: StoryWalker


## Этапы частями; `CHAOS_PART=0..3` — только одна (части можно гонять параллельно).
static func _stage_parts() -> Array:
	var parts: Array = [STAGES.slice(0, 4), STAGES.slice(4, 7), STAGES.slice(7, 10), STAGES.slice(10)]
	var only: String = OS.get_environment("CHAOS_PART")
	return parts if only.is_empty() else [parts[int(only)]]


static func _seeds() -> Array:
	var bounds: PackedStringArray = OS.get_environment("CHAOS_SEEDS").split("-", false)
	return [1, 2] if bounds.is_empty() else range(int(bounds[0]), int(bounds[bounds.size() - 1]) + 1)


func before_each() -> void:
	SaveSystem.dir = DIR
	DialogueManager.clear()
	Clock.reset_pauses()
	GameStart.begin()
	Clock.stop()
	NeedsManager.always_on = true
	# Занавес вырубания идёт в реальном времени.
	Engine.time_scale = 50.0
	walker = StoryWalker.new()
	while DialogueManager.current.id == "dlg_intro_short":
		DialogueManager.advance()
	_open_room()


func after_each() -> void:
	if walker.room != null:
		walker.room.free()
	NeedsManager.always_on = false
	Engine.time_scale = 1.0
	PhoneOverlay.close()
	InventoryOverlay.close()
	DialogueManager.clear()
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR
	GameState.reset()
	Clock.reset_pauses()


func _open_room() -> void:
	if walker.room != null:
		walker.room.free()
	walker.room = (load(Screens.ROOM) as PackedScene).instantiate()
	add_child(walker.room)


## Вырубился — дождаться, пока проснётся.
func _settle() -> void:
	await get_tree().process_frame
	for i: int in 2000:
		if not NeedsManager.is_pass_out_pending():
			return
		await get_tree().process_frame
	fail_test("герой не проснулся: " + walker.moment())


func _reached(stage: String) -> bool:
	var second: bool = walker.quest() == StoryWalker.DAY_TWO
	if stage == "sleep2":
		return second and walker.stage() == "sleep"
	if stage == "sleep":
		return not second and walker.stage() == "sleep"
	return walker.stage() == stage


## Играть по сюжету до этапа; "" — до начала подработки.
func _play_until(stage: String = "") -> bool:
	for i: int in 700:
		if stage.is_empty() and Quests.active().has(JOB):
			return true
		if not stage.is_empty() and _reached(stage) and not DialogueManager.is_active():
			return true
		walker.step()
		await _settle()
	fail_test("не дойти до «%s»: застрял на %s, играет %s, путь: %s" % [
		stage if not stage.is_empty() else JOB, walker.moment(), walker.playing(), ", ".join(walker.trail.slice(-40))])
	return false


func _check_world(where: String) -> void:
	if GameState.minute < 0 or GameState.minute >= DAY:
		fail_test("%s: минута %d" % [where, GameState.minute])
	if Needs.energy() < 0.0 or Needs.energy() > Needs.energy_max():
		fail_test("%s: энергия %f" % [where, Needs.energy()])
	if GameState.money < 0:
		fail_test("%s: денег %d" % [where, GameState.money])
	if not Locations.all().has(Locations.current()):
		fail_test("%s: локация %s" % [where, Locations.current()])
	if walker.quest().is_empty() and not Quests.active().has(JOB) and not DialogueManager.is_active():
		fail_test("%s: сюжет пропал" % where)


## Герой стоял на кухне с ночи, соседка пришла при нём: разговор засчитан с первого раза.
func test_talk_counts_when_he_was_in_the_kitchen_first() -> void:
	if not await _play_until("kitchen"):
		return
	Clock.advance(posmod(3 * 60 - GameState.minute, DAY))
	await _settle()
	Locations.enter("loc_kitchen")
	Clock.advance(6 * 60)
	await _settle()

	DialogueManager.drop()
	DialogueManager.request("dlg_day2_kitchen")
	while walker.playing() == "dlg_day2_kitchen":
		walker.step()
	assert_eq(walker.stage(), "breakfast")


## Отошёл от игры на сутки на каждом этапе подряд: этап тот же, дальше играется.
func test_a_day_away_at_every_stage(at_first: Array = use_parameters(_stage_parts())) -> void:
	for at: String in at_first:
		if not await _play_until(at):
			return
		var quest: String = walker.quest()
		var stage: String = walker.stage()
		var until: int = Clock.total_minutes() + DAY
		while Clock.total_minutes() < until:
			Rest.pass_time(until - Clock.total_minutes(), Rest.MODE_WAIT)
			await _settle()
		# Сон — единственный этап, который время проходит само: герой вырубился и проспал ночь.
		if stage != "sleep":
			assert_eq([walker.quest(), walker.stage()], [quest, stage], "этап ждёт игрока")
		_check_world(at)
	assert_true(await _play_until())


## Никогда не ложится сам: только вырубается. День всё равно сменяется, история идёт.
func test_never_goes_to_bed() -> void:
	while not Quests.active().has(JOB) and Clock.total_minutes() < 12 * DAY:
		if walker.stage() == "sleep" and not DialogueManager.is_active():
			Rest.pass_time(60, Rest.MODE_WAIT)
		else:
			walker.step()
		await _settle()
	assert_true(Quests.active().has(JOB), walker.moment())


## Без единого доллара две недели: история не рвётся, счёт за комнату ждёт, денег не меньше нуля.
func test_no_money_for_two_weeks() -> void:
	GameState.set_money(0)
	if not await _play_until():
		return
	assert_eq(GameState.money, 0, "первые два дня денег не требуют и не дают")
	# Комната не нужна: без перерисовки кадра две недели идут втрое быстрее.
	walker.room.free()
	walker.room = null
	var until: int = Clock.total_minutes() + 14 * DAY
	while Clock.total_minutes() < until:
		Rest.sleep_until(StoryWalker.MORNING)
		await _settle()
	_check_world("две недели без денег")
	assert_true(Quests.active().has("side_job_2"), "первый заказ всё ещё ждёт")
	assert_eq(Economy.unpaid().size(), 2, "счета копятся, проигрыша пока нет")
	gut.p("долг за две недели: %s" % str(Economy.unpaid().map(func(b: Dictionary) -> int: return Economy.total_of(b))))


## Что попало с сидом, с сейвом и загрузкой посередине, — потом сюжет доигрывается до подработки.
## В наборе — два сида; больше — `CHAOS_SEEDS=3-20` в окружении (testing.md).
func test_random_play_never_breaks_the_story(seed_value: int = use_parameters(_seeds())) -> void:
	walker.rng.seed = seed_value
	# Начинаем с разных этапов: наугад дальше первого вечера бот сам не уходит.
	if not await _play_until(STAGES[seed_value * 5 % STAGES.size()]):
		return
	for i: int in STEPS:
		walker.chaos()
		await _settle()
		_check_world("сид %d, шаг %d" % [seed_value, i])
		if i % 30 == 29:
			assert_eq(SaveSystem.save(SaveSystem.SLOT_MANUAL), "")
			var before: Array = [walker.quest(), walker.stage(), walker.playing(), Locations.current(), Clock.total_minutes()]
			assert_eq(SaveSystem.load_slot(SaveSystem.SLOT_MANUAL), "")
			_open_room()
			await _settle()
			assert_eq([walker.quest(), walker.stage(), walker.playing(), Locations.current(), Clock.total_minutes()], before, "сид %d" % seed_value)
	gut.p("сид %d: после хаоса %s" % [seed_value, walker.moment()])
	assert_true(await _play_until(), "сид %d" % seed_value)
