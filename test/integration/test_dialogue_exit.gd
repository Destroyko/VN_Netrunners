extends GutTest
## Конец диалога: окно, спрайт и размытие уходят плавно (docs/tech/dialogue-format.md, «Конец диалога»).

var window: Control
var swap: DialogueSpriteSwap


func before_each() -> void:
	GameState.reset()
	DialogueManager.drop()
	window = DialogueOverlay.find_child("Window", true, false) as Control
	swap = DialogueOverlay.find_child("SpriteSwap", true, false) as DialogueSpriteSwap


func after_each() -> void:
	DialogueManager.drop()


func _settle() -> void:
	while not DialogueOverlay.is_settled():
		await get_tree().process_frame


## Дойти до конца разговора; в кадре — соседка.
func _talk_to_the_end() -> void:
	DialogueManager.request("dlg_day1_usb_return")
	await _settle()
	while DialogueManager.is_active():
		if DialogueManager.current.has_choices():
			DialogueManager.choose(0)
		else:
			DialogueManager.advance()


func test_everything_leaves_together_and_catches_clicks() -> void:
	await _talk_to_the_end()
	swap.finish()
	var catcher: Control = DialogueOverlay.find_child("ClickCatcher", true, false) as Control
	assert_true(DialogueOverlay.box.visible, "окно ещё на экране")
	await wait_process_frames(3)
	assert_true(DialogueOverlay.is_exiting())
	assert_true(catcher.visible, "клик не попадает в комнату")
	assert_lt(window.modulate.a, 1.0)
	assert_gt(window.position.y, 0.0, "уходит вниз")
	DialogueOverlay.proceed()
	await _settle()
	assert_false(DialogueOverlay.box.visible)
	assert_false(catcher.visible)
	assert_false(DialogueOverlay.portrait_shown())
	assert_false(DialogueOverlay.blur_visible())
	assert_eq([window.modulate.a, window.position.y], [1.0, 0.0], "к следующему разговору — на месте")


func test_next_dialogue_right_away_keeps_her_on_screen() -> void:
	await _talk_to_the_end()
	swap.finish()
	assert_true(swap.current.visible)
	DialogueManager.request("dlg_day1_usb_return")
	for i: int in 10:
		assert_true(swap.current.visible)
		assert_eq(swap.current.self_modulate.a, 1.0, "не уезжает и не выезжает заново")
		assert_eq(window.modulate.a, 1.0)
		await get_tree().process_frame


func test_dialogue_started_halfway_brings_the_window_back() -> void:
	await _talk_to_the_end()
	await wait_process_frames(3)
	DialogueManager.request("dlg_day1_usb_return")
	assert_false(DialogueOverlay.is_exiting())
	await _settle()
	assert_true(DialogueOverlay.box.visible)
	assert_eq([window.modulate.a, window.position.y], [1.0, 0.0])
	assert_true(DialogueOverlay.blur_visible())


func test_load_and_menu_close_at_once() -> void:
	DialogueManager.request("dlg_day1_usb_return")
	DialogueManager.drop()
	assert_false(DialogueOverlay.box.visible)
	assert_false(DialogueOverlay.is_exiting())


func test_black_screen_clears_smoothly_at_the_end() -> void:
	DialogueManager.request("dlg_intro_short")
	await _settle()
	DialogueManager.clear()
	await wait_process_frames(3)
	assert_gt(DialogueOverlay.darkness(), 0.0)
	assert_lt(DialogueOverlay.darkness(), 1.0)
	assert_false(DialogueOverlay.box.visible)
	await _settle()
	assert_eq(DialogueOverlay.darkness(), 0.0)


func test_who_comes_on_stage_next() -> void:
	var run: DialogueRun = DialogueRun.begin("dlg_day1_room")
	assert_eq(run.coming_on_stage(), "", "герой один")
	DialogueManager.request("dlg_day1_usb_return")
	assert_eq(DialogueManager.current.coming_on_stage(), "roommate")
