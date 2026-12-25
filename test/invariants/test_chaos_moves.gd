extends "res://test/invariants/story_fixture.gd"
## Бот-хаос по всей главе с идущими часами (`ChaosMoves`): день и этап выбирает сид, дальше помехи вперемешку
## с сюжетом, потом глава обязана доиграться. Больше сидов — `CHAOS_SEEDS=1-40` в окружении (testing.md).

const STEPS: int = 150
const FINISH_STEPS: int = 1500
## Выбросил флешку и удалил системный файл, хотя игра переспросила оба раза. Как быть, решает разработчик
## (open-questions.md): бот такую партию считает и не ругается.
const NO_FLASH: String = "свой ПК сломан, а флешки нет"

var week: WeekWalker
var moves: ChaosMoves


static func _seeds() -> Array:
	var bounds: PackedStringArray = OS.get_environment("CHAOS_SEEDS").split("-", false)
	return [1, 2, 3] if bounds.is_empty() else range(int(bounds[0]), int(bounds[bounds.size() - 1]) + 1)


func before_each() -> void:
	super()
	SaveManager.always_on = true
	week = WeekWalker.new(walker)
	moves = ChaosMoves.new(walker, week)


func after_each() -> void:
	SaveManager.always_on = false
	Clock.stop()
	Clock.set_process(true)
	StoryEngine.set_process(true)
	for save: Dictionary in SaveSystem.list():
		SaveSystem.delete(str(save["slot"]))
	super()


func _start(seed_value: int) -> void:
	walker.rng.seed = seed_value
	var day: int = seed_value % 5 + 1
	if day > 1:
		SaveSystem.apply(SaveSystem.read_file(LoadGame.DAY_FILES % day)["data"] as Dictionary, "day")
	_reopen()
	for i: int in walker.rng.randi_range(0, 60):
		if GameEnding.is_running():
			return
		moves.story_step()
		await _settle()
	# Короткие отрезки, куда случай заводит редко: пробежка и ловушка заказа 6.
	for i: int in 500:
		if seed_value % 10 == 1 and not GameState.has_flag("gate.jogging") \
				or seed_value % 10 == 4 and not week.stage() in ["side_job_6:do", "side_job_6:leave"]:
			moves.story_step()
			await _settle()
	# Секунды отдаёт бот, а не кадры: прогон одного сида всегда одинаковый.
	Clock.set_process(false)
	StoryEngine.set_process(false)
	Clock.start()


func _reopen() -> void:
	week.t = Terminal.new()
	week.at_pc = false
	_open_room()


func _place() -> String:
	return week.stage() if not week.stage().is_empty() else "%s:%s" % [walker.quest(), walker.stage()]


func _problem(seed_value: int, what: String) -> void:
	fail_test("сид %d: %s | %s | играет «%s» | путь: %s" % [seed_value, what, _place() + " " + Clock.format_now(),
		walker.playing(), ", ".join(walker.trail.slice(-25))])


func _check(seed_value: int, repeats: Dictionary) -> bool:
	for line: String in moves.found:
		_problem(seed_value, line)
		return false
	if GameEnding.is_running():
		return true
	if week.stage().is_empty() and walker.quest().is_empty():
		_problem(seed_value, "сюжет пропал")
	elif Inventory.count(StoryWalker.FLASH) > 1:
		_problem(seed_value, "флешек стало больше одной")
	elif Needs.energy() <= 0.0 and not NeedsManager.is_pass_out_pending() and not DialogueManager.is_active():
		_problem(seed_value, "стоит на ногах с нулём сил")
	elif GameState.money < 0:
		_problem(seed_value, "денег меньше нуля")
	else:
		for id: String in repeats.keys():
			if int(repeats[id]) > 1:
				_problem(seed_value, "сюжетное второй раз: " + id)
				return false
		return true
	return false


## Починить то, что игрок может починить сам; "" — получилось.
func _repair() -> String:
	var home: Filesystem = Filesystem.for_node(Network.HOME_ID)
	if walker.quest() == StoryWalker.DAY_ONE:
		if Inventory.count(StoryWalker.FLASH, Inventory.STORAGE) > 0:
			Inventory.move(moves.flash_uid(), Inventory.HERO)
		return ""
	if not PcPower.is_broken() and home.has_file("/sys/x-server.sys") and home.has_file("/sys/net.sys"):
		return ""
	if not PcSwitch.is_running() and not bool(Triggers.check_attempt("attempt.pc_power_on")["ok"]):
		return ""
	if Inventory.count(StoryWalker.FLASH) == 0:
		return NO_FLASH
	if Room.inserted().is_empty():
		Room.insert(moves.flash_uid(), home)
	PcPower.shut_down()
	PcPower.power_on()
	Room.eject()
	if PcPower.is_broken():
		return "установка с флешки не починила ПК"
	return "" if Filesystem.for_node(Network.HOME_ID).has_file("/sys/net.sys") else "флешка не починила ПК"


## Разложить по местам то, что бот перепутал и что игрок разложил бы сам: нашёл файл под другим именем, дописал
## стёртый текст. "" — получилось; иначе взять уже негде.
func _tidy() -> String:
	var home: Filesystem = Filesystem.for_node(Network.HOME_ID)
	var part: String = week.stage().get_slice(":", 0)
	if not week.stage().ends_with(":do"):
		return ""
	if part == "side_job_1":
		for path: String in home.paths():
			var mark: String = str(home.file_data(path).get("attachment", ""))
			if mark.begins_with("mail_job_1#"):
				var right: String = "/home/mail/" + ("reportStinger_2_1.exe" if mark.ends_with("/0") else "readme.txt")
				if path != right and not home.has_file(right):
					week.t.execute_local("mv %s %s" % [path, right])
	if not week.t.is_remote() or not WeekWalker.LOGINS.has(part) or week.t.node_id() != str(WeekWalker.LOGINS[part][0]):
		return ""
	var fs: Filesystem = Filesystem.for_node(week.t.node_id())
	if part in ["side_job_2", "side_job_3", "side_job_6"]:
		for path: String in fs.paths():
			if fs.file_data(path).has("set") and not str(fs.file_data(path)["set"]).contains("clients"):
				week.run("rm " + path)
				week.run("y")
				return ""
	if part == "side_job_5":
		if not fs.has_file(WeekWalker.MARCH):
			for path: String in fs.paths():
				if str(fs.file_data(path).get("text", "")).contains("Мониторы на складе: 18"):
					week.run("mv %s %s" % [path, WeekWalker.MARCH])
					return ""
			Clock.advance(5)
			if not Filesystem.for_node(week.t.node_id()).has_file(WeekWalker.MARCH):
				return "отчёт Норы пропал насовсем"
		week.t.save_edit(week.t.node_id(), WeekWalker.MARCH, "Мониторы на складе: 11")
	return ""


func test_chapter_survives_chaos(seed_value: int = use_parameters(_seeds())) -> void:
	await _start(seed_value)
	var repeats: Dictionary = {}
	var on_dialogue := func(id: String) -> void:
		if id.begins_with("dlg_day"):
			repeats[id] = int(repeats.get(id, 0)) + 1
	var on_mail := func(_uid: String, id: String) -> void:
		if id.begins_with("mail_job"):
			repeats[id] = int(repeats.get(id, 0)) + 1
	# Мир откатился — считать заново.
	var on_load := func(slot: String) -> void:
		if slot == ChaosMoves.SLOT_OLD:
			repeats.clear()
	EventBus.dialogue_ended.connect(on_dialogue)
	EventBus.mail_received.connect(on_mail)
	EventBus.game_loaded.connect(on_load)
	var good: bool = true
	for i: int in STEPS:
		if GameEnding.is_running():
			break
		moves.one()
		await _settle()
		if walker.trail[-1] in ["save_load", "old_save"]:
			_reopen()
		good = _check(seed_value, repeats)
		if not good:
			break
	var stopped_at: String = _place()
	Clock.stop()
	if good and not GameEnding.is_running():
		await _finish(seed_value)
	EventBus.dialogue_ended.disconnect(on_dialogue)
	EventBus.mail_received.disconnect(on_mail)
	EventBus.game_loaded.disconnect(on_load)
	print("HITS ", JSON.stringify(moves.hits))
	gut.p("сид %d: хаос кончился на %s, итог «%s»" % [seed_value, stopped_at, GameState.get_var_or(GameEnding.VAR_ENDING, "")])
	pass_test("сид %d" % seed_value)


## Хаос кончился: обычный игрок доигрывает главу.
func _finish(seed_value: int) -> void:
	for i: int in FINISH_STEPS:
		if GameEnding.is_running():
			return
		var broken: String = _repair()
		if broken == NO_FLASH:
			moves.hit("спорное: " + NO_FLASH)
			return
		if not broken.is_empty():
			_problem(seed_value, "ТУПИК: " + broken)
			return
		if not DialogueManager.is_active():
			broken = _tidy()
			if not broken.is_empty():
				_problem(seed_value, "ТУПИК: " + broken)
				return
		moves.story_step()
		await _settle()
	_problem(seed_value, "ТУПИК: главу не доиграть")
