extends GutTest
## Экран чтения (docs/gameplay/skills.md, «Экран чтения»): часы идут быстро, видно время и
## прогресс, «Остановить» и события прерывают.

const VOL1: String = "item_book_test_1"
const VOL2: String = "item_book_test_2"

var overlay: ReadingOverlay


func before_each() -> void:
	GameState.reset()
	Clock.set_time(1, 12 * 60)
	Inventory.add(Inventory.HERO, VOL1)
	Inventory.add(Inventory.STORAGE, VOL2)
	overlay = ReadingOverlay.new()
	add_child_autofree(overlay)


func after_each() -> void:
	Clock.resume(ReadingOverlay.PAUSE_REASON)


## Секунды на игровой час из баланса.
func _hour() -> float:
	return float((DataLoader.balance().get("books", {}) as Dictionary).get("real_seconds_per_hour", 2.0))


func test_picker_lists_books_with_order() -> void:
	assert_false(overlay.book_button(VOL1).disabled)
	assert_true(overlay.book_button(VOL2).disabled, "второй том закрыт")


func test_reading_shows_time_and_progress_and_moves_the_clock() -> void:
	overlay.choose(VOL1)
	overlay.start(VOL1, 3 * 60)
	assert_true(overlay.is_reading())
	assert_true(Clock.is_paused_by(ReadingOverlay.PAUSE_REASON), "обычный ход часов ждёт")
	overlay.tick(_hour() + 0.001)
	assert_eq(GameState.minute, 13 * 60, "за пару секунд прошёл час")
	assert_string_contains(overlay.time_text(), "13:00")
	assert_eq(Books.read_minutes(VOL1), 60)
	assert_string_contains(overlay.percent_text(), "%d %%" % int(Books.progress(VOL1) * 100.0))


func test_stops_at_the_chosen_limit() -> void:
	watch_signals(overlay)
	overlay.start(VOL1, 60)
	overlay.tick(_hour() * 3)
	assert_signal_emitted(overlay, "finished")
	assert_eq(Books.read_minutes(VOL1), 60)
	assert_eq(GameState.minute, 13 * 60)
	assert_false(Clock.is_paused_by(ReadingOverlay.PAUSE_REASON))


func test_stop_button_ends_reading() -> void:
	overlay.start(VOL1, 5 * 60)
	overlay.tick(_hour() / 2.0)
	(overlay.find_child("Stop", true, false) as Button).pressed.emit()
	assert_false(overlay.is_reading())
	assert_lt(Books.read_minutes(VOL1), 60)


func test_finishing_the_book_ends_reading() -> void:
	overlay.start(VOL1, 12 * 60)
	overlay.tick(_hour() * 12)
	assert_true(Books.is_read(VOL1))
	assert_eq(Books.read_minutes(VOL1), Books.total_minutes(VOL1))
	assert_eq(GameState.minute, 12 * 60 + Books.total_minutes(VOL1), "часы встали вместе с книгой")


func test_message_interrupts_reading() -> void:
	overlay.start(VOL1, 5 * 60)
	overlay.tick(_hour() / 4.0)
	EventBus.message_received.emit("uid", "msg")
	assert_false(overlay.is_reading())


func test_bed_offers_reading_and_opens_the_screen() -> void:
	Locations.enter("loc_room")
	var room: Node = (load(Screens.ROOM) as PackedScene).instantiate()
	add_child_autofree(room)
	room.call("click", "bed")
	var read: Button = PhoneOverlay.find_child("Read", true, false) as Button
	assert_not_null(read)
	assert_true(read.visible, "у кровати — «Почитать книгу»")
	read.pressed.emit()
	assert_not_null(room.get_node_or_null("ReadingOverlay"), "сцена открыла экран чтения")
	PhoneOverlay.close()
