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


func _wait_at_bed(hour: int) -> void:
	PhoneOverlay.open_alarm(PackedStringArray([Rest.MODE_SLEEP, Rest.MODE_WAIT]))
	var alarm: AlarmApp = PhoneOverlay.app_node() as AlarmApp
	alarm.set_alarm(hour, 0)
	(alarm.get_node("Wait") as Button).pressed.emit()


## Багрепорт 25.12.2026: «Подождать» до утра доводило героя до вырубания.
func test_waiting_stops_at_the_red_mark() -> void:
	NeedsManager.always_on = true
	Clock.set_time(2, 12 * 60)
	Needs.set_energy(24.0)
	_wait_at_bed(8)
	NeedsManager.always_on = false
	assert_almost_eq(Needs.energy(), 20.0, 0.1)
	assert_eq(GameState.day, 2)
	assert_false(PhoneOverlay.is_open())
	assert_eq(_shown(), Fatigue.text_of(Fatigue.WAIT))
	DialogueManager.clear()
	var now: int = Clock.total_minutes()
	_wait_at_bed(8)
	assert_eq(Clock.total_minutes(), now, "на отметке ждать не начинает")
	assert_eq(_shown(), Fatigue.text_of(Fatigue.WAIT))


func test_waiting_goes_on_while_the_bed_is_closed() -> void:
	Clock.set_time(2, 12 * 60)
	Needs.set_energy(15.0)
	GameState.set_flag("quest.main_settling.no_sleep", true)
	_wait_at_bed(14)
	assert_eq(GameState.minute, 14 * 60)
	assert_eq(_shown(), "")
