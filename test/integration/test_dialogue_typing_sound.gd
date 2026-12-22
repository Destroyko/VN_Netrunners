extends GutTest
## Звук набора в окне диалога: звучит, пока текст печатается; клик «вся строка» обрывает; выключатель.

var overlay: CanvasLayer
var sound: DialogueTypingSound


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()
	overlay = get_tree().root.get_node("DialogueOverlay") as CanvasLayer
	sound = overlay.call("typing_sound") as DialogueTypingSound


func after_each() -> void:
	DialogueManager.clear()
	overlay.call("set_speed", AppSettings.DEFAULT_TEXT_SPEED)
	sound.enabled = true


func _start(speed: float, on: bool = true) -> void:
	DialogueManager.request("dlg_test")
	sound.enabled = on
	overlay.call("set_speed", speed)
	overlay.call("show_node")


func test_ticks_while_typing_and_click_cuts_it() -> void:
	_start(20.0)
	await wait_seconds(0.3)
	assert_true(bool(overlay.call("is_typing")))
	assert_gt(sound.ticks, 0, "стучит, пока печатается")
	sound.play()
	overlay.call("proceed")
	assert_false(sound.playing, "вся строка по клику — тишина сразу")
	var after_click: int = sound.ticks
	await wait_seconds(0.3)
	assert_eq(sound.ticks, after_click, "и дальше тихо")


func test_instant_text_is_silent() -> void:
	_start(0.0)
	await wait_seconds(0.2)
	assert_eq(sound.ticks, 0)


func test_switch_turns_it_off() -> void:
	_start(20.0, false)
	await wait_seconds(0.3)
	assert_eq(sound.ticks, 0)


func test_black_screen_is_silent() -> void:
	DialogueManager.request("dlg_intro_short")
	sound.ticks = 0
	await wait_seconds(0.5)
	assert_ne(str(overlay.call("fade_text")), "", "идёт чёрный экран")
	assert_eq(sound.ticks, 0)
