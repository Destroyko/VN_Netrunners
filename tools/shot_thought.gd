extends Node
## Мысль героя по клику в комнате — в настоящем окне, мышью:
##   godot --path . res://tools/shot_thought.tscn
## Вид на стол вечером первого дня: клик по монитору, мысль в окне диалога, клик — окно ушло. Кладёт
## tools/out/thought/<шаг>.png. Свои сейвы не трогать — запускать с другой папкой APPDATA.

const OUT: String = "res://tools/out/thought/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_run.call_deferred()


func _run() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	root.borderless = true
	root.mouse_passthrough = true
	root.size = Vector2i(1920, 1080)
	GameState.reset()
	Clock.reset_pauses()
	GameState.minute = 22 * 60 + 22
	GameState.set_flag("gate.room_settled", true)
	GameState.set_flag("quest.main_settling.bedtime", true)
	PcPower.power_on()
	Locations.enter("loc_room_desk")
	get_tree().change_scene_to_file(Screens.ROOM)
	await _wait(2.0)
	await _shot("1_before")
	await _click(Vector2(500, 420))
	await _wait(0.4)
	print("мысль: ", DialogueManager.current.node() if DialogueManager.is_active() else "НЕТ")
	await _wait(3.0)
	await _shot("2_thought")
	await _click(Vector2(900, 300))
	await _wait(1.2)
	print("разговор окончен: ", not DialogueManager.is_active(), ", полоска: «", get_tree().current_scene.call("output_text"), "»")
	await _shot("3_after")
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _click(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	get_viewport().push_input(move, true)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + what + ".png")
