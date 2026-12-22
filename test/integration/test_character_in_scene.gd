extends GutTest
## Персонаж в сцене локации: плашка-заглушка по расписанию, разговор по клику, ночью — вывод героя
## из закрытой комнаты через затемнение (docs/gameplay/locations.md).


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()


func after_each() -> void:
	DialogueManager.clear()


func _room(location: String) -> Node:
	Locations.enter(location)
	var node: Node = (load(Screens.ROOM) as PackedScene).instantiate()
	add_child_autofree(node)
	return node


func test_character_appears_and_leaves_with_the_clock() -> void:
	Clock.set_time(1, 8 * 60)
	var room: Node = _room("loc_kitchen")
	assert_not_null(room.call("object_button", "chr_roommate"), "утром — на кухне")
	Clock.advance(3 * 60)
	assert_null(room.call("object_button", "chr_roommate"), "в 11:00 ушла к себе")


func test_click_on_character_starts_the_talk() -> void:
	Clock.set_time(1, 8 * 60)
	GameState.set_flag("world.test_topics")
	var room: Node = _room("loc_kitchen")
	room.call("click", "chr_roommate")
	assert_eq(DialogueManager.current.id, "dlg_talk_roommate")
	var texts: Array = DialogueManager.current.choices().map(func(c: Dictionary) -> String: return str(c["text"]))
	assert_eq(texts, ["Поболтать", "Ничего"])
	DialogueManager.choose(0)
	assert_eq(DialogueManager.current.id, "dlg_test", "тема — свой диалог, следом")
	assert_false(InventoryOverlay.is_open(), "инвентарь для разговора не нужен — он закрывал двери")


func test_hero_is_moved_out_when_the_room_closes() -> void:
	Clock.set_time(1, 21 * 60 + 59)
	var room: Node = _room("loc_roommate_room")
	ScreenVeil.animate = true
	Clock.advance(1)
	ScreenVeil.animate = false
	assert_true(bool(room.call("is_evicting")), "затемнение началось")
	await wait_until(func() -> bool: return not bool(room.call("is_evicting")), 3.0)
	assert_eq(Locations.current(), "loc_corridor")
	assert_eq(room.call("title_text"), "Коридор")
