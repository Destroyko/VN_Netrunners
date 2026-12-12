extends GutTest
## Книги (docs/gameplay/skills.md, «Книги»): прогресс чтения, тома по порядку, статус.

const VOL1: String = "item_book_test_1"
const VOL2: String = "item_book_test_2"


func before_each() -> void:
	GameState.reset()


func test_progress_grows_and_finishes() -> void:
	assert_eq(Books.status(VOL1)["tone"], "bad", "не прочитано")
	assert_eq(Books.read(VOL1, 60), 60)
	assert_almost_eq(Books.progress(VOL1), 60.0 / Books.total_minutes(VOL1), 0.001)
	assert_eq(Books.status(VOL1)["tone"], "warn")
	watch_signals(EventBus)
	Books.read(VOL1, 10000)
	assert_true(Books.is_read(VOL1))
	assert_eq(Books.read_minutes(VOL1), Books.total_minutes(VOL1), "лишнее не засчитано")
	assert_signal_emitted_with_parameters(EventBus, "book_finished", [VOL1])
	assert_eq(Books.status(VOL1)["text"], "прочитано")


func test_volumes_go_in_order() -> void:
	assert_false(Books.can_read(VOL2), "второй том — после первого")
	assert_eq(Books.read(VOL2, 30), 0)
	Books.read(VOL1, Books.total_minutes(VOL1))
	assert_true(Books.can_read(VOL2))


func test_books_at_hand_come_from_inventory_and_shelf() -> void:
	assert_true(Books.at_hand().is_empty())
	Inventory.add(Inventory.STORAGE, VOL2)
	Inventory.add(Inventory.HERO, VOL1)
	assert_eq(Books.at_hand(), PackedStringArray([VOL1, VOL2]), "по томам")


func test_book_about_tells_the_status() -> void:
	assert_string_contains(Inventory.about(VOL1), "Не прочитано")
