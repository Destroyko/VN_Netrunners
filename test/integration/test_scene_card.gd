extends GutTest
## Карточка сцены (как в новеллах): значок и слово фазы суток, время, место, бодрость, голод, деньги.


func before_each() -> void:
	GameState.reset()


func _card() -> SceneCard:
	var card := SceneCard.new()
	add_child_autofree(card)
	return card


func test_shows_phase_time_and_place() -> void:
	Clock.set_time(1, 20 * 60)
	var card: SceneCard = _card()
	card.show_place("Комната")
	assert_eq(card.place_text(), "Комната")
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
	card.show_place("Комната")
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
	assert_eq(card.place_text(), "Комната")
	assert_string_contains(str(room.call("clock_text")), "День")


func test_card_shows_energy_hunger_and_money() -> void:
	var card: SceneCard = _card()
	Needs.set_energy(33.0)
	EventBus.needs_changed.emit()
	assert_almost_eq(card.vitals.energy_value(), 33.0, 0.6, "настоящая бодрость")
	GameState.add_money(50)
	assert_eq(card.vitals.money_text(), Money.text(GameState.money))


## Полоски — во всю ширину карточки, на любом размере экрана (разработчик, 22.12.2026).
func test_bars_take_the_whole_card_width() -> void:
	for unit: float in [1.0, 2.0]:
		var card: SceneCard = _card()
		card.show_place("Комната")
		card.fit(unit)
		await wait_process_frames(2)
		assert_gt(card.vitals.bar_width(), card.size.x * 0.75, "масштаб %s" % unit)


## Длинное название переносится: ширина карточки прежняя, после короткого она снова прежней высоты.
func test_long_place_keeps_the_width() -> void:
	var card: SceneCard = _card()
	card.show_place("Комната")
	await wait_process_frames(3)
	var was: Vector2 = card.size
	card.show_place("Кухня-гостиная в квартире на Садовой")
	await wait_process_frames(3)
	assert_eq(card.size.x, was.x)
	assert_gt(card.size.y, was.y)
	card.show_place("Комната")
	await wait_process_frames(3)
	assert_eq(card.size, was)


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
