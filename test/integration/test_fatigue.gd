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
