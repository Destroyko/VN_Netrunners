extends GutTest
## Подсказки «Получено» и «Потеряно»: только для сюжетной выдачи, по очереди, одинаковые — с количеством
## (docs/gameplay/inventory.md, «Подсказки о вещах»).

const BOOK: String = "item_book_test_1"
const FLASH: String = "item_flash_backup"


func before_each() -> void:
	GameState.reset()
	ItemNotices.clear()


func after_each() -> void:
	ItemNotices.clear()


## Показ идёт по `_process`: шаг двигаем руками, чтобы не ждать.
func _step() -> void:
	ItemNotices._process(ItemNotices.STEP_SECONDS)


func test_story_gift_and_loss_are_shown_in_order() -> void:
	Effects.apply({"give_item": FLASH})
	Effects.apply({"take_item": FLASH})
	_step()
	assert_eq(ItemNotices.shown_texts(), PackedStringArray(["Получено: %s" % Inventory.name_of(FLASH)]), "по одной")
	_step()
	assert_eq(ItemNotices.shown_texts()[1], "Потеряно: %s" % Inventory.name_of(FLASH), "новая — ниже прежней")


## Новая строка сдвигает прежние вверх: низ стопки стоит на месте.
func test_new_line_moves_the_others_up() -> void:
	Effects.apply({"give_item": BOOK})
	Effects.apply({"give_item": FLASH})
	_step()
	await wait_process_frames(2)
	var one: Rect2 = ItemNotices.stack_rect()
	_step()
	await wait_process_frames(2)
	var two: Rect2 = ItemNotices.stack_rect()
	assert_almost_eq(two.end.y, one.end.y, 1.0)
	assert_lt(two.position.y, one.position.y)


func test_same_items_are_one_line_with_count() -> void:
	for i: int in 3:
		Effects.apply({"give_item": BOOK})
	_step()
	_step()
	assert_eq(ItemNotices.shown_texts(), PackedStringArray(["Получено: %s ×3" % Inventory.name_of(BOOK)]))


func test_moves_and_deliveries_are_silent() -> void:
	watch_signals(EventBus)
	var uid: String = Inventory.add(Inventory.HERO, BOOK)
	Inventory.move(uid, Inventory.STORAGE)
	Inventory.discard(uid)
	assert_signal_not_emitted(EventBus, "item_gained")
	assert_signal_not_emitted(EventBus, "item_lost")


func test_taking_what_is_not_there_is_silent() -> void:
	watch_signals(EventBus)
	assert_false(Inventory.take(FLASH))
	assert_signal_not_emitted(EventBus, "item_lost")


func test_load_clears_the_queue() -> void:
	Effects.apply({"give_item": FLASH})
	EventBus.game_loaded.emit("test")
	_step()
	assert_eq(ItemNotices.shown_texts().size(), 0)
