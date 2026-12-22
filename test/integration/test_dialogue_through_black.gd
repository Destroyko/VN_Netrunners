extends GutTest
## Смена кадра диалога через чёрное (`through_black`): кадр меняется под чёрным, реплика — после.

const OLD: String = "res://assets/backgrounds/intro/bg_ward_talk.png"
const NEW: String = "res://assets/backgrounds/intro/bg_ward_exit.png"


func before_each() -> void:
	GameState.reset()
	DialogueManager.drop()
	DialogueManager.request("dlg_intro_short")
	while not bool(DialogueManager.current.node().get("through_black", false)):
		DialogueManager.advance()
		if DialogueManager.current.node().has("fade"):
			await _settle()


func _settle() -> void:
	while not DialogueOverlay.is_settled():
		await get_tree().process_frame


func after_each() -> void:
	DialogueManager.drop()


func test_caption_goes_out_then_frame_appears() -> void:
	assert_eq(DialogueOverlay.darkness(), 1.0, "после подписи экран уже чёрный")
	await _settle()
	assert_false(DialogueOverlay.is_crossing())
	assert_true(DialogueOverlay.box.visible)
	assert_true(DialogueOverlay.blur_visible(), "воспоминание размыто")


func test_blur_survives_save() -> void:
	var run: DialogueRun = DialogueRun.resume(DialogueManager.current.snapshot())
	assert_eq(run.blur, true)


func test_frame_changes_under_black_and_text_comes_after() -> void:
	# С видимого кадра, а не с подписи: сначала сам кадр гаснет.
	DialogueManager.current.background = OLD
	DialogueOverlay.show_node()
	await _settle()
	DialogueManager.current.background = NEW
	EventBus.dialogue_node_changed.emit(DialogueManager.current.id, DialogueManager.current.node_id)
	var at: String = DialogueManager.current.node_id
	assert_true(DialogueOverlay.is_crossing())
	assert_false(DialogueOverlay.box.visible, "реплика спрятана")
	assert_eq(DialogueOverlay.backdrop_path(), OLD, "сначала гаснет прежний кадр")
	DialogueOverlay.proceed()
	assert_eq(DialogueManager.current.node_id, at, "клик не пролистывает невидимую реплику")
	await wait_seconds(DialogueBlackScreen.FADE_SECONDS + DialogueOverlay.BLACK_SECONDS * 0.5)
	assert_eq(DialogueOverlay.darkness(), 1.0)
	assert_eq(DialogueOverlay.backdrop_path(), NEW, "под чёрным стоит новый")
	assert_false(DialogueOverlay.box.visible)
	await wait_seconds(DialogueBlackScreen.FADE_SECONDS + DialogueOverlay.BLACK_SECONDS)
	assert_false(DialogueOverlay.is_crossing())
	assert_eq(DialogueOverlay.darkness(), 0.0)
	assert_true(DialogueOverlay.box.visible, "реплика — когда кадр уже виден")


func test_dropped_dialogue_leaves_no_black_screen() -> void:
	DialogueManager.drop()
	assert_false(DialogueOverlay.is_crossing())
	assert_eq(DialogueOverlay.darkness(), 0.0)


func test_validator_wants_image() -> void:
	var v := DialogueValidator.new()
	v.validate({"dlg_x": {"id": "dlg_x", "start": "a", "nodes": {
		"a": {"text": "!", "through_black": true, "end": true}}}}, DataLoader.characters(), DataLoader.glossary())
	assert_string_contains("\n".join(v.errors), "through_black")


# --- Группы строк ---------------------------------------------------------------------------

func _at(node_id: String) -> void:
	DialogueManager.drop()
	DialogueManager.request("dlg_intro_short")
	while DialogueManager.current.node_id != node_id:
		DialogueManager.advance()
	await _settle()


func _shown_lines() -> Array:
	return DialogueOverlay.find_child("BlackScreen", true, false).get_node("Lines").get_children() \
		.map(func(l: Label) -> Array: return [l.text, l.modulate.a, l.position.y])


func test_new_game_is_black_from_the_first_frame() -> void:
	DialogueManager.drop()
	DialogueManager.request("dlg_intro_short")
	assert_eq(DialogueOverlay.darkness(), 1.0, "комнаты за спиной не видно")


func test_second_line_appears_below_and_first_stays_in_place() -> void:
	await _at("l02")
	var before: Array = _shown_lines()
	assert_eq(before.size(), 2, "место под вторую строку занято сразу")
	assert_eq([before[0][1], before[1][1]], [1.0, 0.0])
	DialogueOverlay.proceed()
	assert_eq(DialogueManager.current.node_id, "l03")
	DialogueOverlay.proceed()
	assert_eq(DialogueManager.current.node_id, "l03", "клик показал строку целиком, а не пролистнул")
	var after: Array = _shown_lines()
	assert_eq([after[0][1], after[1][1]], [1.0, 1.0])
	assert_eq(after[0][2], before[0][2], "первая строка не прыгнула")


func test_double_click_does_not_skip_a_group() -> void:
	await _at("l03")
	for i: int in 5:
		DialogueOverlay.proceed()
	assert_eq(DialogueManager.current.node_id, "l04", "пока прежняя группа гаснет, клики не листают")
	await _settle()
	assert_eq(_shown_lines().size(), 2)


func test_loaded_in_the_middle_of_a_group() -> void:
	await _at("l12")
	assert_eq(DialogueManager.current.black_group()["index"], 1)
	assert_eq((DialogueManager.current.black_group()["lines"] as Array).size(), 2)


func test_validator_checks_below() -> void:
	var v := DialogueValidator.new()
	v.validate({"dlg_x": {"id": "dlg_x", "start": "a", "nodes": {
		"a": {"text": "!", "next": "b"}, "b": {"fade": "!", "below": true, "end": true}}}}, DataLoader.characters(), DataLoader.glossary())
	assert_string_contains("\n".join(v.errors), "below")


# --- Смена фона -----------------------------------------------------------------------------

func test_backdrop_flows_without_a_gap() -> void:
	await _at("l08")
	DialogueManager.advance()
	var backdrop: DialogueBackdrop = DialogueOverlay.find_child("Backdrop", true, false) as DialogueBackdrop
	var old: TextureRect = backdrop.get_node("Leaving") as TextureRect
	assert_true(backdrop.is_changing())
	while backdrop.is_changing():
		assert_not_null(old.texture)
		assert_eq(old.modulate.a, 1.0, "прежний кадр непрозрачен, пока проявляется новый")
		await get_tree().process_frame
	assert_null(old.texture)
	assert_eq(DialogueOverlay.backdrop_path(), OLD)


# --- Комната меняется только в темноте --------------------------------------------------------

func _freeze() -> Control:
	return DialogueOverlay.find_child("FreezeFrame", true, false) as Control


## Разбор вещей: время и флаг меняют комнату сразу, а экран ещё не потемнел.
func test_old_frame_stays_until_the_screen_is_black() -> void:
	DialogueManager.drop()
	DialogueManager.request("dlg_day1_room")
	await _settle()
	DialogueManager.advance()
	await _settle()
	assert_false(_freeze().visible)
	DialogueManager.advance()
	assert_true(GameState.has_flag("gate.room_settled"), "комната уже другая")
	while DialogueOverlay.darkness() < 1.0:
		assert_true(_freeze().visible, "её закрывает прежний кадр")
		await get_tree().process_frame
	await wait_process_frames(2)
	assert_false(_freeze().visible, "из темноты — новая комната")


func test_old_frame_stays_when_crossing_black() -> void:
	DialogueManager.current.background = OLD
	DialogueOverlay.show_node()
	await _settle()
	EventBus.dialogue_node_changed.emit(DialogueManager.current.id, DialogueManager.current.node_id)
	assert_true(_freeze().visible)
	await _settle()
	assert_false(_freeze().visible)


func test_dropped_dialogue_leaves_no_frozen_frame() -> void:
	DialogueManager.drop()
	DialogueManager.request("dlg_day1_room")
	await _settle()
	DialogueManager.advance()
	DialogueManager.advance()
	DialogueManager.drop()
	await wait_process_frames(2)
	assert_false(_freeze().visible)
