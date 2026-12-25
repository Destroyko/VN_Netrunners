class_name StoryWalker
extends RefCounted
## Игрок для сквозных тестов: `step()` делает следующее нужное сюжету дело, `chaos()` — любое
## случайное, что игрок может сделать в квартире. Кликает по настоящей сцене комнаты.
##
## Вместо рабочего стола — событие (стол меняет сцену, в тесте этого нельзя).

const FLASH: String = "item_flash_backup"
const DAY_ONE: String = "main_settling"
const DAY_TWO: String = "main_second_day"
const MORNING: int = 8 * 60

var room: Node
var rng := RandomNumberGenerator.new()
## Что делали — в сообщение упавшего теста.
var trail: PackedStringArray = []


func quest() -> String:
	for id: String in [DAY_ONE, DAY_TWO]:
		if Quests.active().has(id):
			return id
	return ""


func stage() -> String:
	return GameState.get_quest_stage(quest()) if not quest().is_empty() else ""


func playing() -> String:
	return DialogueManager.current.id if DialogueManager.is_active() else ""


func moment() -> String:
	return "%s:%s [%s] %s" % [quest(), stage(), Locations.current(), Clock.format_now()]


# --- По сюжету ---------------------------------------------------------------------------

## Одно действие к цели текущего этапа.
func step() -> void:
	if DialogueManager.is_active():
		_say(0)
		return
	match stage():
		"to_room", "go_back":
			if Locations.current() == "loc_room":
				_toward("loc_corridor")
			else:
				_toward("loc_room")
		"pc":
			if not PcPower.is_on():
				PcPower.power_on()
			EventBus.emergency_console_shown.emit()
		"ask", "return_usb":
			_meet("loc_roommate_room", "Сломанный ПК" if stage() == "ask" else "Вернуть флешку")
		"install":
			if Inventory.has(FLASH):
				Room.insert(Inventory.first_uid(FLASH), Filesystem.for_node(Network.HOME_ID))
			if PcPower.is_on():
				PcPower.reboot()
			else:
				PcPower.power_on()
			Clock.advance(5)
		"eject":
			Room.eject()
		"kitchen", "greet":
			_meet("loc_kitchen")
		"breakfast":
			if _toward("loc_kitchen"):
				room.call("click", "fridge_breakfast")
		"job":
			if not PcPower.is_on():
				PcPower.power_on()
				Clock.advance(5)
			if _toward("loc_room_desk"):
				room.call("click", "monitor")
		"jog", "run":
			_jog()
		"sleep":
			if _toward("loc_room"):
				Rest.sleep_until(MORNING)


## Дождаться утра по телефону; устал — дойти до кровати и лечь, как советует герой.
func _until_morning() -> void:
	if Fatigue.refusal(Fatigue.WAIT).is_empty():
		Rest.wait_until(MORNING)
		return
	for i: int in 5:
		if _toward("loc_room"):
			Rest.sleep_until(MORNING)
			return


## Дойти до пробежки: дверь открыта только днём.
func _jog() -> void:
	# На красной отметке герой не побежит: сначала выспаться, как он и советует.
	if not Fatigue.refusal("jog").is_empty():
		if _toward("loc_room"):
			Rest.sleep_until(MORNING)
		return
	for id: String in ["path", "door_jog"]:
		if not Locations.object(id).is_empty():
			room.call("click", id)
			return
	if Locations.current() != "loc_corridor":
		_toward("loc_corridor")
	else:
		_until_morning()


## Подойти к соседке и заговорить; её нет — подождать утра.
func _meet(where: String, topic: String = "") -> void:
	if not _toward(where):
		return
	if Locations.object("chr_roommate").is_empty():
		_until_morning()
		return
	room.call("click", "chr_roommate")
	if topic.is_empty() or not DialogueManager.is_active():
		return
	for i: int in DialogueManager.current.choices().size():
		if str(DialogueManager.current.choices()[i]["text"]) == topic:
			DialogueManager.choose(i)
			return


## Шаг к локации по дверям; true — уже там.
func _toward(to: String) -> bool:
	var here: String = Locations.current()
	if here == to:
		return true
	var next: String = _next_hop(here, to)
	for object: Dictionary in Locations.objects(here):
		if not next.is_empty() and str(object.get("to", "")) == next:
			room.call("click", str(object["id"]))
			break
	return false


func _next_hop(from: String, to: String) -> String:
	var came: Dictionary = {from: ""}
	var queue: Array[String] = [from]
	while not queue.is_empty():
		var at: String = queue.pop_front()
		if at == to:
			while str(came[at]) != from:
				at = str(came[at])
			return at
		for object: Dictionary in Locations.objects(at):
			var next: String = str(object.get("to", ""))
			if not next.is_empty() and not came.has(next):
				came[next] = at
				queue.append(next)
	return ""


func _say(option: int) -> void:
	var run: DialogueRun = DialogueManager.current
	if run.node().has("input"):
		DialogueManager.submit("Макс")
	elif run.has_choices():
		DialogueManager.choose(option % run.choices().size())
	else:
		DialogueManager.advance()


# --- Как попало --------------------------------------------------------------------------

## Случайное действие: бродить, болтать, ждать сутками, спать не вовремя, дёргать питание, тратить всё.
func chaos() -> void:
	if DialogueManager.is_active():
		trail.append("реплика")
		_say(rng.randi_range(0, 5))
		return
	match rng.randi_range(0, 9):
		0:
			var minutes: int = rng.randi_range(1, 24 * 60)
			trail.append("ждать %d" % minutes)
			Rest.pass_time(minutes, Rest.MODE_WAIT)
		1:
			var alarm: int = rng.randi_range(0, 24 * 60 - 1)
			trail.append("спать до %d" % alarm)
			if bool(StoryEngine.attempt("attempt.sleep")["ok"]):
				Rest.sleep_until(alarm)
		2:
			trail.append("питание")
			if PcPower.is_on():
				PcPower.shut_down()
			else:
				PcSwitch.turn_on()
		3:
			trail.append("экран ПК")
			if PcPower.is_on() and Room.os_level() == Terminal.OS_NORMAL:
				StoryEngine.attempt("attempt.open_pc")
			elif PcPower.is_on() and bool(StoryEngine.attempt("attempt.open_pc")["ok"]):
				EventBus.emergency_console_shown.emit()
		4:
			trail.append("флешка")
			if Inventory.has(FLASH):
				Room.insert(Inventory.first_uid(FLASH), Filesystem.for_node(Network.HOME_ID))
			else:
				Room.eject()
		5:
			trail.append("без денег")
			GameState.set_money(0)
		_:
			var objects: Array = Locations.objects(Locations.current()).filter(func(o: Dictionary) -> bool:
				return not str(o.get("kind", "")) in ["monitor", "bed", "bench", "container", "system_block"])
			if not objects.is_empty():
				var id: String = str((objects[rng.randi_range(0, objects.size() - 1)] as Dictionary)["id"])
				trail.append(id)
				room.call("click", id)
