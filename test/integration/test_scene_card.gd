extends GutTest
## Карточка сцены (как в новеллах): значок и слово фазы суток, время, бодрость, голод.


func before_each() -> void:
	GameState.reset()


func _card() -> SceneCard:
	var card := SceneCard.new()
	add_child_autofree(card)
	return card


func test_shows_phase_and_time() -> void:
	Clock.set_time(1, 20 * 60)
	var card: SceneCard = _card()
	assert_string_contains(card.time_text(), "Вечер")
	assert_string_contains(card.time_text(), "20:00")
	assert_eq(card.phase(), "evening")


func test_every_phase_has_word_and_icon() -> void:
	for phase: String in SceneCard.PHASES.keys():
		var icon: String = str((SceneCard.PHASES[phase] as Dictionary)["icon"])
		assert_not_null(GameTheme.glyph(icon), "значок фазы есть: " + icon)


func test_phase_change_updates_card() -> void:
	Clock.set_time(1, 22 * 60)
	var card: SceneCard = _card()
	Clock.set_time(2, 9 * 60)
	card.refresh_time()
	assert_eq(card.phase(), "morning")
	assert_string_contains(card.time_text(), "Утро")


func test_room_scene_has_card_top_left() -> void:
	Clock.set_time(1, 12 * 60)
	var room: Node = load(Screens.ROOM).instantiate()
	add_child_autofree(room)
	var card: SceneCard = room.call("scene_card") as SceneCard
	assert_not_null(card)
	assert_eq((room.call("hud") as RoomHud).place.place_text(), "Комната")
	assert_string_contains(str(room.call("clock_text")), "День")


func test_card_shows_energy() -> void:
	var card: SceneCard = _card()
	Needs.set_energy(33.0)
	EventBus.needs_changed.emit()
	assert_almost_eq(card.vitals.energy_value(), 33.0, 0.6, "настоящая бодрость")


## Подсказки игрового экрана — одной плашкой, а не плашкой темы ПК (баг разработчика, 25.12.2026).
func test_hints_share_the_caption_plate() -> void:
	var hud := RoomHud.new()
	add_child_autofree(hud)
	var want: StyleBoxFlat = DialogueSkin.caption_box(RoomHud.unit_for(hud.get_viewport_rect().size))
	for control: Control in [hud.card.find_child("Energy", true, false).get_parent(),
			hud.card.find_child("Hunger", true, false).get_parent(), hud.tracker]:
		assert_false(control.tooltip_text.is_empty())
		var box: StyleBoxFlat = control.get_theme_stylebox("panel", "TooltipPanel") as StyleBoxFlat
		assert_eq([box.bg_color, box.border_color, box.corner_radius_top_left],
			[want.bg_color, want.border_color, want.corner_radius_top_left], str(control.name))


## Красная отметка — двадцать процентов (разработчик, 25.12.2026); выспался — снова зелёная.
func test_energy_bar_turns_red_at_the_mark() -> void:
	var card: SceneCard = _card()
	var taskbar := Taskbar.new()
	add_child_autofree(taskbar)
	for pair: Array in [[21.0, "ok"], [20.0, "danger"], [5.0, "danger"], [60.0, "ok"]]:
		Needs.set_energy(float(pair[0]))
		EventBus.needs_changed.emit()
		for owner_ui: Node in [card, taskbar]:
			var bar: ProgressBar = owner_ui.find_child("Energy", true, false) as ProgressBar
			var want: Color = DialogueSkin.color(pair[1]) if owner_ui == card else GameTheme.color(pair[1], taskbar.theme_id)
			assert_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, want, "%s: %s" % [owner_ui.name, pair])


## Полоски — во всю ширину карточки, на любом размере экрана (разработчик, 22.12.2026).
func test_bars_take_the_whole_card_width() -> void:
	for unit: float in [1.0, 2.0]:
		var card: SceneCard = _card()
		card.fit(unit)
		await wait_process_frames(2)
		# Вся ширина внутри полей, кроме значка и просвета после него.
		var inner: float = card.size.x - card.get_theme_stylebox("panel").get_minimum_size().x
		assert_almost_eq(card.vitals.bar_width(), inner - (VitalsRow.ICON_SIZE + 8.0) * unit, 1.0, "масштаб %s" % unit)


## Голод — заглушка: убирается одной настройкой, но открытые ворота показывают шкалу всегда.
func test_hunger_bar_is_switched_by_balance() -> void:
	var hud: Dictionary = DataLoader.balance()["hud"] as Dictionary
	var was: bool = bool(hud["show_hunger"])
	hud["show_hunger"] = false
	assert_false(_card().vitals.hunger_visible(), "настройка выключена — полоски нет")
	GameState.set_flag(Gates.HUNGER)
	assert_true(_card().vitals.hunger_visible(), "механика открыта — полоска есть")
	GameState.set_flag(Gates.HUNGER, false)
	hud["show_hunger"] = true
	assert_true(_card().vitals.hunger_visible())
	hud["show_hunger"] = was
