extends GutTest
## Титры: порядок частей и обязательные строки (src/ui/credits/, data/credits.json).


func test_openstreetmap_line_is_there() -> void:
	assert_string_contains(FileAccess.get_file_as_string(CreditsScreen.DATA), "© OpenStreetMap contributors")


func test_left_column_leaves_by_the_black_screen_and_centre_follows() -> void:
	var credits := CreditsScreen.new()
	var frame := Control.new()
	frame.size = Vector2(1280, 720)
	add_child_autofree(frame)
	frame.add_child(credits)
	credits.set_process(false)
	credits._music.stop()
	await wait_process_frames(2)
	var beside: Control = credits.get_node("Beside")
	var centered: Control = credits.get_node("Centered")
	var black: ColorRect = credits.get_node("Black")
	var last: Control = beside.get_child(-1)
	var bottom: float = last.position.y + last.size.y
	assert_lt(bottom, credits.size.y * 2.0, "строки не растянуты")
	credits._time = credits.black_at()
	credits._place()
	assert_almost_eq(beside.position.y + bottom, 0.0, 1.0, "столбец слева уехал")
	assert_eq(black.color.a, 1.0, "экран чёрный")
	assert_almost_eq(centered.position.y, credits.size.y, 1.0, "второй столбец ещё под экраном")
	credits._time = credits.length()
	credits._place()
	var final: Control = centered.get_child(-1)
	assert_almost_eq(centered.position.y + final.position.y + final.size.y * 0.5, credits.size.y * 0.5, 1.0, "последний блок посередине")
	assert_eq(centered.modulate.a, 0.0, "погас вместе с музыкой")
	watch_signals(credits)
	credits._time = credits.length()
	credits._process(0.01)
	credits._process(0.01)
	assert_signal_emit_count(credits, "finished", 1)


func test_opens_over_the_scene_without_blocking_it() -> void:
	var credits := CreditsScreen.new()
	add_child_autofree(credits)
	assert_eq(credits.modulate.a, 0.0, "сцена под титрами ещё видна")
	assert_eq(credits.mouse_filter, Control.MOUSE_FILTER_IGNORE)
