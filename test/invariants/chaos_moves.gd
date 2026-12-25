class_name ChaosMoves
extends RefCounted
## Вольности игрока для бота-хаоса по всей главе: у каждой своё имя, счётчик `hits` показывает, до каких
## механик бот дошёл. Часы идут (`Clock.running`), поэтому загрузку, установку и передачу файла можно
## прервать посередине. Дойти до цели умеют `StoryWalker` и `WeekWalker`, здесь только помехи.

const MOVES: PackedStringArray = [
	"story", "story", "story", "story", "afk", "wait", "bench", "sleep", "tired", "drained", "broke", "power", "cut_boot",
	"usb_in", "usb_out", "usb_out_mid_boot", "stash", "discard", "rename_item", "use_item", "click", "click", "click",
	"roommate", "park", "coffee", "transfer", "trap", "trap", "file", "file", "home_file", "login_wrong", "login_right", "cancel_job", "cut_job", "send_any",
	"reply", "delete_mail", "save_attachment", "save_load", "save_load", "old_save", "leave_pc", "sit",
]
const SLOT_OLD: String = "chaos_old"

var walker: StoryWalker
var week: WeekWalker
var hits: Dictionary = {}
## Что нашлось: строки для отчёта.
var found: PackedStringArray = []
## Куда бот идёт и что сделает на месте.
var _goal: String = ""
var _then: String = ""
var _goal_steps: int = 0


func _init(story: StoryWalker, week_walker: WeekWalker) -> void:
	walker = story
	week = week_walker


func hit(what: String) -> void:
	hits[what] = int(hits.get(what, 0)) + 1


func rnd(most: int) -> int:
	return walker.rng.randi_range(0, most)


func pick(list: Array) -> Variant:
	return list[rnd(list.size() - 1)] if not list.is_empty() else null


## Реальные секунды: часы, полоски и отсчёт срочной цели.
func pass_real(seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		Clock.tick(minf(left, 0.5))
		StoryEngine.tick(minf(left, 0.5))
		left -= 0.5


## Дождаться полоски (загрузка, установка, передача файла).
func finish_bar() -> void:
	for i: int in 2000:
		if not Clock.is_fast_forwarding() or Clock.is_paused():
			return
		pass_real(0.5)


func one() -> void:
	var move: String = MOVES[rnd(MOVES.size() - 1)]
	if DialogueManager.is_active() and not move in ["save_load", "old_save"]:
		hit("реплика")
		walker.trail.append("реплика")
		walker._say(rnd(5))
		return
	if not _goal.is_empty():
		walker.trail.append("идёт в " + _goal)
		_walk()
		return
	walker.trail.append(move)
	call("_" + move)


func story_step() -> void:
	if week.stage().is_empty():
		walker.step()
	else:
		week.step()


func _story() -> void:
	story_step()
	if rnd(3) > 0:
		finish_bar()


func _afk() -> void:
	hit("afk")
	pass_real(float(rnd(600)))


func _wait() -> void:
	if not Rest.can_wait():
		return
	if not Fatigue.refusal(Fatigue.WAIT).is_empty():
		hit("устал: ждать отказался")
		return
	week._stand_up()
	var report: Dictionary = Rest.wait_until(rnd(1439))
	hit("ожидание")
	if not str(report["interrupted"]).is_empty():
		hit("ожидание прервано: " + str(report["interrupted"]))


func _bench() -> void:
	if Locations.current() == "loc_park" and Rest.can_wait() and Fatigue.refusal(Fatigue.WAIT).is_empty():
		hit("скамейка")
		Rest.wait_until(rnd(1439), true)


func _sleep() -> void:
	week._stand_up()
	if not walker._toward("loc_room"):
		return
	if not bool(StoryEngine.attempt("attempt.sleep")["ok"]):
		hit("сон: сюжет не пустил")
		return
	var report: Dictionary = Rest.sleep_until(rnd(1439))
	hit("сон")
	if not str(report["interrupted"]).is_empty():
		hit("сон прерван: " + str(report["interrupted"]))


## Не спал сутки-другие: сил осталось чуть-чуть.
func _tired() -> void:
	Needs.set_energy(float(1 + rnd(20)))
	hit("усталость")


func _drained() -> void:
	Needs.set_energy(0.3)
	hit("без сил")
	Clock.advance(60)


func _broke() -> void:
	GameState.set_money(0)
	hit("без денег")


func _power() -> void:
	if PcSwitch.is_running():
		hit("ПК выключен на " + _where())
		PcSwitch.turn_off()
		week.at_pc = false
	else:
		PcSwitch.turn_on()
		if PcSwitch.is_running():
			hit("ПК включён")


## Выдернул питание посреди загрузки или установки.
func _cut_boot() -> void:
	if PcPower.is_on():
		PcPower.reboot()
	else:
		PcSwitch.turn_on()
	pass_real(float(rnd(20)))
	if PcPower.is_booting():
		hit("выключен посреди " + ("установки" if bool(PcPower._booting["install"]) else "загрузки"))
		PcSwitch.turn_off()
		week.at_pc = false


func flash_uid() -> String:
	for container: String in [Inventory.HERO, Inventory.STORAGE]:
		var uid: String = Inventory.first_uid(StoryWalker.FLASH, container)
		if not uid.is_empty():
			return uid
	return ""


func _usb_in() -> void:
	var uid: String = flash_uid()
	if not uid.is_empty() and bool(Room.insert(uid, Filesystem.for_node(Network.HOME_ID))["ok"]):
		hit("флешка вставлена")


func _usb_out() -> void:
	if Room.eject().is_empty():
		hit("флешка вынута")


func _usb_out_mid_boot() -> void:
	_usb_in()
	if Room.inserted().is_empty():
		return
	if PcPower.is_on():
		PcPower.reboot()
	else:
		PcSwitch.turn_on()
	pass_real(float(rnd(20)))
	if PcPower.is_booting() and Room.eject().is_empty():
		hit("флешка вынута посреди установки")
	if PcPower.is_broken():
		hit("система недописана")


func _things() -> Array:
	var all: Array = []
	for container: String in Inventory.CONTAINERS:
		for entry: Dictionary in Inventory.list(container):
			all.append(str(entry["uid"]))
	return all


func _stash() -> void:
	var uid: Variant = pick(_things())
	if uid != null and Inventory.move(str(uid), Inventory.CONTAINERS[rnd(3)]).is_empty():
		hit("вещь переложена")


func _discard() -> void:
	var uid: Variant = pick(_things())
	if uid == null:
		return
	var kind: String = str((Inventory.find(str(uid))["entry"] as Dictionary)["kind"])
	# Без флешки ПК не починить, такая партия обрывается: выбрасываем её изредка.
	if kind == StoryWalker.FLASH and rnd(9) > 0:
		return
	hit(("выброшено: " if Inventory.discard(str(uid)).is_empty() else "выбросить нельзя: ") + kind)


func _rename_item() -> void:
	var uid: Variant = pick(_things())
	if uid != null and Inventory.rename(str(uid), "  "):
		hit("вещь переименована")


func _use_item() -> void:
	var uid: Variant = pick(_things())
	if uid == null:
		return
	var kind: String = str((Inventory.find(str(uid))["entry"] as Dictionary)["kind"])
	if Inventory.is_consumable(kind) and Inventory.eat(str(uid)):
		hit("выпито или съедено: " + kind)


func _click() -> void:
	week._stand_up()
	var objects: Array = Locations.objects(Locations.current()).filter(func(o: Dictionary) -> bool:
		return not str(o.get("kind", "")) in ["monitor", "bed", "bench", "container", "system_block"])
	var object: Variant = pick(objects)
	if object != null:
		hit("клик " + str((object as Dictionary)["id"]))
		walker.room.call("click", str((object as Dictionary)["id"]))


## Дойти за несколько ходов и что-то там сделать: за один ход сцена меняет одну комнату.
func _go(to: String, then: String) -> void:
	week._stand_up()
	_goal = to
	_then = then
	_goal_steps = 12


func _walk() -> void:
	_goal_steps -= 1
	if walker._toward(_goal):
		_goal = ""
		call("_" + _then)
	elif _goal_steps <= 0:
		hit("не дошёл: " + _goal)
		_goal = ""


func _roommate() -> void:
	var at: String = CharacterSchedule.location_of("roommate")
	if not at.is_empty():
		_go(at, "greet")


func _greet() -> void:
	if Locations.object("chr_roommate").is_empty():
		return
	walker.room.call("click", "chr_roommate")
	if DialogueManager.is_active():
		hit("разговор с Джейн по клику")


func _park() -> void:
	# Дверь в парк открыта только в дни пробежки.
	if GameState.has_flag("gate.jogging"):
		_go("loc_park", "stroll")


func _stroll() -> void:
	hit("парк")
	if rnd(1) == 0 and not Locations.object("path").is_empty():
		hit("пробежка")
		walker.room.call("click", "path")
	else:
		_bench()


func _coffee() -> void:
	_go("loc_kitchen", "brew")


func _brew() -> void:
	if not Locations.object("coffee").is_empty():
		hit("кофе на кухне")
		walker.room.call("click", "coffee")


# --- Терминал и почта ------------------------------------------------------------------------

func _file() -> void:
	if not week.t.is_remote():
		_login_right()
		return
	_touch_file(func(line: String) -> void: week.run(line), Filesystem.for_node(week.t.node_id()), week.t.node_id())


func _home_file() -> void:
	if not week.t.has_job():
		_touch_file(func(line: String) -> void: week.t.execute_local(line), Filesystem.for_node(Network.HOME_ID), Network.HOME_ID)


func _touch_file(run: Callable, fs: Filesystem, node: String) -> void:
	var path: Variant = pick(Array(fs.paths()))
	if path == null or not PcPower.is_on():
		return
	var line: String = str(pick(["rm %s", "mv %s /home/x.txt", "mv %s /home/new/", "cp %s /home/copy.txt", "get %s", "edit"]))
	if line == "edit":
		if fs.file_data(str(path)).has("text"):
			week.t.save_edit(node, str(path), "")
			hit("файл очищен")
		return
	hit("файл: " + line.get_slice(" ", 0) + ("" if node == Network.HOME_ID else " на чужом ПК"))
	walker.trail.append(line % path)
	run.call(line % path)
	# Вопрос «удалить системный файл?» — то да, то нет.
	var yes: bool = rnd(1) == 0
	if node == Network.HOME_ID:
		week.t.answer_local(yes)
	elif week.t.has_question():
		week.run("y" if yes else "n")
	if Filesystem.for_node(node).has_file(str(path)) or not str(path).begins_with("/sys/"):
		return
	hit("системный файл убран " + ("у себя" if node == Network.HOME_ID else "на чужом ПК"))


func _login_right() -> void:
	var part: String = week.stage().get_slice(":", 0)
	if WeekWalker.LOGINS.has(part) and week._sit():
		var login: Array = WeekWalker.LOGINS[part]
		if week._login(str(login[0]), str(login[1]), str(login[2])):
			hit("вход по паролю")


func _login_wrong() -> void:
	var part: String = week.stage().get_slice(":", 0)
	if WeekWalker.LOGINS.has(part) and not week.t.is_remote() and week._sit():
		week.run("connect " + str((DataLoader.nodes()[str(WeekWalker.LOGINS[part][0])] as Dictionary)["address"]))
		week.run("qwerty")
		hit("неверный пароль")


## Большой файл в пути, и посреди передачи что-то случается.
func _transfer() -> void:
	if not week.t.is_remote():
		_login_right()
	if not week.t.is_remote() or week.t.has_job():
		return
	var fs: Filesystem = Filesystem.for_node(week.t.node_id())
	var best: String = ""
	for path: String in fs.paths():
		if best.is_empty() or Filesystem.size_kb(fs.file_data(path)) > Filesystem.size_kb(fs.file_data(best)):
			best = path
	if best.is_empty():
		return
	week.run("get " + best)
	pass_real(0.5)
	if not week.t.has_job():
		return
	hit("передача файла начата")
	match rnd(4):
		0: _cancel_job()
		1: _cut_job()
		2:
			hit("dc посреди передачи")
			week.run("dc")
		3: _drained()
		_: finish_bar()


## Заказ 6: стереть всё и посмотреть, что будет, если тянуть, сохраняться или выдернуть питание.
func _trap() -> void:
	if week.stage() == "side_job_6:do":
		for i: int in 12:
			if week.stage() != "side_job_6:do" or DialogueManager.is_active():
				break
			week.step()
			finish_bar()
	if week.stage() != "side_job_6:leave":
		return
	hit("отсчёт заказа 6")
	pass_real(float(rnd(20)))
	match rnd(4):
		0: _save_load()
		1: _power()
		2: _usb_out_mid_boot()
		3: pass_real(40.0)
		_: week.run("dc")
	if GameEnding.is_running():
		hit("арест")


func _cancel_job() -> void:
	if week.t.has_job():
		week.t.cancel_job()
		hit("Ctrl+C посреди передачи")


## Выключил ПК, пока идёт передача.
func _cut_job() -> void:
	if Clock.is_fast_forwarding() and PcPower.is_on():
		hit("ПК выключен посреди передачи")
		PcSwitch.turn_off()
		week.at_pc = false


func _send_any() -> void:
	var to: Variant = pick(Mailbox.contacts())
	if to == null or not week._sit():
		return
	var file: Variant = pick(Array(Filesystem.for_node(Network.HOME_ID).paths()))
	# То самое поле, куда бросают файл из «Файлов».
	var zone := AttachZone.new()
	var taken: PackedStringArray = []
	zone.file_added.connect(func(path: String) -> void: taken.append(path))
	if file != null:
		zone.take({"remote_file": file, "node": Network.HOME_ID})
	zone.free()
	if not taken.is_empty():
		hit("файл брошен во вложения")
	if Mailbox.send(str(to), "", "", taken):
		hit("письмо не по делу")


func _reply() -> void:
	for e: Dictionary in Mailbox.inbox():
		var replies: Array = Mailbox.available_replies(str(e["uid"]))
		if not replies.is_empty() and week._sit():
			hit("ответ на письмо")
			Mailbox.reply(str(e["uid"]), str((pick(replies) as Dictionary)["id"]))
			return


func _delete_mail() -> void:
	var e: Variant = pick(Mailbox.inbox())
	if e != null and Mailbox.delete(str((e as Dictionary)["uid"])):
		hit("письмо удалено")


func _save_attachment() -> void:
	var e: Variant = pick(Mailbox.inbox())
	if e != null and not Mailbox.save_attachment(str((e as Dictionary)["uid"]), 0).is_empty():
		hit("вложение сохранено")


func _leave_pc() -> void:
	if week.at_pc:
		hit("отошёл от ПК")
	week._stand_up()


func _sit() -> void:
	if PcPower.is_broken():
		hit("сел за ПК с недописанной системой")
	if not Fatigue.refusal(Fatigue.PC).is_empty():
		hit("устал: за ПК не сел")
	week._sit()


# --- Сохранения ------------------------------------------------------------------------------

func _where() -> String:
	return week.stage() if not week.stage().is_empty() else walker.stage()


func _save_load() -> void:
	var error: String = SaveSystem.save(SaveSystem.SLOT_MANUAL)
	if not error.is_empty():
		hit("сохранение запрещено: " + ("отсчёт" if error == SaveSystem.URGENT_ERROR else "полоска"))
		return
	hit("сохранение и загрузка" + (" в разговоре" if DialogueManager.is_active() else ""))
	var before: Dictionary = _comparable()
	_load(SaveSystem.SLOT_MANUAL)
	var after: Dictionary = _comparable()
	for key: String in before.keys():
		if before[key] != after.get(key):
			found.append("сейв меняет «%s»: было %s, стало %s" % [key, str(before[key]).left(300), str(after.get(key)).left(300)])


## Вернулся к старому сейву: мир откатился.
func _old_save() -> void:
	if SaveSystem.exists(SLOT_OLD) and rnd(1) == 0:
		hit("загружен старый сейв")
		_load(SLOT_OLD)
	else:
		SaveSystem.save(SLOT_OLD)


func _comparable() -> Dictionary:
	var state: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict())) as Dictionary
	if state.has("network"):
		(state["network"] as Dictionary).erase("session")
	return state


func _load(slot: String) -> void:
	var error: String = SaveSystem.load_slot(slot)
	if not error.is_empty():
		found.append("сейв не загрузился: " + error)
	week.t = Terminal.new()
	week.at_pc = false
