extends GutTest
## Рабочий стол: окна, панель задач, шкала заметности (docs/tech/desktop-layout.md).
## Правила окон проверяем отдельно (WindowRules), сцену — собирая её headless.

var desktop: Desktop


func before_all() -> void:
	# Анимации окон мгновенные: проверки не зависят от времени Tween.
	DesktopWindow.animate = false


func after_all() -> void:
	DesktopWindow.animate = true


## Мысль героя — открытый разговор: он не должен достаться следующему тесту.
func after_each() -> void:
	DialogueManager.clear()


func before_each() -> void:
	GameState.reset()
	var scene: PackedScene = load(Screens.DESKTOP) as PackedScene
	desktop = scene.instantiate() as Desktop
	add_child_autofree(desktop)
	await wait_frames(2)


# --- Правила окон --------------------------------------------------------------

func test_window_cannot_leave_the_screen_entirely() -> void:
	var area := Vector2(1280, 720)
	var size := Vector2(400, 300)
	var far: Vector2 = WindowRules.clamp_position(Vector2(5000, 5000), size, area)
	assert_lt(far.x, area.x, "за правым краем остаётся полоска заголовка")
	assert_lt(far.y, area.y)
	var lost: Vector2 = WindowRules.clamp_position(Vector2(-5000, -5000), size, area)
	assert_gt(lost.x + size.x, 0.0, "за левым краем тоже можно ухватить")
	assert_eq(lost.y, 0.0, "выше верхнего края не уходит")


func test_resize_respects_minimum_and_area() -> void:
	var area := Vector2(800, 600)
	var minimum := Vector2(300, 200)
	assert_eq(WindowRules.clamp_size(Vector2(10, 10), minimum, Vector2.ZERO, area), minimum)
	assert_eq(WindowRules.clamp_size(Vector2(5000, 5000), minimum, Vector2(100, 100), area), Vector2(700, 500))


func test_new_windows_cascade() -> void:
	var area := Vector2(1280, 720)
	var first: Vector2 = WindowRules.cascade(0, Vector2(400, 300), area)
	var second: Vector2 = WindowRules.cascade(1, Vector2(400, 300), area)
	assert_ne(first, second)


# --- Стол ----------------------------------------------------------------------

func test_every_ready_app_has_an_icon() -> void:
	# Программы хакерской ОС встают на стол вместе с ней.
	GameState.set_var("pc.os", "hacker")
	for gate: String in [Gates.NEWS, Gates.SHOP, Gates.NOTES, "gate.pressure"]:
		GameState.set_flag(gate)
	for app: Dictionary in Desktop.APPS:
		if bool(app.get("stub", false)):
			continue
		assert_not_null(desktop.find_child("Icon_" + str(app["id"]), true, false), str(app["id"]))


func test_net_map_belongs_to_the_hacker_os() -> void:
	assert_null(desktop.find_child("Icon_map", true, false))
	assert_null(desktop.open_app("map"), "на обычной ОС карты нет совсем")
	GameState.set_var("pc.os", "hacker")
	assert_not_null(desktop.open_app("map"))


func test_group_site_is_hidden_until_the_gate_opens() -> void:
	assert_null(desktop.find_child("Icon_group", true, false))
	assert_null(desktop.open_app("group"), "закрытое приложение не открывается")


func test_opening_an_app_makes_one_focused_window() -> void:
	var window: DesktopWindow = desktop.open_app("files")
	assert_not_null(window)
	assert_true(window.is_focused)
	assert_eq(desktop.open_windows().size(), 1)


func test_second_launch_raises_the_same_window() -> void:
	var first: DesktopWindow = desktop.open_app("files")
	desktop.open_app("mail")
	var again: DesktopWindow = desktop.open_app("files")
	assert_eq(again, first, "одно окно на приложение")
	assert_eq(desktop.open_windows().size(), 2)
	assert_true(first.is_focused)


func test_focus_moves_between_windows() -> void:
	var files: DesktopWindow = desktop.open_app("files")
	var mail: DesktopWindow = desktop.open_app("mail")
	assert_true(mail.is_focused)
	assert_false(files.is_focused)
	desktop.focus(files)
	assert_true(files.is_focused)
	assert_false(mail.is_focused)


func test_minimized_window_comes_back_from_the_icon() -> void:
	var window: DesktopWindow = desktop.open_app("files")
	window.minimize()
	assert_false(window.visible)
	desktop.open_app("files")
	assert_true(window.visible)
	assert_false(window.is_minimized)


func test_closing_a_window_forgets_it_and_keeps_its_geometry() -> void:
	var window: DesktopWindow = desktop.open_app("files")
	window.position = Vector2(300, 200)
	window.close()
	await wait_frames(2)
	assert_null(desktop.window_of("files"))
	var again: DesktopWindow = desktop.open_app("files")
	assert_eq(again.position, Vector2(300, 200), "положение запомнилось")


func test_maximize_and_restore() -> void:
	var window: DesktopWindow = desktop.open_app("files")
	var before: Rect2 = Rect2(window.position, window.size)
	window.toggle_maximize()
	assert_true(window.is_maximized)
	assert_eq(window.position, Vector2.ZERO)
	window.toggle_maximize()
	assert_eq(Rect2(window.position, window.size), before)


# --- Панель задач ---------------------------------------------------------------

func test_taskbar_has_a_button_per_open_window() -> void:
	desktop.open_app("files")
	var found: Taskbar = null
	for child: Node in desktop.find_children("*", "Taskbar", true, false):
		found = child as Taskbar
	assert_not_null(found)
	assert_true(found.has_window_button("files"))


func test_taskbar_strip_shows_window_state() -> void:
	var mail: DesktopWindow = desktop.open_app("mail")
	var button: TaskButton = desktop.find_child("Task_mail", true, false) as TaskButton
	assert_eq(button.state, TaskButton.State.FOCUSED, "окно в фокусе — яркая полоска")
	assert_eq(button.strip_color, button.focused_color)
	desktop.open_app("bank")
	assert_eq(button.state, TaskButton.State.OPEN, "открыто без фокуса — серая")
	mail.minimize()
	assert_eq(button.state, TaskButton.State.MINIMIZED)
	assert_lt(button.strip_color.a, 0.5, "свёрнуто — едва заметная")


func test_heat_bar_appears_with_the_pressure_gate() -> void:
	var box: Control = desktop.find_child("HeatBox", true, false) as Control
	assert_false(box.visible, "давления ещё нет — шкалы нет вместе со значком")
	GameState.set_flag(Programs.GATE_PRESSURE)
	assert_true(box.visible)
	GameState.set_flag(Programs.GATE_PRESSURE, false)
	assert_false(box.visible)


func test_heat_bar_colors_follow_stages() -> void:
	assert_eq(HeatBar.color_of_cell(0), HeatBar.color_of_cell(1), "этап = два деления")
	assert_ne(HeatBar.color_of_cell(1), HeatBar.color_of_cell(2))
	assert_eq(HeatBar.color_of_cell(9), HeatBar.STAGE_COLORS[4])


# --- Самочувствие и мысли героя (gameplay/needs.md) -------------------------------------

func test_phone_is_hidden_at_the_pc_and_needs_live_on_the_taskbar() -> void:
	assert_false(PhoneOverlay.frame.visible, "за ПК телефона на экране нет")
	assert_false(PhoneOverlay.is_available(), "достать нельзя: Q и J ничего не делают")
	assert_true(PhoneOverlay.in_game(), "игра при этом идёт: инвентарь и сцена держатся")
	var bar: ProgressBar = desktop.find_child("Energy", true, false) as ProgressBar
	assert_not_null(bar, "энергия — шкалой в панели задач")
	assert_eq(bar.value, 80.0)
	desktop.hide_pc()
	assert_false(PhoneOverlay.in_game(), "отошёл от ПК — стол игру отдал")


func test_tracker_and_tasks_on_the_pc() -> void:
	Clock.set_time(1, 9 * 60)
	Effects.apply({"unlock_quest": "side_first_job"})
	Clock.advance(45)  # сначала отказы, потом письмо о работе
	var tracker: QuestTracker = desktop.find_child("QuestTracker", true, false) as QuestTracker
	assert_not_null(tracker, "строка цели в углу стола")
	assert_eq(tracker.title_text(), Planner.title_of("side_first_job"))
	assert_eq(tracker.goal_text(), "Проверить почту", "только текущая цель")
	for e: Dictionary in Mailbox.inbox():
		Mailbox.mark_read(str(e["uid"]))
	assert_ne(tracker.goal_text(), "Проверить почту", "прочитал — следующая цель")
	tracker.open_requested.emit()
	var window: DesktopWindow = desktop.window_of("tasks")
	assert_not_null(window, "клик по строке — «Задачи» на ПК")
	var layer: Node = tracker.get_parent()
	assert_eq(layer.get_parent(), window.get_parent().get_parent(), "строка и слой окон — в одной области стола")
	assert_lt(layer.get_index(), window.get_parent().get_index(), "строка цели под окнами")


func test_messages_app_on_the_pc() -> void:
	var window: DesktopWindow = desktop.open_app("messenger")
	assert_not_null(window, "«Сообщения» на ПК — настоящее приложение")
	assert_not_null(window.find_child("MessagesApp", true, false))


func test_hero_thought_opens_a_dialogue_on_the_pc() -> void:
	DialogueManager.clear()
	EventBus.need_warned.emit(Needs.EVENT_ENERGY_LOW)
	assert_string_contains(_thought(), "отдыхать")
	assert_true(Clock.is_paused())
	DialogueManager.advance()
	assert_false(DialogueManager.is_active())


## Мысль забирает ввод; дочитал — курсор снова там, где игрок печатал.
func test_typing_goes_on_after_a_thought() -> void:
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.focus_entry()
	EventBus.hero_thought.emit("раз")
	assert_false(view.entry().has_focus())
	DialogueManager.advance()
	await wait_process_frames(2)
	assert_true(view.entry().has_focus())


func _thought() -> String:
	return str(DialogueManager.current.snapshot().get("thought", "")) if DialogueManager.is_active() else ""


func test_goal_line_keeps_game_style_on_any_os() -> void:
	for theme_id: String in ["standard", "hacker"]:
		GameState.set_var(GameTheme.VAR_PC_THEME, theme_id)
		var desk: Desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
		add_child_autofree(desk)
		for type: String in ["QuestTracker"]:
			var plate: PanelContainer = desk.find_child(type, true, false) as PanelContainer
			var box: StyleBoxFlat = plate.get_theme_stylebox("panel") as StyleBoxFlat
			assert_eq(Color(box.bg_color, 1.0), DialogueSkin.color("panel"), "%s, тема %s" % [type, theme_id])
			assert_gt(box.corner_radius_top_left, 1, "плашка срезана")


# --- Банк (gameplay/economy.md) ---------------------------------------------------

func test_bank_shows_bill_and_pays_it() -> void:
	GameState.set_money(300)
	Economy.issue(Economy.KIND_RENT, "Аренда квартиры", 200)
	var window: DesktopWindow = desktop.open_app("bank")
	var bank: BankApp = window.find_child("BankApp", true, false) as BankApp
	assert_string_contains((bank.find_child("Balance", true, false) as Label).text, "300")
	var history: ItemList = bank.find_child("History", true, false) as ItemList
	assert_false(history.visible, "операций нет — рамки нет")
	var pay: Button = bank.find_child("Pay", true, false) as Button
	assert_false(pay.disabled)
	pay.emit_signal("pressed")
	assert_eq(GameState.money, 100)
	assert_null(bank.find_child("Pay", true, false), "оплаченный счёт ушёл из списка")
	assert_eq(history.item_count, 1)
	assert_true(history.visible)


func test_bank_pay_button_disabled_without_money() -> void:
	GameState.set_money(50)
	Economy.issue(Economy.KIND_RENT, "Аренда квартиры", 200)
	var window: DesktopWindow = desktop.open_app("bank")
	var pay: Button = window.find_child("Pay", true, false) as Button
	assert_true(pay.disabled)


# --- Магазин (gameplay/needs.md) --------------------------------------------------

func test_shop_orders_and_eats() -> void:
	GameState.set_flag(Gates.SHOP)
	GameState.set_flag(Gates.HUNGER)
	GameState.set_money(100)
	var window: DesktopWindow = desktop.open_app("shop")
	var shop: ShopApp = window.find_child("ShopApp", true, false) as ShopApp
	var order: Button = shop.find_child("Item_food_sandwich", true, false).find_child("Action", true, false) as Button
	order.emit_signal("pressed")
	assert_eq(GameState.money, 91)
	Clock.advance(40)
	assert_eq(Inventory.count("food_sandwich", Inventory.HERO), 1, "приехало — в инвентаре")
	assert_null(shop.find_child("Pantry", true, false), "есть в магазине больше нельзя")


# --- Почта ------------------------------------------------------------------------

func test_mail_app_reads_saves_and_replies() -> void:
	Mailbox.deliver("mail_test_order")
	var icon: Button = desktop.find_child("Icon_mail", true, false) as Button
	assert_eq(icon.text, "Почта (1)", "непрочитанное — на иконке")
	var window: DesktopWindow = desktop.open_app("mail")
	var mail: MailApp = window.find_child("MailApp", true, false) as MailApp
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	assert_eq(icon.text, "Почта")
	assert_string_contains((mail.find_child("Body", true, false) as Label).text, "пробное")
	(mail.find_child("Save_0", true, false) as Button).emit_signal("pressed")
	assert_true(Filesystem.for_node(Network.HOME_ID).has_file("/home/mail/instrukciya.txt"))
	(mail.find_child("Reply_accept", true, false) as Button).emit_signal("pressed")
	assert_true(GameState.has_flag("world.test_mail_accepted"))
	assert_null(mail.find_child("Reply_decline", true, false), "после ответа кнопок нет")


func test_long_letter_wraps_and_scrolls() -> void:
	Mailbox.deliver("mail_test_long")
	var window: DesktopWindow = desktop.open_app("mail")
	var mail: MailApp = window.find_child("MailApp", true, false) as MailApp
	var before: float = window.size.x
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	await wait_process_frames(2)
	assert_lte(window.get_combined_minimum_size().x, before, "длинное письмо не раздувает окно")
	assert_lte(mail.size.x, window.size.x, "почта помещается в окно")
	var body: Label = mail.find_child("Body", true, false) as Label
	assert_true(body.get_parent().get_parent() is ScrollContainer, "тело письма прокручивается")


func test_letter_of_active_task_has_disabled_delete() -> void:
	GameState.set_quest_stage("side_job_1", "s1")
	Mailbox.deliver("mail_job_1")
	Mailbox.deliver("mail_test_long")
	var window: DesktopWindow = desktop.open_app("mail")
	var mail: MailApp = window.find_child("MailApp", true, false) as MailApp
	var delete: Button = mail.find_child("Delete", true, false) as Button
	mail.open(str(Mailbox.inbox()[1]["uid"]))
	assert_true(delete.disabled, "письмо идущей задачи удалить нельзя")
	assert_string_contains(delete.tooltip_text, "Нельзя удалить")
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	assert_false(delete.disabled)
	assert_true(mail.delete_open())
	assert_eq(Mailbox.inbox().size(), 1)


func test_sent_folder_lists_sent_letters() -> void:
	Mailbox.learn_contact("boss@corp.local")
	Mailbox.send("boss@corp.local", "Отчёт", "Готово")
	var window: DesktopWindow = desktop.open_app("mail")
	var mail: MailApp = window.find_child("MailApp", true, false) as MailApp
	mail.show_folder(MailApp.FOLDER_SENT)
	assert_eq(mail.find_child("Letters", true, false).get_child_count(), 1)


func test_mail_compose_sends_to_known_address() -> void:
	Mailbox.deliver("mail_test_order")
	var path: String = Mailbox.save_attachment(str(Mailbox.inbox()[0]["uid"]), 0)
	var window: DesktopWindow = desktop.open_app("mail")
	var mail: MailApp = window.find_child("MailApp", true, false) as MailApp
	var compose: MailCompose = mail.show_compose()
	assert_eq((compose.find_child("To", true, false) as OptionButton).item_count, 1, "только известные адреса")
	compose.pick("dispatch@example.local")
	var zone: AttachZone = compose.find_child("AttachZone", true, false) as AttachZone
	assert_true(zone.is_visible_in_tree())
	assert_false(compose.picker().visible, "своего списка файлов в письме нет")
	assert_false((compose.find_child("Attach", true, false) as Button).is_visible_in_tree())
	var data: Dictionary = {"remote_file": path, "node": Network.HOME_ID}
	assert_true(zone._can_drop_data(Vector2.ZERO, data))
	assert_true(zone.is_hot, "поле подсвечено")
	zone._drop_data(Vector2.ZERO, data)
	assert_false(zone.is_hot)
	assert_eq(compose.attached(), PackedStringArray([path]))
	(zone.find_child("Remove", true, false) as Button).pressed.emit()
	assert_eq(compose.attached().size(), 0, "крестик убирает")
	FileBrowser.clipboard = data
	zone.take(FileBrowser.clipboard)
	zone.take(FileBrowser.clipboard)
	FileBrowser.clipboard = {}
	assert_eq(compose.attached().size(), 1, "тот же файл второй раз не прикрепляется")
	(compose.find_child("Send", true, false) as Button).emit_signal("pressed")
	assert_eq(Mailbox.sent().size(), 1)
	assert_true((Mailbox.sent()[0]["file_ids"] as Array).has("file_test_instruction"))


## Файл чужого ПК в письмо не ложится, поле говорит почему; «Файлы» встают рядом с почтой.
func test_attach_zone_wants_own_files_and_opens_files_beside() -> void:
	await _real_screen()
	Mailbox.deliver("mail_test_order")
	var window: DesktopWindow = desktop.open_app("mail")
	var compose: MailCompose = (window.find_child("MailApp", true, false) as MailApp).show_compose()
	var zone: AttachZone = compose.find_child("AttachZone", true, false) as AttachZone
	var alien: Dictionary = {"remote_file": "/home/x.txt", "node": "node_training_pc"}
	assert_false(zone._can_drop_data(Vector2.ZERO, alien))
	assert_false(zone.is_hot)
	assert_string_contains((zone.find_child("Hint", true, false) as Label).text, "скопируйте")
	zone.take(alien)
	assert_eq(compose.attached().size(), 0)
	zone.files_requested.emit()
	await wait_process_frames(2)
	var files: DesktopWindow = desktop.window_of("files")
	assert_true(files.is_focused)
	assert_false(files.get_global_rect().intersects(window.get_global_rect()), "рядом, а не поверх")
	assert_true(Rect2(Vector2.ZERO, desktop.windows_area()).encloses(Rect2(files.position, files.size)))


func test_save_notice_is_a_system_message() -> void:
	SaveSystem.dir = "user://test_saves_desktop"
	desktop.save_game()
	var notice: SystemNotice = desktop.find_child("SystemNotice", true, false) as SystemNotice
	assert_true(notice.visible)
	assert_eq(notice.text(), "Игра сохранена.", "сообщение системы, не мысль героя")
	assert_false(DialogueManager.is_active())
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR


func test_news_app_shows_feed_and_marks_read() -> void:
	GameState.set_flag(Gates.NEWS)
	News.publish("news_weather", 1)
	var icon: Button = desktop.find_child("Icon_news", true, false) as Button
	assert_eq(icon.text, "Новости (1)")
	var window: DesktopWindow = desktop.open_app("news")
	var app: NewsApp = window.find_child("NewsApp", true, false) as NewsApp
	app.open("news_weather")
	assert_eq(icon.text, "Новости")
	assert_string_contains((app.find_child("Body", true, false) as Label).text, "осадк")


# --- Отойти от ПК и вернуться (разработчик, 17.11.2026) ----------------------------

func test_hidden_pc_keeps_its_windows_and_is_silent() -> void:
	var window: DesktopWindow = desktop.open_app("terminal")
	desktop.terminal.execute("ls")
	var history_before: int = desktop.terminal.history().size()
	desktop.hide_pc()
	assert_false(desktop.at_pc(), "стол спрятан")
	assert_false(Desktop.pc_sound_on(), "звук ПК заглушён — снаружи не слышно")
	assert_eq(Desktop.kept(), desktop, "стол сохранён, не уничтожен")
	desktop.show_pc()
	assert_true(desktop.at_pc())
	assert_true(Desktop.pc_sound_on())
	assert_true(is_instance_valid(window) and window.is_inside_tree(), "окно терминала на месте")
	assert_eq(desktop.terminal.history().size(), history_before, "история команд на месте")
	assert_null(Desktop.kept(), "вернулись — спрятанного больше нет")


func test_hidden_pc_ignores_pass_out() -> void:
	desktop.hide_pc()
	EventBus.passed_out.emit()
	assert_null(desktop.find_child("PassOutCurtain", true, false), "занавес покажет комната, не спрятанный стол")
	desktop.show_pc()


func test_discard_kept_frees_old_pc() -> void:
	desktop.hide_pc()
	Desktop.discard_kept()
	assert_null(Desktop.kept())
	await wait_frames(1)
	assert_false(is_instance_valid(desktop), "новая игра — стол прошлой уничтожен")


func test_stub_apps_are_hidden() -> void:
	for app_id: String in ["work"]:
		assert_null(desktop.find_child("Icon_" + app_id, true, false), "пустого приложения на столе нет: " + app_id)
		assert_null(desktop.open_app(app_id))


## Письмо с выбором: отвечают кнопкой, полный текст ответа — в «Отправленных».
func test_choice_reply_goes_to_sent_in_full() -> void:
	Mailbox.deliver("mail_job_offer")
	var mail: MailApp = desktop.open_app("mail").find_child("MailApp", true, false) as MailApp
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	var free_answer: Button = mail.find_child("Answer", true, false) as Button
	assert_false(free_answer.visible, "сначала — выбор")
	(mail.find_child("Reply_accept", true, false) as Button).pressed.emit()
	assert_string_contains(str(Mailbox.sent()[-1]["body"]), "Могу начать прямо сегодня")
	assert_true(free_answer.visible)
	# Под письмом — ссылка на этот ответ.
	var link: LinkButton = mail.find_child("Answered", true, false) as LinkButton
	assert_true(link.visible)
	assert_eq(link.text, "Ответ отправлен")
	Mailbox.sent()[-1].erase("answers")
	link.pressed.emit()
	assert_string_contains((mail.find_child("Body", true, false) as Label).text, "Могу начать прямо сегодня", "и в сейве до этой правки")
	assert_true((mail.find_child("Folder_sent", true, false) as Button).button_pressed)
	assert_false(link.visible, "под самим ответом ссылки нет")
	# Удалил ответ — ссылаться не на что.
	mail.delete_open()
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	assert_false(link.visible)
	# Ответил своим письмом — ссылка тоже есть.
	mail.answer(str(Mailbox.inbox()[0]["uid"]))
	(mail.find_child("Send", true, false) as Button).pressed.emit()
	assert_true(link.visible)


## Ответ без текста в «Отправленные» не ложится — под письмом ничего не пишем.
func test_reply_without_text_leaves_no_link() -> void:
	Mailbox.deliver("mail_test_order")
	var mail: MailApp = desktop.open_app("mail").find_child("MailApp", true, false) as MailApp
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	(mail.find_child("Reply_accept", true, false) as Button).pressed.emit()
	assert_false((mail.find_child("Answered", true, false) as Control).visible)
	assert_eq((mail.find_child("Status", true, false) as Label).text, "")


## «Открыть» показывает текст вложения, на диск ничего не кладёт; окно одно на все вложения.
func test_attachment_opens_without_saving() -> void:
	Mailbox.deliver("mail_job_2")
	Mailbox.deliver("mail_job_1")
	var mail: MailApp = desktop.open_app("mail").find_child("MailApp", true, false) as MailApp
	mail.open(Mailbox.latest("mail_job_1")["uid"])
	assert_null(mail.find_child("Open_0", true, false), "программу в блокноте не открыть")
	(mail.find_child("Open_2", true, false) as Button).pressed.emit()
	var reader: DesktopWindow = desktop.window_of("reader")
	assert_eq(reader.title, "Блокнот - access.txt")
	assert_string_contains((reader.find_child("Text", true, false) as TextEdit).text, "harbor27")
	assert_false((reader.find_child("Text", true, false) as TextEdit).editable)
	assert_eq((reader.find_child("Path", true, false) as Label).text, "Вложение: Программа для отчётов")
	assert_false(Filesystem.for_node(Network.HOME_ID).has_file("/home/mail/access.txt"))
	mail.open(Mailbox.latest("mail_job_2")["uid"])
	(mail.find_child("Open_0", true, false) as Button).pressed.emit()
	assert_same(desktop.window_of("reader"), reader)
	assert_false((reader.find_child("Text", true, false) as TextEdit).text.contains("harbor27"))


## «сохранено: …» — ссылка на файл в его папке.
func test_saved_line_leads_to_the_file() -> void:
	Mailbox.deliver("mail_job_1")
	var mail: MailApp = desktop.open_app("mail").find_child("MailApp", true, false) as MailApp
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	var link: LinkButton = mail.find_child("Saved", true, false) as LinkButton
	assert_false(link.visible)
	(mail.find_child("Save_1", true, false) as Button).pressed.emit()
	assert_true(link.visible)
	assert_eq(link.text, "сохранено: /home/mail/readme.txt")
	link.pressed.emit()
	var files: HomeFiles = desktop.window_of("files").body.get_child(0) as HomeFiles
	assert_eq(files.browser.path, "/home/mail")
	assert_eq(files.browser.item_names()[files.browser.table().selected_index()], "readme.txt")


## «Письмо дочитано»: другое письмо, список, закрытое или свёрнутое окно, встал из-за ПК. Один раз на открытие.
func test_leaving_a_letter_is_an_event() -> void:
	watch_signals(EventBus)
	Mailbox.deliver("mail_job_4")
	Mailbox.deliver("mail_test_long")
	var window: DesktopWindow = desktop.open_app("mail")
	var mail: MailApp = window.find_child("MailApp", true, false) as MailApp
	mail.open(str(Mailbox.inbox()[1]["uid"]))
	assert_signal_emit_count(EventBus, "mail_closed", 0)
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	assert_signal_emitted_with_parameters(EventBus, "mail_closed", [str(Mailbox.inbox()[1]["uid"]), "mail_job_4"])
	desktop.hide_pc()
	await wait_process_frames(2)
	assert_signal_emit_count(EventBus, "mail_closed", 2, "встал из-за ПК")
	desktop.show_pc()
	window.close()
	assert_signal_emit_count(EventBus, "mail_closed", 2, "второй раз о том же письме не говорим")


## Мысль о письме не закрывает его: ждёт времени чтения или ухода; удалил письмо — тоже ушёл.
func test_thought_waits_until_the_letter_is_read() -> void:
	DialogueManager.clear()
	Mailbox.deliver("mail_job_1_done")
	var mail: MailApp = desktop.open_app("mail").find_child("MailApp", true, false) as MailApp
	mail.open(str(Mailbox.inbox()[0]["uid"]))
	mail._process(4.9)
	assert_eq(_thought(), "", "раньше пяти секунд — никогда")
	mail._process(60.0)
	assert_string_contains(_thought(), "Вчера сидел")


## Опоздавшая мысль не показывается: игрок уже занят другим. Голод и усталость не опаздывают.
func test_late_thought_is_dropped() -> void:
	DialogueManager.clear()
	var thoughts: HeroThoughts = desktop.find_child("HeroThoughts", true, false) as HeroThoughts
	thoughts.is_busy = func() -> bool: return true
	thoughts.set_physics_process(false)
	EventBus.hero_thought.emit("раз")
	EventBus.need_warned.emit(Needs.EVENT_HUNGRY)
	thoughts._process(HeroThoughts.STALE_SECONDS + 1.0)
	assert_eq(thoughts.waiting(), PackedStringArray([HeroThoughts.thought(Needs.EVENT_HUNGRY)]))
	EventBus.hero_thought.emit("два")
	thoughts._process(1.0)
	EventBus.hero_thought.emit("три")
	EventBus.node_disconnected.emit("node_training_pc")
	assert_false(thoughts.waiting().has("два"), "сменил компьютер")
	assert_true(thoughts.waiting().has("три"), "сказана этим же событием")


## Ушёл из почты в другое окно — письмо дочитал.
func test_switching_to_another_window_finishes_the_letter() -> void:
	watch_signals(EventBus)
	Mailbox.deliver("mail_job_4")
	(desktop.open_app("mail").find_child("MailApp", true, false) as MailApp).open(str(Mailbox.inbox()[0]["uid"]))
	desktop.open_app("terminal")
	assert_signal_emit_count(EventBus, "mail_closed", 1)


func test_thought_survives_a_letter_closed_at_once() -> void:
	for way: String in ["window", "delete", "leave"]:
		GameState.reset()
		DialogueManager.clear()
		Mailbox.deliver("mail_job_1_done")
		var window: DesktopWindow = desktop.open_app("mail")
		var mail: MailApp = window.find_child("MailApp", true, false) as MailApp
		mail.open(str(Mailbox.inbox()[0]["uid"]))
		match way:
			"window":
				window.close()
			"delete":
				assert_true(mail.delete_open())
			"leave":
				desktop._finish_reading()
		await wait_process_frames(2)
		assert_string_contains(_thought(), "Вчера сидел", way)


func test_file_is_finished_once_by_time_or_by_the_next_one() -> void:
	watch_signals(EventBus)
	var reading: FileReading = desktop.find_child("FileReading", true, false) as FileReading
	EventBus.file_read.emit("node_job2_pc", "/home/personal/todo.txt")
	reading._process(4.9)
	assert_signal_emit_count(EventBus, "file_closed", 0)
	reading._process(120.0)
	reading.finish()
	assert_signal_emit_count(EventBus, "file_closed", 1)
	EventBus.file_read.emit("node_job2_pc", "/home/personal/todo.txt")
	EventBus.file_read.emit("node_job2_pc", "/home/x.txt")
	assert_signal_emit_count(EventBus, "file_closed", 2)


func test_opened_bank_is_an_event() -> void:
	watch_signals(EventBus)
	var window: DesktopWindow = desktop.open_app("bank")
	assert_signal_emitted(EventBus, "bank_viewed")
	window.minimize()
	var before: int = get_signal_emit_count(EventBus, "bank_viewed")
	GameState.add_money(5)
	assert_signal_emit_count(EventBus, "bank_viewed", before, "свёрнутый банк игрок не видит")


## Несколько мыслей подряд показываются по очереди, повтор не копится.
func test_hero_thoughts_wait_for_each_other() -> void:
	DialogueManager.clear()
	for text: String in ["раз", "раз", "два"]:
		EventBus.hero_thought.emit(text)
	assert_eq(_thought(), "раз")
	DialogueManager.advance()
	assert_eq(_thought(), "два")
	DialogueManager.advance()
	assert_false(DialogueManager.is_active())


## Мысль не перебивает набор текста и программу консоли, а ждёт; ушёл из-за ПК — показывает комната.
func test_hero_thought_waits_while_the_player_is_busy() -> void:
	DialogueManager.clear()
	var thoughts: HeroThoughts = desktop.find_child("HeroThoughts", true, false) as HeroThoughts
	thoughts._typing_left = 0.2
	EventBus.hero_thought.emit("раз")
	assert_false(DialogueManager.is_active(), "печатает")
	await wait_seconds(0.4)
	assert_eq(_thought(), "раз")
	DialogueManager.advance()
	var busy: Array = [true]
	thoughts.is_busy = func() -> bool: return bool(busy[0])
	EventBus.hero_thought.emit("два")
	await wait_process_frames(3)
	assert_false(DialogueManager.is_active(), "идёт программа")
	busy[0] = false
	await wait_process_frames(3)
	assert_eq(_thought(), "два")
	DialogueManager.clear()


func test_answer_button_opens_filled_form() -> void:
	Mailbox.deliver("mail_job_1")
	var window: DesktopWindow = desktop.open_app("mail")
	var mail: MailApp = window.find_child("MailApp", true, false) as MailApp
	var uid: String = str(Mailbox.inbox()[0]["uid"])
	mail.open(uid)
	assert_true((mail.find_child("Answer", true, false) as Button).visible)
	var compose: MailCompose = mail.answer(uid)
	assert_eq((compose.find_child("Subject", true, false) as LineEdit).text, "Re: Программа для отчётов")
	(compose.find_child("Send", true, false) as Button).emit_signal("pressed")
	assert_eq(str(Mailbox.sent()[-1]["to"]), "maxmiller@pinegate.com")


func test_start_menu_has_only_pc_actions() -> void:
	assert_eq(Taskbar.MENU_ITEMS.keys(), ["terminal", "files", "reboot", "shut_down"], "сохранения и выхода из игры в «Пуске» нет")


# --- Файлы и рабочий стол (папка /home/desktop) ---------------------------------------

func test_desktop_is_a_folder_with_shortcuts() -> void:
	var on_desk: Dictionary = Desktop.shortcut_apps()
	assert_true(on_desk.has("terminal"), "ярлык терминала лежит в /home/desktop")
	assert_true(desktop.terminal.home_fs().is_system(str(on_desk["terminal"])), "ярлык удаляется только с вопросом")
	assert_not_null(desktop.find_child("Icon_terminal", true, false))


func test_hidden_app_gets_shortcut_when_gate_opens() -> void:
	assert_false(Desktop.shortcut_apps().has("news"), "новости за воротами — ярлыка нет")
	GameState.set_flag(Gates.NEWS)
	assert_true(Desktop.shortcut_apps().has("news"), "ворота открылись — ярлык появился")


func test_removed_shortcut_stays_removed() -> void:
	var path: String = str(Desktop.shortcut_apps()["mail"])
	var fs: Filesystem = desktop.terminal.home_fs()
	fs.erase_file(path)
	GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
	Desktop.ensure_shortcuts()
	assert_false(Desktop.shortcut_apps().has("mail"), "удалённый игроком ярлык сам не возвращается")


func test_file_on_desktop_gets_an_icon() -> void:
	var fs: Filesystem = desktop.terminal.home_fs()
	fs.put_file(Terminal.DESKTOP_DIR + "/zametka.txt", {"text": "x"})
	GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
	desktop._fill_icons()
	assert_not_null(desktop.find_child("File_zametka_txt", true, false))


func test_files_window_acts_on_own_pc() -> void:
	var fs: Filesystem = desktop.terminal.home_fs()
	fs.put_file(Terminal.DESKTOP_DIR + "/lishnee.txt", {"text": "x"})
	GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
	var window: DesktopWindow = desktop.open_app("files")
	var files: HomeFiles = window.body.get_child(0) as HomeFiles
	assert_eq(files.browser.path, Terminal.DESKTOP_DIR, "«Файлы» открываются на рабочем столе")
	files.run_local("rm %s/lishnee.txt" % Terminal.DESKTOP_DIR)
	assert_false(desktop.terminal.home_fs().has_file(Terminal.DESKTOP_DIR + "/lishnee.txt"))


func test_file_crumbs_open_the_clicked_folder() -> void:
	assert_eq(FileCrumbs.steps_of("/home/desktop"), ["/", "/home", "/home/desktop"] as Array[String])
	assert_eq(FileCrumbs.steps_of("/"), ["/"] as Array[String])
	var files: HomeFiles = desktop.open_app("files").body.get_child(0) as HomeFiles
	var cwd: String = desktop.terminal.cwd()
	assert_eq(files.browser.crumbs().part_button(2).text, "desktop")
	files.browser.crumbs().part_button(1).pressed.emit()
	assert_eq(files.browser.path, "/home")
	assert_true(files.browser.item_names().has("desktop/"), "список показывает выбранную папку")
	assert_eq(desktop.terminal.cwd(), cwd, "каталог консоли не меняется")
	files.browser.crumbs().part_button(0).pressed.emit()
	assert_eq(files.browser.path, "/")


func test_leave_button_is_on_the_taskbar() -> void:
	var leave: Button = desktop.find_child("Leave", true, false) as Button
	assert_not_null(leave, "заметная кнопка «Отойти от ПК» справа")
	var asked: Dictionary = {"n": 0}
	for child: Node in desktop.find_children("*", "Taskbar", true, false):
		(child as Taskbar).leave_requested.connect(func() -> void: asked["n"] += 1)
	leave.emit_signal("pressed")
	assert_gt(int(asked["n"]), 0)
	# Кнопка по-настоящему уходит со стола: сцена комнаты встаёт в корень дерева. Убрать её —
	# иначе она переживает тест и отвечает на вырубание в чужих тестах (ISS-020).
	await wait_frames(1)
	var room: Node = get_tree().current_scene
	if room != null and room.scene_file_path == Screens.ROOM:
		get_tree().current_scene = null
		room.free()



# --- Мессенджер на ПК и уведомления ---------------------------------------------------

func test_messenger_on_pc_has_two_columns() -> void:
	Messenger.deliver("msg_test")
	var window: DesktopWindow = desktop.open_app("messenger")
	var app: MessagesApp = window.body.get_child(0) as MessagesApp
	assert_true(app.is_wide(), "на ПК — два столбца")
	assert_string_contains(app.chat_button("roommate").text, "Ты дома", "под именем — начало сообщения")
	app.open_chat("roommate")
	assert_true(app.chat_button("roommate").visible, "чаты видны и при открытом чате")
	assert_not_null(app.reply_button(0))


func test_toast_when_messenger_is_closed() -> void:
	var toasts: MessageToasts = desktop.toasts()
	Messenger.deliver("msg_test")
	assert_eq(toasts.count(), 1, "мессенджер закрыт — всплыло уведомление")
	toasts.click(0)
	var window: DesktopWindow = desktop.window_of("messenger")
	assert_not_null(window, "клик открыл мессенджер")
	assert_eq((window.body.get_child(0) as MessagesApp).current_chat(), "roommate", "на этом чате")
	assert_eq(toasts.count(), 0, "открыл мессенджер — уведомления убраны")
	assert_eq(Messenger.unread_count(), 0, "чат прочитан")


## Облачко выше любого окна, и открытого после него тоже.
func test_toast_lies_above_windows() -> void:
	Messenger.deliver("msg_job6_warn")
	desktop.open_app("mail").toggle_maximize()
	var toasts: MessageToasts = desktop.toasts()
	assert_gt(toasts.get_index(), desktop.window_of("mail").get_parent().get_index())
	assert_eq(toasts.get_parent(), desktop.window_of("mail").get_parent().get_parent())


## Несколько сообщений подряд: видно до трёх, новое снизу, уходит верхнее (разработчик, 25.12.2026).
func test_messages_pile_up_to_three() -> void:
	var toasts: MessageToasts = desktop.toasts()
	var texts := func() -> Array:
		return toasts.get_children().map(func(one: Node) -> String: return (one.find_child("Text", true, false) as Label).text)
	for i: int in 3:
		toasts.on_system("Готово", "файл %d" % i)
	assert_eq(texts.call(), ["файл 0", "файл 1", "файл 2"])
	toasts.on_system("Готово", "файл 3")
	toasts.on_system("Готово", "файл 4")
	assert_eq(toasts.count(), 3, "четвёртое ждёт")
	toasts._process(MessageToasts.NEXT_SECONDS - 0.1)
	assert_eq(texts.call(), ["файл 0", "файл 1", "файл 2"], "верхнее ещё читают")
	toasts._process(0.2)
	assert_eq(texts.call(), ["файл 1", "файл 2", "файл 3"])
	toasts._process(0.2)
	assert_eq(toasts.count(), 3)
	assert_eq(texts.call()[0], "файл 1", "следующее не уходит следом сразу")
	toasts.click(1)
	assert_eq(texts.call(), ["файл 1", "файл 3", "файл 4"], "клик убрал своё")
	for i: int in 3:
		toasts._process(MessageToasts.SECONDS)
		assert_eq(toasts.count(), 2 - i, "дальше уходят по одному")


func test_finished_decryption_shows_a_toast_and_console_lines() -> void:
	# Фоновая расшифровка закончилась (решено 01.12.2026): уведомление и строки итога в консоли.
	var home: Filesystem = Filesystem.for_node(Network.HOME_ID)
	home.put_file("/home/downloads/l.enc", {"encrypted": true, "size_kb": 10,
		"decrypted": {"name": "l.txt", "text": "x"}})
	desktop.open_app("terminal")
	BackgroundTasks.start_decrypt("/home/downloads/l.enc")
	Clock.advance(BackgroundTasks.decrypt_minutes(10))
	assert_eq(desktop.toasts().count(), 1, "всплыло уведомление")
	var view: TerminalView = desktop.window_of("terminal").body.get_child(0) as TerminalView
	assert_string_contains(view.output_text(), "расшифровано: l.enc → l.txt")
	await wait_frames(1)
	await wait_frames(1)
	desktop.toasts().click(0)
	await wait_frames(1)
	assert_eq(desktop.toasts().count(), 0, "клик убрал уведомление")


func test_no_toast_while_reading() -> void:
	desktop.open_app("messenger")
	Messenger.deliver("msg_test")
	assert_eq(desktop.toasts().count(), 0, "окно в фокусе — уведомлять незачем")


func test_edit_opens_a_notepad_and_saves() -> void:
	var fs: Filesystem = desktop.terminal.home_fs()
	fs.put_file("/home/zametka.txt", {"text": "старое"})
	GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("edit /home/zametka.txt")
	var window: DesktopWindow = desktop.window_of("editor")
	assert_not_null(window, "открылся «Блокнот»")
	var editor: FileEditor = window.body.get_child(0) as FileEditor
	editor.set_text("новое")
	(editor.find_child("Save", true, false) as Button).emit_signal("pressed")
	assert_eq(str(desktop.terminal.home_fs().file_data("/home/zametka.txt")["text"]), "новое")


func test_files_window_opens_a_text_file_in_the_notepad() -> void:
	var fs: Filesystem = desktop.terminal.home_fs()
	fs.put_file(Terminal.DESKTOP_DIR + "/plan.txt", {"text": "план"})
	GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
	var files: HomeFiles = desktop.open_app("files").body.get_child(0) as HomeFiles
	files.browser.open_item(files.browser.item_names().find("plan.txt"))
	var window: DesktopWindow = desktop.window_of("editor")
	assert_not_null(window, "файл открылся в «Блокноте»")
	assert_eq(str(desktop.terminal.editing().get("path", "")), Terminal.DESKTOP_DIR + "/plan.txt")
	window.close()
	assert_true(desktop.terminal.editing().is_empty(), "закрыл «Блокнот» — файл свободен")


func test_notepad_is_one_new_file_replaces_the_old() -> void:
	var fs: Filesystem = desktop.terminal.home_fs()
	fs.put_file("/home/a.txt", {"text": "a"})
	fs.put_file("/home/b.txt", {"text": "b"})
	GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("edit /home/a.txt")
	var first: DesktopWindow = desktop.window_of("editor")
	(first.body.get_child(0) as FileEditor).set_text("несохранённое")
	view.submit("edit /home/b.txt")
	await wait_frames(1)
	assert_false(is_instance_valid(first), "прошлый «Блокнот» закрыт")
	assert_eq(str(desktop.terminal.editing().get("path", "")), "/home/b.txt")
	assert_eq(str(desktop.terminal.home_fs().file_data("/home/a.txt")["text"]), "a", "несохранённое пропало")


func test_files_window_asks_before_deleting() -> void:
	var fs: Filesystem = desktop.terminal.home_fs()
	fs.put_file(Terminal.DESKTOP_DIR + "/lishnee.txt", {"text": "x"})
	GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
	var files: HomeFiles = desktop.open_app("files").body.get_child(0) as HomeFiles
	files.browser.act(files.browser.item_names().find("lishnee.txt"), FileBrowser.MENU_DELETE)
	var dialog: DesktopDialog = desktop.find_child("DesktopDialog", true, false) as DesktopDialog
	assert_not_null(dialog, "окно спрашивает само")
	assert_eq(dialog.text(), "Вы действительно хотите удалить файл lishnee.txt?")
	assert_true(desktop.terminal.home_fs().has_file(Terminal.DESKTOP_DIR + "/lishnee.txt"), "до ответа не удалён")
	(dialog.find_child("Yes", true, false) as Button).pressed.emit()
	assert_false(desktop.terminal.home_fs().has_file(Terminal.DESKTOP_DIR + "/lishnee.txt"))


func test_files_window_names_a_system_file_and_deletes_it_on_one_yes() -> void:
	var files: HomeFiles = desktop.open_app("files").body.get_child(0) as HomeFiles
	files.open_path("/sys")
	files.browser.act(files.browser.item_names().find("net.sys"), FileBrowser.MENU_DELETE)
	var dialog: DesktopDialog = desktop.find_child("DesktopDialog", true, false) as DesktopDialog
	assert_eq(dialog.text(), "Вы действительно хотите удалить системный файл net.sys?")
	(dialog.find_child("Yes", true, false) as Button).pressed.emit()
	assert_false(desktop.terminal.home_fs().has_file("/sys/net.sys"), "второго вопроса нет")
	assert_false(desktop.terminal.has_question(), "консоль ни о чём не спрашивает")


## Баг разработчика 25.11.2026: после первой команды строка ввода прыгала вниз — пустая строка в
## конце заставки не занимала места, пока за ней не появлялась следующая.
func test_prompt_does_not_jump_after_the_first_command() -> void:
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	await wait_frames(3)
	var line: Control = view.find_child("Line", true, false) as Control
	var banner_lines: int = desktop.terminal.banner().size()
	var row: float = line.position.y / banner_lines
	view.submit("pwd")
	await wait_frames(3)
	assert_almost_eq(line.position.y, row * (banner_lines + 2), 1.0, "эхо команды встало на место строки ввода, ответ — ниже")


# --- Виджеты взлома рядом с консолью (шаг 7, часть 6) -----------------------------------

func test_connect_opens_no_map_on_the_normal_os() -> void:
	# ПК: рядом с консолью встаёт экран входа, окна друг друга не закрывают. Сервер: новых окон нет.
	Effects.apply({"reveal_node": {"node": "node_training_pc", "open": ["svc_login"], "user": "dana", "password": "harbor27"}})
	Effects.apply({"reveal_node": {"node": "node_job3_server", "open": ["svc_login"], "user": "backup", "password": "maple614"}})
	var console: DesktopWindow = desktop.open_app("terminal")
	var view: TerminalView = console.body.get_child(0) as TerminalView
	view.submit("connect 10.0.0.7")
	await wait_frames(2)
	assert_null(desktop.window_of("map"))
	var remote: DesktopWindow = desktop.window_of("remote")
	assert_true(remote.is_focused)
	assert_gte(remote.position.x, console.position.x + console.size.x, "трансляция правее консоли")
	view.submit("dc")
	view.submit("connect 203.0.113.31")
	await wait_frames(2)
	assert_null(desktop.window_of("map"))
	assert_null(desktop.window_of("remote"))


func test_connect_opens_the_map_beside_the_console() -> void:
	GameState.set_var("pc.os", "hacker")
	Effects.apply({"reveal_node": {"node": "node_training_pc"}})
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	assert_null(desktop.window_of("map"))
	view.submit("connect 10.0.0.7")
	await wait_frames(2)
	var map: DesktopWindow = desktop.window_of("map")
	assert_not_null(map, "connect — карта сети рядом")



func test_widgets_stand_in_a_column_beside_the_console() -> void:
	var area := Vector2(1280, 672)
	var plan: Dictionary = HackWidgets.layout(area, Rect2(120, 40, 860, 520), [Rect2(0, 0, 560, 380), Rect2(0, 0, 420, 210)] as Array[Rect2])
	assert_eq(float(plan["console_x"]), HackWidgets.GAP, "справа не помещается — консоль к левому краю")
	var map: Rect2 = (plan["column"] as Array)[0] as Rect2
	var defense: Rect2 = (plan["column"] as Array)[1] as Rect2
	assert_eq(map.position.x, HackWidgets.GAP + 860 + HackWidgets.GAP, "карта справа от консоли")
	assert_lte(map.end.x, area.x, "в пределах экрана")
	assert_eq(defense.position.y, map.end.y + HackWidgets.GAP, "защита под картой")
	assert_lte(defense.end.y, area.y)
	var roomy: Dictionary = HackWidgets.layout(Vector2(1920, 1040), Rect2(120, 40, 860, 520), [Rect2(0, 0, 560, 380)] as Array[Rect2])
	assert_eq(float(roomy["console_x"]), 120.0, "место есть — консоль не двигается")
	var tight: Dictionary = HackWidgets.layout(area, Rect2(120, 40, 860, 520), [Rect2(0, 0, 560, 400)] as Array[Rect2], 420.0)
	assert_eq(((tight["column"] as Array)[0] as Rect2).size.x, 420.0, "под трансляцию консоль сужается")
	assert_eq(((tight["column"] as Array)[0] as Rect2).end.x, area.x - HackWidgets.GAP)


func test_probe_opens_defense_blocks_layer_by_layer() -> void:
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_HACKER)
	Effects.apply({"reveal_node": {"node": "node_office_server"}})
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("probe 77.61.204.12")
	await wait_frames(2)
	var window: DesktopWindow = desktop.window_of(HackWidgets.DEFENSE_APP)
	assert_not_null(window, "probe — виджет «Защита узла»")
	var defense: DefenseView = window.body.get_child(0) as DefenseView
	assert_eq(defense.block_count(), Network.for_game().probe_layers("node_office_server"), "блок на каждый раскрытый слой")
	assert_gt(defense.block_count(), 0)


func test_defense_blocks_follow_the_scan() -> void:
	var info: Dictionary = Network.for_game().describe("node_office_server", 0)
	assert_eq(DefenseView.blocks_of(info, 0).size(), 0, "ничего не раскрыто — блоков нет")
	assert_eq(DefenseView.blocks_of(info, 1).size(), 1)
	var all: int = (info["services"] as Array).size() + 2
	assert_eq(DefenseView.blocks_of(info, 99).size(), all, "порты, мониторинг, анализ действий")


## Баг разработчика 25.11.2026: консоль у двери узла (`10.0.0.7>`), а карта отмечала «вы здесь» дома.
func test_map_marks_the_node_at_the_door_as_here() -> void:
	GameState.set_var("pc.os", "hacker")
	Effects.apply({"reveal_node": {"node": "node_training_pc"}})
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("connect 10.0.0.7")
	await wait_frames(2)
	var map: MapView = desktop.window_of("map").body.get_child(0) as MapView
	assert_eq(map.here(), "node_training_pc")
	assert_eq(map.state_of("node_training_pc"), "вы здесь")


## Вычитка 26.11.2026: пока открыта головоломка, в консоли бегут строки по паре случайных символов.
func test_console_shows_noise_while_a_puzzle_is_open() -> void:
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	await wait_frames(1)
	var before: int = view.output_text().split("\n").size()
	view.terminal.set_puzzle({"puzzle": RefCounted.new()})
	view.call("_tick_noise", 1.0)
	view.call("_tick_noise", 1.0)
	var during: int = view.output_text().split("\n").size()
	assert_eq(during, before + 2, "две строки шума")
	view.terminal.set_puzzle({})
	view.call("_tick_noise", 1.0)
	assert_eq(view.output_text().split("\n").size(), during, "головоломка закрыта — шума нет")


func test_hacker_os_asks_password_over_desktop() -> void:
	GameState.set_var(Terminal.VAR_OS, "hacker")
	desktop.apply_mode()
	var login: PcLogin = desktop.login_screen()
	assert_not_null(login, "первый запуск хакерской ОС — «задайте пароль»")
	assert_eq(login.mode, PcLogin.SETUP)
	login.fill("abcd", "abce")
	login.save()
	assert_eq(login.error_text(), Loc.t("пароли не совпадают"))
	login.fill("lisa2026", "lisa2026")
	login.save()
	await wait_frames(1)
	assert_null(desktop.login_screen(), "сохранил — экран ушёл")
	assert_eq(PcPassword.password(), "lisa2026")


func test_story_move_leaves_the_pc_first() -> void:
	# ISS-005: сюжет перенёс героя, пока он за ПК, — сначала уход от ПК (стол спрятан, программы
	# идут фоном), потом сцена покажет новое место.
	Effects.apply({"move_to": "loc_kitchen"})
	await wait_frames(2)
	assert_false(desktop.at_pc(), "стол спрятан")
	assert_eq(Desktop.kept(), desktop, "стол сохранён — программы идут фоном")
	assert_eq(str(GameState.get_var_or(Locations.VAR_LOCATION, "")), "loc_kitchen")
	await wait_frames(1)
	var scene: Node = get_tree().current_scene
	if scene != null and scene.scene_file_path == Screens.ROOM:
		get_tree().current_scene = null
		scene.free()
	Desktop.discard_kept()


## Обычная ОС: скруглена только шапка окна, поля прямые, кнопки мягче (docs/art/themes.md, «Углы»).
func test_windows_are_square_below_the_title_bar() -> void:
	var window: DesktopWindow = desktop.open_app("files")
	assert_gt(window._frame.corner_radius_top_left, 0)
	assert_eq([window._frame.corner_radius_bottom_left, window._frame.corner_radius_bottom_right], [0, 0])
	window.toggle_maximize()
	assert_eq(window._frame.corner_radius_top_left, 0, "развёрнутое — без скруглений")
	var theme: Theme = GameTheme.build("standard")
	for part: Array in [["panel", "ItemList"], ["normal", "LineEdit"], ["normal", "TextEdit"], ["panel", "CardPanel"], ["panel", "SidePanel"]]:
		assert_eq((theme.get_stylebox(part[0], part[1]) as StyleBoxFlat).corner_radius_bottom_left, 0, str(part))
	assert_gt((theme.get_stylebox("normal", "Button") as StyleBoxFlat).corner_radius_top_left, 0)


## Строка цели стоит на месте, что бы ни делали с окнами (25.12.2026): окно может её накрыть.
func test_goal_line_never_moves() -> void:
	await _real_screen()
	Effects.apply({"unlock_quest": "side_first_job"})
	var tracker: QuestTracker = desktop.find_child("QuestTracker", true, false) as QuestTracker
	await wait_process_frames(2)
	var usual: Rect2 = tracker.get_global_rect()
	assert_true(usual.has_area())
	var window: DesktopWindow = desktop.open_app("mail")
	await wait_process_frames(2)
	assert_false(window.get_global_rect().intersects(usual), "новое окно открылось рядом со строкой")
	for x: float in [200.0, 400.0, 600.0]:
		window.position = Vector2(x, 60)
		await wait_process_frames(2)
		assert_eq(tracker.get_global_rect(), usual)


## Срочная цель остаётся вверху справа и ложится поверх окон, потом снова под ними (25.12.2026).
func test_urgent_goal_rises_above_windows_in_place() -> void:
	await _real_screen()
	Effects.apply({"unlock_quest": "side_first_job"})
	var tracker: QuestTracker = desktop.find_child("QuestTracker", true, false) as QuestTracker
	var windows: Control = desktop.open_app("mail").get_parent() as Control
	await wait_process_frames(2)
	var usual: Rect2 = tracker.get_global_rect()
	assert_lt(tracker.get_parent().get_index(), windows.get_index())
	tracker._set_urgent(true)
	await wait_process_frames(2)
	assert_gt(tracker.get_parent().get_index(), windows.get_index())
	assert_lt(tracker.get_parent().get_index(), desktop.toasts().get_index(), "облачка ещё выше")
	assert_eq(tracker.get_global_rect().position.y, usual.position.y, "на том же месте")
	assert_eq(tracker.get_global_rect().end.x, usual.end.x)
	tracker._set_urgent(false)
	assert_lt(tracker.get_parent().get_index(), windows.get_index())
	tracker._set_urgent(true)
	tracker._set_urgent(false)
	assert_eq(tracker.get_parent().get_index(), windows.get_index() - 1)


func test_new_window_goes_beside_the_kept_place() -> void:
	var area := Vector2(1280, 680)
	var keep := Rect2(1000, 72, 264, 80)
	assert_eq(WindowRules.beside(Vector2(100, 40), Vector2(400, 300), keep, area), Vector2(100, 40), "не мешает")
	assert_eq(WindowRules.beside(Vector2(560, 100), Vector2(700, 500), keep, area), Vector2(560, 160), "вниз")
	assert_eq(WindowRules.beside(Vector2(320, 40), Vector2(700, 600), keep, area), Vector2(292, 40), "влево")
	assert_eq(WindowRules.beside(Vector2(0, 0), Vector2(1280, 680), keep, area), Vector2.ZERO, "некуда")


## Настоящий размер экрана: в крошечном окне прогона стол растёт вместе с панелью задач.
func _real_screen() -> void:
	var screen := SubViewport.new()
	screen.size = Vector2i(1280, 720)
	add_child_autofree(screen)
	Desktop._remembered.clear()
	desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	screen.add_child(desktop)
	await wait_process_frames(2)


func test_unread_letter_has_a_bold_sender_and_a_smaller_subject() -> void:
	Effects.apply({"send_message": "mail_job_1"})
	var uid: String = str(Mailbox.latest("mail_job_1")["uid"])
	var mail: MailApp = desktop.open_app("mail").find_child("MailApp", true, false) as MailApp
	var row: Button = mail.find_child("Letters", true, false).get_child(0) as Button
	var sender: Label = row.find_child("Sender", true, false) as Label
	var subject: Label = row.find_child("Subject", true, false) as Label
	assert_eq(sender.get_theme_font("font"), GameTheme.font("bold"))
	var width := func(role: String) -> float: return GameTheme.font(role).get_string_size("Max Miller").x
	assert_gt(width.call("bold"), width.call("body"), "жирный и правда жирнее")
	assert_lt(subject.get_theme_font_size("font_size"), sender.get_theme_font_size("font_size"))
	mail.open(uid)
	row = mail.find_child("Letters", true, false).get_child(0) as Button
	assert_ne((row.find_child("Sender", true, false) as Label).get_theme_font("font"), GameTheme.font("bold"), "прочитано")
