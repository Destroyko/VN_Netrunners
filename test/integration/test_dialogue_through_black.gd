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
			await wait_seconds(DialogueOverlay.FADE_SECONDS + 0.1)


func after_each() -> void:
	DialogueManager.drop()


func test_caption_goes_out_then_frame_appears() -> void:
	assert_eq(DialogueOverlay.darkness(), 1.0, "после подписи экран уже чёрный")
	await wait_seconds(DialogueOverlay.CAPTION_SECONDS + DialogueOverlay.BLACK_SECONDS + DialogueOverlay.FADE_SECONDS + 0.2)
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
	DialogueManager.current.background = NEW
	EventBus.dialogue_node_changed.emit(DialogueManager.current.id, DialogueManager.current.node_id)
	var at: String = DialogueManager.current.node_id
	assert_true(DialogueOverlay.is_crossing())
	assert_false(DialogueOverlay.box.visible, "реплика спрятана")
	assert_eq(DialogueOverlay.backdrop_path(), OLD, "сначала гаснет прежний кадр")
	DialogueOverlay.proceed()
	assert_eq(DialogueManager.current.node_id, at, "клик не пролистывает невидимую реплику")
	await wait_seconds(DialogueOverlay.FADE_SECONDS + DialogueOverlay.BLACK_SECONDS * 0.5)
	assert_eq(DialogueOverlay.darkness(), 1.0)
	assert_eq(DialogueOverlay.backdrop_path(), NEW, "под чёрным стоит новый")
	assert_false(DialogueOverlay.box.visible)
	await wait_seconds(DialogueOverlay.FADE_SECONDS + DialogueOverlay.BLACK_SECONDS)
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
