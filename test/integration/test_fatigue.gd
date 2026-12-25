extends GutTest
## Герой слишком устал (docs/gameplay/needs.md, «Красная отметка»): за ПК не сесть, пробежку не
## начать; кровать закрыта или открыт сеанс — отказа нет.

var room: Node


func before_each() -> void:
	DialogueManager.clear()
	GameState.reset()
	Clock.reset_pauses()
	GameState.set_flag("gate.room_settled", true)
	GameState.set_var(PcPower.VAR_POWER, PcPower.ON)
	Locations.enter("loc_room_desk")
	room = (load(Screens.ROOM) as PackedScene).instantiate()
	add_child_autofree(room)
	Clock.stop()


func after_each() -> void:
	DialogueManager.clear()
	GameState.reset()
	Clock.reset_pauses()


func _shown() -> String:
	return str(DialogueManager.current.snapshot().get("thought", "")) if DialogueManager.is_active() else ""


func test_pc_is_refused_at_the_red_mark() -> void:
	Needs.set_energy(21.0)
	assert_eq(Fatigue.refusal(Fatigue.PC), "", "выше отметки — можно")
	Needs.set_energy(20.0)
	room.call("click", "monitor")
	assert_eq(_shown(), Fatigue.text_of(Fatigue.PC))
	assert_false(_shown().is_empty())


func test_jog_is_refused_at_the_red_mark() -> void:
	GameState.set_flag("gate.jogging", true)
	Locations.enter("loc_park")
	Needs.set_energy(20.0)
	room.call("click", "path")
	assert_eq(_shown(), Fatigue.text_of("jog"))
	DialogueManager.clear()
	Needs.set_energy(60.0)
	room.call("click", "path")
	assert_eq(DialogueManager.current.id, "dlg_park_jog", "силы есть — вопрос о пробежке")


## Поднять энергию нечем — и запрета нет, иначе игра встаёт.
func test_no_refusal_while_the_bed_is_closed() -> void:
	Needs.set_energy(20.0)
	GameState.set_flag("quest.main_settling.no_sleep", true)
	assert_eq(Fatigue.refusal(Fatigue.PC), "")
	assert_eq(Fatigue.refusal("jog"), "")


func test_open_connection_lets_back_to_the_pc() -> void:
	Needs.set_energy(5.0)
	var session: Dictionary = Network.for_game().session_state()
	session["target"] = "node_job6_laptop"
	session["connected"] = true
	assert_eq(Fatigue.refusal(Fatigue.PC), "")
	assert_ne(Fatigue.refusal("jog"), "", "пробежке сеанс не помогает")
	session["connected"] = false
	assert_ne(Fatigue.refusal(Fatigue.PC), "")


func _wait_on_bench(hour: int) -> void:
	PhoneOverlay.open_alarm(PackedStringArray([Rest.MODE_WAIT]))
	var alarm: AlarmApp = PhoneOverlay.app_node() as AlarmApp
	alarm.set_alarm(hour, 0)
	(alarm.get_node("Wait") as Button).pressed.emit()


## Багрепорт 25.12.2026: «Подождать» до утра доводило героя до вырубания.
func test_waiting_stops_at_the_red_mark() -> void:
	NeedsManager.always_on = true
	Clock.set_time(2, 12 * 60)
	Needs.set_energy(22.0)
	_wait_on_bench(8)
	NeedsManager.always_on = false
	assert_almost_eq(Needs.energy(), 20.0, 0.1)
	assert_eq(GameState.day, 2)
	assert_false(PhoneOverlay.is_open())
	assert_eq(_shown(), Fatigue.text_of(Fatigue.WAIT))
	DialogueManager.clear()
	var now: int = Clock.total_minutes()
	_wait_on_bench(8)
	assert_eq(Clock.total_minutes(), now, "на отметке ждать не начинает")
	assert_eq(_shown(), Fatigue.text_of(Fatigue.WAIT))


func test_waiting_goes_on_while_the_bed_is_closed() -> void:
	Clock.set_time(2, 12 * 60)
	Needs.set_energy(15.0)
	GameState.set_flag("quest.main_settling.no_sleep", true)
	_wait_on_bench(14)
	assert_eq(GameState.minute, 14 * 60)
	assert_eq(_shown(), "")


## На скамейке силы тают вчетверо медленнее, в остальных местах — как обычно.
func test_bench_saves_strength() -> void:
	NeedsManager.always_on = true
	for pair: Array in [[false, 75.0], [true, 78.75]]:
		Clock.set_time(2, 12 * 60)
		Needs.set_satiety(50.0)
		Needs.set_energy(80.0)
		Rest.wait_until(13 * 60, bool(pair[0]))
		assert_almost_eq(Needs.energy(), float(pair[1]), 0.01, str(pair))
	NeedsManager.always_on = false


func test_news_and_talks_interrupt_waiting() -> void:
	Needs.set_energy(80.0)
	var ring := func(kind: String) -> void:
		match kind:
			"mail": Mailbox.deliver("mail_job_offer")
			"message": EventBus.message_received.emit("", "msg_test_urgent")
			"talk": DialogueManager.request("dlg_day2_jog_idea")
	for kind: String in ["mail", "message", "talk"]:
		Clock.set_time(2, 12 * 60)
		var at_ten := func(now: int, _passed: int) -> void:
			if now == 12 * 60 + 10:
				ring.call(kind)
		EventBus.time_advanced.connect(at_ten)
		var report: Dictionary = Rest.wait_until(14 * 60)
		EventBus.time_advanced.disconnect(at_ten)
		assert_eq(int(report["minutes"]), 10, kind)
		DialogueManager.clear()


func test_no_waiting_during_an_open_connection() -> void:
	Needs.set_energy(80.0)
	assert_true(Rest.can_wait())
	var session: Dictionary = Network.for_game().session_state()
	session["target"] = "node_job6_laptop"
	session["connected"] = true
	var now: int = Clock.total_minutes()
	_wait_on_bench(8)
	assert_true((PhoneOverlay.app_node().get_node("Wait") as Button).disabled)
	assert_eq(Clock.total_minutes(), now)
	session["connected"] = false
	PhoneOverlay.close()
