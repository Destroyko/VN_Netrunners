extends GutTest
## Оформление окна диалога (docs/art/dialogue-ui-prompt.md, 17.12.2026): панель прижата к краю, ярлык
## имени — от её левого края, термины без подчёркивания, ромб «дальше» только когда можно кликать.

var overlay: CanvasLayer = DialogueOverlay


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()
	while not DialogueOverlay.is_settled():
		await get_tree().process_frame


func after_each() -> void:
	DialogueManager.clear()
	overlay.call("set_speed", AppSettings.DEFAULT_TEXT_SPEED)


func test_panel_touches_left_and_bottom_edges() -> void:
	DialogueManager.request("dlg_test")
	var box: Control = overlay.get("box") as Control
	var view: Vector2 = box.get_viewport_rect().size
	assert_eq(box.get_global_rect().position.x, 0.0, "прижата к левому краю")
	assert_eq(box.get_global_rect().end.y, view.y, "прижата к низу")


func test_name_tab_starts_at_panel_edge_and_sits_on_it() -> void:
	DialogueManager.request("dlg_test")
	var box: Control = overlay.get("box") as Control
	var tab: Control = overlay.find_child("SpeakerTab", true, false) as Control
	assert_true(tab.visible)
	assert_eq(tab.get_global_rect().position.x, box.get_global_rect().position.x)
	assert_eq(tab.get_global_rect().end.y, box.get_global_rect().position.y, "низом на верхней линии панели")
	assert_gte(tab.size.x, DialogueNameTab.MIN_WIDTH, "не обрывок")


func test_terms_are_coloured_without_underline() -> void:
	DialogueManager.request("dlg_test")
	DialogueManager.advance()
	var text: RichTextLabel = overlay.find_child("Text", true, false) as RichTextLabel
	assert_false(text.meta_underlined)
	assert_string_contains(text.text, DialogueSkin.color("term").to_html(false))


func test_choices_are_styled_buttons() -> void:
	DialogueManager.request("dlg_test")
	DialogueManager.advance()
	var choice: Button = overlay.find_child("Choice_0", true, false) as Button
	assert_true(choice is DialogueChoiceButton)
	assert_eq(choice.theme_type_variation, &"DialogueChoice")


func test_next_mark_only_when_click_goes_on() -> void:
	DialogueManager.request("dlg_test")
	# Скорость из настроек ставится при старте диалога — после него текст сразу целиком.
	overlay.call("set_speed", 0.0)
	overlay.call("show_node")
	var frame: DialogueFrame = overlay.find_child("DialogueFrame", true, false) as DialogueFrame
	await wait_process_frames(2)
	assert_true(frame.ready_mark, "реплика дочитана, выборов нет")
	DialogueManager.advance()
	await wait_process_frames(2)
	assert_false(frame.ready_mark, "есть выбор — ромба нет")
	overlay.call("set_speed", 5.0)
	DialogueManager.choose(1)
	overlay.call("show_node")
	await wait_process_frames(2)
	assert_false(frame.ready_mark, "текст ещё набирается")


func test_choices_sit_right_above_the_panel() -> void:
	# Без экрана окно крошечное: столбик не помещается над панелью. Размер — как в игре.
	var root: Window = get_tree().root
	var was: Vector2i = root.size
	root.size = Vector2i(1280, 720)
	DialogueManager.request("dlg_test")
	DialogueManager.advance()
	await wait_process_frames(2)
	var box: Rect2 = (overlay.get("box") as Control).get_global_rect()
	var column: Rect2 = (overlay.find_child("Choices", true, false) as Control).get_global_rect()
	assert_almost_eq(column.end.x, box.end.x, 1.0, "правым краем — к правому краю панели")
	assert_almost_eq(column.end.y, box.position.y - DialogueOverlay.CHOICES_GAP, 1.0, "прямо над панелью")
	root.size = was


func test_window_takes_the_same_share_of_any_screen() -> void:
	var root: Window = get_tree().root
	var old: float = root.content_scale_factor
	var shares: Array[Vector2] = []
	# Без экрана окно тестов крошечное: масштабом делаем из него экран 720 и 1440 строк.
	var small: float = minf(root.size.x / 1280.0, root.size.y / 720.0)
	for screens: float in [1.0, 2.0]:
		root.content_scale_factor = small / screens
		overlay.call("_fit")
		await wait_process_frames(2)
		var view: Vector2 = root.get_visible_rect().size
		var text: Control = overlay.find_child("Text", true, false) as Control
		var unit: float = minf(view.x / 1280.0, view.y / 720.0)
		shares.append(Vector2(overlay.box.size.y, text.get_theme_font_size("normal_font_size")) / unit)
	root.content_scale_factor = old
	overlay.call("_fit")
	assert_almost_eq(shares[0].x, DialogueOverlay.BOX_HEIGHT + DialogueOverlay.BOX_RISE, 1.0)
	assert_almost_eq(shares[0].x, shares[1].x, 1.0, "высота панели")
	assert_almost_eq(shares[0].y, shares[1].y, 1.0, "шрифт реплики")


func test_name_and_black_screen_are_larger_than_the_line() -> void:
	assert_gt(DialogueOverlay.BLACK_FONT_SIZE, DialogueOverlay.TEXT_FONT_SIZE)
	assert_gt(DialogueOverlay.SPEAKER_FONT_SIZE, DialogueOverlay.TEXT_FONT_SIZE, "имя крупнее реплики")
