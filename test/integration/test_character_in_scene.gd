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


## Имя персонажа в подписи двери и места — подстановкой: сменится в names.json, сменится и тут.
func test_neighbor_room_is_called_by_name() -> void:
	var title: String = "Комната %s" % str(DataLoader.names()["name_roommate"])
	Clock.set_time(1, 20 * 60)
	assert_eq((_room("loc_corridor").call("object_button", "door_neighbor") as Button).tooltip_text, title)
	var place: Label = _room("loc_roommate_room").find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == title).pop_front()
	assert_not_null(place, "место на экране")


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


## Каждая тема с каждым собеседником: окно, спрайт, размытие и фон стоят, меняется только текст.
func test_topic_follows_the_talk_without_a_break() -> void:
	var swap: DialogueSpriteSwap = DialogueOverlay.find_child("SpriteSwap", true, false) as DialogueSpriteSwap
	var window: Control = DialogueOverlay.find_child("Window", true, false) as Control
	for who: String in DataLoader.characters().keys().filter(func(id: String) -> bool: return not id.begins_with("_")):
		for topic: Dictionary in CharacterTopics.all(who):
			# Тема с direct начинается без приветствия — перехода к ней нет.
			if bool(topic.get("direct", false)):
				continue
			GameState.reset()
			DialogueManager.drop()
			# Вечер в её комнате: персонаж нарисован в кадре — там разрыв и видно.
			Clock.set_time(1, 21 * 60 + 30)
			for need: Dictionary in topic.get("requires", []) as Array:
				GameState.set_flag(str(need["flag"]))
			var room: Node = _room("loc_roommate_room")
			var leaving: TextureRect = room.find_child("LeavingArt", true, false) as TextureRect
			assert_true(CharacterTopics.talk(who))
			while not DialogueOverlay.is_settled() or swap.is_changing() or leaving.texture != null:
				await get_tree().process_frame
			var background: String = str(room.call("background_path"))
			var place: Vector2 = swap.current.position
			var titles: Array = DialogueManager.current.choices().map(func(c: Dictionary) -> String: return str(c["text"]))
			DialogueManager.choose(titles.find(str(topic["title"])))
			assert_eq(DialogueManager.current.id, str(topic["dialogue"]))
			for i: int in 20:
				# Другая эмоция проявляется поверх прежней — та под ней непрозрачна.
				var solid: bool = swap.current.self_modulate.a == 1.0 or (swap.ghost.visible and swap.ghost.self_modulate.a == 1.0)
				var still: Array = [swap.current.visible, solid, swap.current.position,
					DialogueOverlay.box.visible, window.modulate.a, DialogueOverlay.blur_visible(), leaving.texture == null, str(room.call("background_path"))]
				if still != [true, true, place, true, 1.0, true, true, background]:
					fail_test("%s, кадр %d: %s" % [topic["id"], i, still])
					break
				await get_tree().process_frame
			DialogueManager.clear()
			assert_true(DialogueOverlay.is_exiting(), "настоящий конец — уходит плавно")
			assert_not_null(leaving.texture, "и кадр меняется плавно")
			room.queue_free()


func test_hero_is_moved_out_when_the_room_closes() -> void:
	Clock.set_time(1, 23 * 60 + 59)
	var room: Node = _room("loc_roommate_room")
	ScreenVeil.animate = true
	Clock.advance(1)
	ScreenVeil.animate = false
	assert_true(bool(room.call("is_evicting")), "затемнение началось")
	await wait_until(func() -> bool: return not bool(room.call("is_evicting")), 3.0)
	assert_eq(Locations.current(), "loc_corridor")
	assert_eq(room.call("title_text"), "Коридор")


func test_late_thought_sounds_only_at_night() -> void:
	for step: Array in [[8 * 60, false], [19 * 60, false], [21 * 60 + 59, false], [22 * 60, true], [0, true], [5 * 60 + 59, true]]:
		var text: String = HeroThoughts.thought(str(load("res://src/ui/location/location_view.gd").evict_thought(int(step[0]))))
		assert_ne(text, "")
		assert_eq(text.contains("поздно"), step[1], str(step[0]))


func test_pose_without_a_frame_is_never_invisible() -> void:
	# Днём в выходной она у себя, а кадра с ней нет — ни на цвете, ни на картинке пустой комнаты.
	Clock.set_time(1, 12 * 60)
	assert_eq(str(CharacterSchedule.entry("roommate").get("pose", "")), "sitting")
	for image: String in ["", "res://assets/backgrounds/roommate_room/bg_roommate_room_evening.png"]:
		(Locations.def_of("loc_roommate_room")["background"] as Dictionary)["image"] = image
		var button: Button = _room("loc_roommate_room").call("object_button", "chr_roommate") as Button
		assert_false(button is MaskButton)
		assert_eq(button.text, CharacterNames.display("roommate"), "плашка с именем")
	DataLoader.clear_cache()


func test_kitchen_outfit_matches_the_frame() -> void:
	# На кадре кухни она в уличном — и в разговоре, кадр один на будни, выходные и сюжет.
	for row: Variant in DataLoader.characters()["roommate"]["schedule"]:
		var entry: Dictionary = row as Dictionary
		if str(entry.get("at", "")) == "loc_kitchen" and str(entry.get("pose", "")) == "sitting":
			assert_eq(str(entry.get("outfit", "")), "outdoor", str(entry["when"]))


func test_nobody_jumps_while_hero_watches() -> void:
	Clock.set_time(3, 9 * 60 + 58)
	var room: Node = _room("loc_kitchen")
	var before: String = str(room.call("background_path"))
	for i: int in 5:
		Clock.advance(1)
	assert_not_null(room.call("object_button", "chr_roommate"), "10:03, но герой ещё на кухне")
	assert_eq(str(room.call("background_path")), before)
	Locations.enter("loc_corridor")
	Locations.enter("loc_kitchen")
	assert_null(room.call("object_button", "chr_roommate"), "вышел и вернулся — её уже нет")


## В ту же минуту сработал сюжет: флаг обновляет кадр раньше, чем до комнаты дошёл ход часов.
func test_light_flows_when_a_flag_comes_first() -> void:
	Clock.set_time(1, 21 * 60 + 59)
	var room: Node = _room("loc_room")
	var leaving: TextureRect = room.find_child("LeavingArt", true, false) as TextureRect
	GameState.minute = 22 * 60
	EventBus.flag_changed.emit("world.test", true)
	assert_not_null(leaving.texture, "вечер тает, а не щёлкает")


func test_light_flows_at_the_border_of_day() -> void:
	Clock.set_time(1, 21 * 60 + 59)
	var room: Node = _room("loc_room")
	var leaving: TextureRect = room.find_child("LeavingArt", true, false) as TextureRect
	assert_null(leaving.texture)
	Clock.advance(1)
	assert_string_contains(str(room.call("background_path")), "night")
	assert_string_contains(leaving.texture.resource_path, "evening", "вечер ещё виден и тает")
	Locations.enter("loc_corridor")
	assert_null(leaving.texture, "вышел — прежний свет не тянется за ним")
	Clock.set_time(2, 10 * 60)
	Locations.enter("loc_room")
	Clock.advance(5 * 60)
	assert_null(leaving.texture, "прошло пять часов разом — свет меняется сразу")
