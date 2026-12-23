extends GutTest
## Темы разговора с персонажем: видны по условиям, одноразовая — один раз.


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()
	GameState.set_flag("world.test_topics")


func _ids() -> Array:
	return CharacterTopics.available("roommate").map(func(t: Dictionary) -> String: return str(t["id"]))


func test_direct_topic_starts_without_the_list() -> void:
	assert_true(CharacterTopics.talk("roommate"))
	assert_eq(DialogueManager.current.id, "dlg_talk_roommate", "обычно — приветствие и темы")
	DialogueManager.clear()
	GameState.set_flag("quest.main_second_day.kitchen")
	Locations.enter("loc_kitchen")
	DialogueManager.clear()
	assert_true(CharacterTopics.talk("roommate"))
	assert_eq(DialogueManager.current.id, "dlg_day2_kitchen")
	DialogueManager.clear()


func test_topics_follow_conditions_and_once() -> void:
	assert_eq(_ids(), ["smalltalk"], "тема о пробежке закрыта, пока квест её не открыл")
	GameState.set_flag("quest.example.ask_run")
	assert_eq(_ids(), ["smalltalk", "run"])
	assert_true(CharacterTopics.choose("roommate", "run"), "тема начинает свой диалог")
	assert_eq(_ids(), ["smalltalk"], "одноразовая — больше не видна")
	assert_false(CharacterTopics.choose("roommate", "run"))
