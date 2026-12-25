class_name WeekWalker
extends RefCounted
## Дни 3–5 и ночь за игрока: почта, шесть заказов через настоящий терминал, ожидание, разговор и сон.
## Одно действие за `step()`, чтобы между любыми двумя мог вклиниться хаос. Ходит и говорит — `StoryWalker`.

const WEEK: String = "side_first_job"
const NIGHT: String = "main_night_talk"
const MAX: String = "maxmiller@pinegate.com"
const REPORT: String = Terminal.DUMP_DIR + "/weekly_report.doc"
const MARCH: String = "/home/work/equipment_march.txt"

## Заказ → куда войти: узел, пароль, имя (его спрашивает только сервер).
const LOGINS: Dictionary = {
	"side_job_2": ["node_job2_pc", "lantern58", ""],
	"side_job_3": ["node_job3_server", "copper31", "support"],
	"side_job_4": ["node_job4_pc", "penguin19", ""],
	"side_job_5": ["node_job5_pc", "walnut42", ""],
	"side_job_6": ["node_job6_laptop", "cobalt88", ""],
}
const REMOVE: Dictionary = {
	"side_job_2": ["/home/personal/photo_cabin.jpg", "/home/personal/todo.txt", "/home/work/old_report.doc", "/home/work/*.tmp"],
	"side_job_3": ["/home/backup/2025-01-10.bak", "/home/backup/2025-02-02.bak", "/home/backup/2024-11-15.bak"],
	"side_job_6": ["/home/work/transcript_2026-03-10.txt", "/home/work/transcript_2026-03-31.txt",
		"/home/work/transcript_2026-04-07.txt", "/home/personal/transcript_2026-02-17.txt"],
}

var walker: StoryWalker
var t: Terminal
var at_pc: bool = false


func _init(story_walker: StoryWalker) -> void:
	walker = story_walker
	t = Terminal.new()


## Где история: «offer», «side_job_3:do», «night:kitchen»; "" — неделя ещё не началась или всё кончилось.
func stage() -> String:
	if Quests.active().has(NIGHT):
		return "night:" + GameState.get_quest_stage(NIGHT)
	if not Quests.active().has(WEEK):
		return ""
	var part: String = Planner.current_part(WEEK)
	return GameState.get_quest_stage(WEEK) if part.is_empty() else "%s:%s" % [part, GameState.get_quest_stage(part)]


func moment() -> String:
	return "%s [%s] %s" % [stage(), Locations.current(), Clock.format_now()]


func step() -> void:
	if DialogueManager.is_active():
		walker.step()
		return
	var part: String = stage().get_slice(":", 0)
	match stage():
		"offer":
			_read("mail_job_offer")
		"accept":
			if _sit():
				Mailbox.reply(str(Mailbox.latest("mail_job_offer")["uid"]), "accept")
		"night:kitchen":
			_stand_up()
			walker._toward("loc_kitchen")
		"night:sleep":
			_stand_up()
			if walker._toward("loc_room"):
				_sleep()
		"side_job_6:leave":
			run("dc")
		"side_job_6:pc_off":
			PcPower.shut_down()
			_stand_up()
		_:
			if not stage().contains(":"):
				_wait()
			elif stage().ends_with(":mail"):
				_read("mail_job_" + part.right(1))
			elif stage().ends_with(":report"):
				if _sit():
					Mailbox.send(MAX, "Готово", "", PackedStringArray())
			elif _sit():
				_work(part)


# --- Дела ----------------------------------------------------------------------------------

## Подойти к столу и включить ПК; true — герой сидит за ним.
func _sit() -> bool:
	if at_pc and Locations.current() == "loc_room_desk" and PcPower.is_on() and not PcPower.is_broken():
		return true
	if not walker._toward("loc_room_desk"):
		return false
	if not PcPower.is_on():
		PcSwitch.turn_on()
		return false
	# Установку прервали: на экране ошибка, за таким ПК ничего не сделать.
	at_pc = not PcPower.is_broken() and bool(StoryEngine.attempt("attempt.open_pc")["ok"])
	return at_pc


func _stand_up() -> void:
	if not at_pc:
		return
	at_pc = false
	EventBus.pc_left.emit()


func _read(id: String) -> void:
	if not _sit():
		return
	var uid: String = str(Mailbox.latest(id).get("uid", ""))
	Mailbox.mark_read(uid)
	EventBus.mail_closed.emit(uid, id)


func _wait() -> void:
	if at_pc:
		_stand_up()
	elif GameState.minute >= 23 * 60 or GameState.minute < 7 * 60:
		if walker._toward("loc_room"):
			_sleep()
	else:
		Rest.pass_time(30, Rest.MODE_WAIT)


func _sleep() -> void:
	if bool(StoryEngine.attempt("attempt.sleep")["ok"]):
		Rest.sleep_until(StoryWalker.MORNING)


func run(line: String) -> String:
	return t.execute(line).text()


## Одна команда к цели заказа.
func _work(part: String) -> void:
	if t.has_question():
		run("n")
		return
	if part == "side_job_1":
		_copy_program()
		return
	if part == "side_job_4" and Filesystem.for_node(Network.HOME_ID).has_file(REPORT):
		Mailbox.send("manager@pinegate.com", "Отчёт", "", PackedStringArray([REPORT]))
		return
	var login: Array = LOGINS[part]
	if not _login(str(login[0]), str(login[1]), str(login[2])):
		return
	match part:
		"side_job_4":
			run("get /home/work/weekly_report.doc")
		"side_job_5":
			var request: Dictionary = t.execute("edit " + MARCH).request
			if request.is_empty():
				Clock.advance(1)
			else:
				t.save_edit(str(login[0]), MARCH, str(request["text"]).replace("складе: 18", "складе: 11"))
		_:
			for path: String in REMOVE[part]:
				if path.contains("*") or Filesystem.for_node(str(login[0])).has_file(path):
					run("rm " + path)
					return


func _copy_program() -> void:
	for pc: Array in [["node_job1_pc_a", "harbor27"], ["node_job1_pc_b", "maple614"]]:
		for index: int in 2:
			var name: String = ["reportStinger_2_1.exe", "readme.txt"][index]
			if Filesystem.for_node(str(pc[0])).has_file("/home/work/" + name):
				continue
			if not Filesystem.for_node(Network.HOME_ID).has_file("/home/mail/" + name):
				Mailbox.save_attachment(str(Mailbox.latest("mail_job_1")["uid"]), index)
			elif _login(str(pc[0]), str(pc[1])):
				run("put /home/mail/%s /home/work" % name)
			return


## Шаг ко входу на узел; true — уже там.
func _login(node: String, password: String, user: String = "") -> bool:
	if t.is_remote():
		if t.node_id() == node:
			return true
		run("dc")
		return false
	run("connect " + str((DataLoader.nodes()[node] as Dictionary)["address"]))
	if not user.is_empty():
		run(user)
	run(password)
	return t.is_remote()


# --- Как попало ----------------------------------------------------------------------------

## Случайное действие дней 3–5: всё, что умеет `StoryWalker.chaos`, и вольности за компьютером.
func chaos() -> void:
	if DialogueManager.is_active() or walker.rng.randi_range(0, 2) == 0:
		_stand_up()
		walker.chaos()
		return
	var action: int = walker.rng.randi_range(0, 7)
	walker.trail.append("ПК-%d" % action)
	match action:
		0:
			_stand_up()
		1:
			PcPower.shut_down()
			_stand_up()
		2:
			run("dc")
		3:
			# Удалил у себя всё скачанное.
			t.execute_local("rm /home/mail/*")
			t.execute_local("rm /home/downloads/*")
		4:
			if _sit():
				Mailbox.send(MAX, "Привет", "", PackedStringArray())
		5:
			# На чужом ПК сносит всё подряд.
			if t.is_remote():
				run("rm /home/work/*")
		6:
			for e: Dictionary in Mailbox.inbox():
				Mailbox.delete(str(e["uid"]))
		_:
			for i: int in 4:
				step()
