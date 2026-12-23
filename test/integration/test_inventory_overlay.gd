extends GutTest
## Окно инвентаря (`I`): слоты, действия с выбранным, переложить в открытый контейнер,
## выбросить с подтверждением, переименовать, вне игры его нет.

var holder: Control


func before_each() -> void:
	GameState.reset()
	Clock.reset_pauses()
	holder = Control.new()
	add_child_autofree(holder)
	PhoneOverlay.attach(holder)


func after_each() -> void:
	InventoryOverlay.close()
	PhoneOverlay.detach(holder)


func _press_i() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_I
	key.pressed = true
	InventoryOverlay._unhandled_input(key)


func test_i_opens_and_shows_slots() -> void:
	Inventory.add(Inventory.HERO, "food_noodles")
	_press_i()
	assert_true(InventoryOverlay.is_open())
	assert_eq(InventoryOverlay.slot(Inventory.HERO, 0).text, Shop.title_of("food_noodles"))
	assert_true(InventoryOverlay.slot(Inventory.HERO, 1).disabled, "пустой слот")
	_press_i()
	assert_false(InventoryOverlay.is_open())


## Энергия работает и без механики голода — напиток пьётся всегда, еда ждёт ворот.
func test_coffee_is_drunk_without_the_hunger_gate() -> void:
	Needs.set_energy(50.0)
	Inventory.give("drink_coffee")
	Inventory.add(Inventory.HERO, "food_noodles")
	InventoryOverlay.open()
	InventoryOverlay.slot(Inventory.HERO, 1).emit_signal("pressed")
	assert_null(InventoryOverlay.detail("Eat"), "еда без голода не нужна")
	InventoryOverlay.slot(Inventory.HERO, 0).emit_signal("pressed")
	assert_eq((InventoryOverlay.detail("Eat").find_child("Title", true, false) as Label).text, "Выпить")
	InventoryOverlay.detail("Eat").emit_signal("pressed")
	assert_eq(Inventory.count("drink_coffee"), 0)
	assert_almost_eq(Needs.energy(), 55.0, 0.01)


func test_no_inventory_outside_the_game() -> void:
	PhoneOverlay.detach(holder)
	InventoryOverlay.open()
	assert_false(InventoryOverlay.is_open())


func test_eat_from_inventory() -> void:
	GameState.set_flag(Gates.HUNGER)
	Needs.set_satiety(10.0)
	var uid: String = Inventory.add(Inventory.HERO, "food_noodles")
	InventoryOverlay.open()
	InventoryOverlay.select(uid)
	InventoryOverlay.detail("Eat").emit_signal("pressed")
	assert_almost_eq(Needs.satiety(), 30.0, 0.5, "съел прямо из инвентаря")


func test_move_into_open_fridge() -> void:
	var uid: String = Inventory.add(Inventory.HERO, "food_noodles")
	InventoryOverlay.open(Inventory.FRIDGE)
	InventoryOverlay.select(uid)
	InventoryOverlay.detail("Move").emit_signal("pressed")
	assert_eq(Inventory.count("food_noodles", Inventory.FRIDGE), 1)
	assert_true(bool(InventoryOverlay._can_drop(Vector2.ZERO, {"inventory_uid": uid}, Inventory.HERO)), "обратно — перетаскиванием")


func test_discard_asks_first() -> void:
	Inventory.give("item_flash_backup")
	InventoryOverlay.open()
	InventoryOverlay.select(Inventory.first_uid("item_flash_backup"))
	InventoryOverlay.detail("Discard").emit_signal("pressed")
	assert_true(Inventory.has("item_flash_backup"), "сначала — вопрос")
	InventoryOverlay.detail("Yes").emit_signal("pressed")
	assert_false(Inventory.has("item_flash_backup"))


func test_rename_from_window() -> void:
	Inventory.give("item_flash_backup")
	var uid: String = Inventory.first_uid("item_flash_backup")
	InventoryOverlay.open()
	InventoryOverlay.select(uid)
	InventoryOverlay.detail("Rename").emit_signal("pressed")
	InventoryOverlay.rename_field().text_submitted.emit("резерв")
	assert_eq(InventoryOverlay.slot(Inventory.HERO, 0).text, "резерв")


func test_locked_cells_show_that_inventory_can_grow() -> void:
	InventoryOverlay.open()
	var grid: GridContainer = InventoryOverlay.slot(Inventory.HERO, 0).get_parent() as GridContainer
	assert_eq(grid.get_child_count(), Inventory.max_capacity(Inventory.HERO))
	assert_eq(grid.get_child_count() % grid.columns, 0, "сетка без рваного края")
	assert_eq(InventoryOverlay.slot(Inventory.HERO, 5).tooltip_text, "", "шестая открыта")
	assert_ne(InventoryOverlay.slot(Inventory.HERO, 6).tooltip_text, "", "седьмая закрыта")


func test_closing_the_item_menu_keeps_the_window() -> void:
	var uid: String = Inventory.add(Inventory.HERO, "food_noodles")
	InventoryOverlay.open()
	InventoryOverlay.select(uid)
	assert_not_null(InventoryOverlay.detail("Discard"))
	var esc := InputEventAction.new()
	esc.action = "ui_cancel"
	esc.pressed = true
	InventoryOverlay._input(esc)
	assert_null(InventoryOverlay.detail("Discard"), "меню вещи закрылось")
	assert_true(InventoryOverlay.is_open(), "окно осталось")
	assert_false(InventoryOverlay.slot(Inventory.HERO, 0).button_pressed)


func test_story_item_over_the_limit_is_visible() -> void:
	for i: int in Inventory.capacity(Inventory.HERO):
		Inventory.add(Inventory.HERO, "food_noodles")
	Inventory.give("item_flash_backup")
	InventoryOverlay.open()
	assert_eq(InventoryOverlay.slot(Inventory.HERO, 6).text, Inventory.name_of("item_flash_backup"))


func test_item_picture_fills_the_cell_and_glyph_is_the_fallback() -> void:
	var cell := ItemCell.new()
	add_child_autofree(cell)
	var glyph := cell.get_node("Glyph") as TextureRect
	cell.show_item({"kind": "item_flash_backup"}, false)
	assert_eq(glyph.texture, ItemCell.picture("item_usb_blue"), "рендер вместо значка")
	assert_eq(glyph.offset_left, roundf(ItemCell.SIDE * (1.0 - ItemCell.PICTURE_SHARE) * 0.5))
	cell.show_item({"kind": "food_noodles"}, false)
	assert_eq(glyph.texture, GameTheme.glyph("food", GameTheme.DEFAULT_ID), "картинки нет — значок")
	assert_eq(glyph.offset_left, roundf(ItemCell.SIDE * (1.0 - ItemCell.GLYPH_SHARE) * 0.5), "поля снова как у значка")


func test_every_named_picture_exists() -> void:
	for kind: String in Inventory.definitions().keys() + Shop.all_food().keys():
		var id: String = Inventory.picture_of(kind)
		if not id.is_empty():
			assert_not_null(ItemCell.picture(id), "%s: нет картинки %s" % [kind, id])


func test_every_item_has_an_icon() -> void:
	for kind: String in Inventory.definitions().keys() + Shop.all_food().keys():
		assert_not_null(GameTheme.glyph(Inventory.icon_of(kind), GameTheme.DEFAULT_ID), kind)
