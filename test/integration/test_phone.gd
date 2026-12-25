extends GutTest
## Смартфон (docs/gameplay/devices.md): убранного на экране нет, Q достаёт и убирает,
## приложения, меню игры его прячет, вне игры его нет.

var holder: Control


func before_each() -> void:
	GameState.reset()
	Clock.reset_pauses()
	DialogueManager.clear()
	holder = Control.new()
	add_child_autofree(holder)
	PhoneOverlay.attach(holder)


func after_each() -> void:
	PhoneOverlay.detach(holder)
	Clock.reset_pauses()


func _press_q() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_Q
	key.pressed = true
	PhoneOverlay._unhandled_input(key)


func test_closed_phone_is_not_on_screen() -> void:
	assert_false(PhoneOverlay.frame.visible, "внизу кадра ничего не торчит")
	assert_false(PhoneOverlay.is_open())
	PhoneOverlay.open()
	assert_true(PhoneOverlay.frame.visible)
	GameState.add_money(150)
	assert_eq(PhoneOverlay.status().money_text(), Money.text(GameState.money), "деньги в строке состояния")


func test_q_opens_and_closes() -> void:
	_press_q()
	assert_true(PhoneOverlay.is_open())
	assert_not_null(PhoneOverlay.app_node().find_child("App_messages", true, false), "домашний экран со значками")
	_press_q()
	assert_false(PhoneOverlay.is_open())


func test_no_phone_outside_the_game() -> void:
	PhoneOverlay.detach(holder)
	assert_false(PhoneOverlay.frame.visible, "в главном меню телефона нет")
	PhoneOverlay.open()
	assert_false(PhoneOverlay.is_open())


func test_pause_menu_hides_phone() -> void:
	PhoneOverlay.open()
	Clock.pause(PauseMenu.PAUSE_REASON)
	PhoneOverlay._process(0.0)
	assert_false(PhoneOverlay.frame.visible)
	assert_false(PhoneOverlay.is_open())
	Clock.resume(PauseMenu.PAUSE_REASON)
	PhoneOverlay._process(0.0)
	assert_true(PhoneOverlay.is_available(), "меню закрыли — телефон снова можно достать")


## Выезжает из-под нижнего края и уезжает обратно; пока уезжает, кнопки не нажимаются.
func test_phone_slides_from_below() -> void:
	PhoneOverlay.animate = true
	PhoneOverlay.open()
	PhoneOverlay._process(0.01)
	var low: float = PhoneOverlay.frame.offset_top
	for i: int in 30:
		PhoneOverlay._process(0.03)
	assert_lt(PhoneOverlay.frame.offset_top, low, "едет вверх")
	PhoneOverlay.close()
	PhoneOverlay._process(0.01)
	assert_true(PhoneOverlay.frame.visible, "ещё уезжает")
	assert_eq(PhoneOverlay.frame.mouse_behavior_recursive, Control.MOUSE_BEHAVIOR_DISABLED)
	for i: int in 30:
		PhoneOverlay._process(0.03)
	assert_false(PhoneOverlay.frame.visible)
	PhoneOverlay.animate = false


func test_dialogue_puts_phone_away() -> void:
	PhoneOverlay.open()
	DialogueManager.request("dlg_test")
	assert_false(PhoneOverlay.is_open())


func test_no_phone_during_dialogue() -> void:
	DialogueManager.request("dlg_test")
	_press_q()
	assert_false(PhoneOverlay.is_open())


func test_unread_badge_and_messages_app() -> void:
	Messenger.deliver("msg_test")
	assert_string_contains(PhoneOverlay.status().unread_text(), "1", "непрочитанное видно в строке")
	PhoneOverlay.open("messages")
	var app: MessagesApp = PhoneOverlay.app_node() as MessagesApp
	assert_not_null(app.chat_button("roommate"))
	app.open_chat("roommate")
	assert_eq(Messenger.unread_count(), 0, "открыл чат — прочитано")
	assert_string_contains(app.thread_text(), "Ты дома?")
	app.reply_button(0).emit_signal("pressed")
	assert_string_contains(app.thread_text(), "Дома.")
	assert_string_contains(app.thread_text(), "после одиннадцати", "пришёл ответ на ответ")
	assert_null(app.reply_button(0), "ответить можно один раз")


func test_apps_from_pc_open_in_phone() -> void:
	for app: String in ["bank", "news", "shop"]:
		PhoneOverlay.open(app)
		assert_eq(PhoneOverlay.current_app(), app)
		assert_not_null(PhoneOverlay.app_node(), app)


## Ждать можно где угодно, спать — только в кровати (разработчик, 25.12.2026).
func test_alarm_from_phone_only_waits() -> void:
	PhoneOverlay.open("alarm")
	var alarm: AlarmApp = PhoneOverlay.app_node() as AlarmApp
	assert_false((alarm.find_child("Sleep", true, false) as Button).visible, "спать — только у кровати")
	assert_true((alarm.find_child("Wait", true, false) as Button).visible)
	assert_false((alarm.find_child("Read", true, false) as Button).visible)


## Днём будильник — на час вперёд, чтобы случайное нажатие не съело сутки; на кнопке видно, сколько пройдёт.
func test_alarm_offers_an_hour_from_now() -> void:
	Clock.set_time(2, 13 * 60 + 38)
	Needs.set_energy(80.0)
	PhoneOverlay.open_alarm(PackedStringArray([Rest.MODE_SLEEP]))
	var alarm: AlarmApp = PhoneOverlay.app_node() as AlarmApp
	var sleep: Button = alarm.find_child("Sleep", true, false) as Button
	assert_eq(sleep.text, "Спать 1 ч 2 мин, до 14:40")
	alarm.set_alarm(8, 0)
	assert_eq(sleep.text, "Спать 18 ч 22 мин, до 8:00")
	PhoneOverlay.close()
	PhoneOverlay.open_alarm(PackedStringArray([Rest.MODE_WAIT]))
	alarm = PhoneOverlay.app_node() as AlarmApp
	assert_eq((alarm.find_child("Wait", true, false) as Button).text, "Подождать 1 ч 2 мин, до 14:40", "прошлый выбор не помнится")
	PhoneOverlay.close()


func test_stub_apps_are_grey() -> void:
	PhoneOverlay.open()
	for id: String in ["map"]:
		assert_true((PhoneOverlay.app_node().find_child("App_" + id, true, false) as Button).disabled, id)


func _press(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	PhoneOverlay._unhandled_input(key)


func test_j_opens_tasks_and_closes_them() -> void:
	_press(KEY_J)
	assert_eq(PhoneOverlay.current_app(), "tasks", "J — сразу «Задачи»")
	assert_true(PhoneOverlay.app_node() is PlannerApp)
	_press(KEY_J)
	assert_false(PhoneOverlay.is_open(), "на «Задачах» J убирает телефон")


func test_planner_app_tracks_task() -> void:
	Clock.set_time(1, 8 * 60)
	Effects.apply({"unlock_quest": "side_first_job"})
	Effects.apply({"unlock_quest": "side_test_courier"})
	PhoneOverlay.open("tasks")
	var app: PlannerApp = PhoneOverlay.app_node() as PlannerApp
	assert_string_contains(app.text(), "Подработка")
	assert_string_contains(app.text(), "Неделя")
	assert_true(app.track_button("side_first_job").disabled, "первая задача уже в трекере")
	app.track_button("side_test_courier").emit_signal("pressed")
	assert_eq(Planner.tracked(), "side_test_courier")


func test_phone_screen_is_rounded_and_padded() -> void:
	var clip: TextureRect = PhoneOverlay.frame.find_child("ScreenClip", true, false) as TextureRect
	assert_not_null(clip, "экран телефона — отдельный слой")
	assert_eq(clip.clip_children, CanvasItem.CLIP_CHILDREN_AND_DRAW, "интерфейс обрезается по скруглённой маске")
	assert_not_null(clip.texture, "маска экрана загружена")
	assert_almost_eq(clip.size.x, PhoneOverlay.SCREEN_WIDTH, 0.5, "ширина экрана — SCREEN_WIDTH")
	var pad: MarginContainer = PhoneOverlay.frame.find_child("Pad", true, false) as MarginContainer
	assert_gt(pad.get_theme_constant("margin_left"), 8, "внутренние отступы: иконки не лезут за скруглённый край")
	assert_not_null(PhoneOverlay.frame.find_child("Bezel", true, false), "рамка корпуса поверх интерфейса")


func test_home_button_on_bezel() -> void:
	PhoneOverlay.open("bank")
	assert_null(PhoneOverlay.frame.find_child("Nav", true, false), "экранной панели нет: кнопка на корпусе")
	var home: PhoneHomeButton = PhoneOverlay.frame.find_child("HomeButton", true, false) as PhoneHomeButton
	assert_not_null(home, "кнопка «домой» на рамке")
	assert_true(home.visible, "у открытого телефона кнопка видна")
	var clip: Control = PhoneOverlay.frame.find_child("ScreenClip", true, false) as Control
	assert_gt(home.position.y, clip.position.y + clip.size.y, "кнопка — под экраном")
	home.emit_signal("pressed")
	assert_eq(PhoneOverlay.current_app(), PhoneOverlay.APP_HOME, "из приложения — на домашний экран")
	assert_true(PhoneOverlay.is_open())
	home.emit_signal("pressed")
	assert_false(PhoneOverlay.is_open(), "с домашнего экрана — убрать телефон")
	assert_false(home.is_visible_in_tree(), "у убранного кнопки нет")


func test_banner_opens_chat() -> void:
	Messenger.deliver("msg_test")
	var banner: PhoneBanner = PhoneOverlay.banner()
	assert_true(banner.visible, "сообщение — облачко внизу справа")
	assert_eq(banner.body_text(), "Новое сообщение", "самого текста в облачке нет")
	assert_eq(banner.contact(), "roommate")
	banner.chat_requested.emit("roommate")
	assert_eq(PhoneOverlay.current_app(), "messages", "клик — телефон на «Сообщениях»")
	assert_eq((PhoneOverlay.app_node() as MessagesApp).current_chat(), "roommate", "на этом чате")
	PhoneOverlay.close()


## Почту читают за ПК: ни значка, ни числа на телефоне, ни пути к ней через уведомление.
func test_phone_has_no_mail() -> void:
	PhoneOverlay.open()
	assert_null(PhoneOverlay.app_node().find_child("App_mail", true, false))
	Mailbox.deliver("mail_job_1")
	assert_eq(PhoneOverlay.status().unread_text(), "", "непрочитанное письмо телефон не считает")
	PhoneOverlay.open("mail")
	assert_eq(PhoneOverlay.current_app(), PhoneOverlay.APP_HOME)
	PhoneOverlay.close()


func test_mail_banner_only_tells() -> void:
	Mailbox.deliver("mail_job_1")
	var banner: PhoneBanner = PhoneOverlay.banner()
	assert_eq(banner.body_text(), "+", "конверт с плюсом, без слов")
	assert_true((banner.find_child("Envelope", true, false) as Control).visible, "с конвертом")
	Messenger.deliver("msg_test")
	assert_false((PhoneOverlay.banner().find_child("Envelope", true, false) as Control).visible, "у сообщения конверта нет")
	Mailbox.deliver("mail_job_1")
	banner.mail_requested.emit()
	assert_false(PhoneOverlay.is_open(), "письмо ждёт за ПК, телефон не выезжает")
	PhoneOverlay.close()


## В разговоре интерфейс спрятан: уведомление ждёт его конца.
func test_banner_waits_for_the_dialogue_to_end() -> void:
	DialogueManager.request("dlg_day1_usb")
	Messenger.deliver("msg_test")
	assert_false(PhoneOverlay.banner().visible)
	while DialogueManager.is_active():
		DialogueManager.advance()
	assert_true(PhoneOverlay.banner().visible)
	PhoneOverlay.banner().dismiss()


## До трёх уведомлений стопкой: новое снизу, прежние над ним, лишнее верхнее уходит.
func test_banners_pile_up_to_three() -> void:
	for i: int in 2:
		Messenger.deliver("msg_test")
	Mailbox.deliver("mail_job_1")
	assert_eq(PhoneOverlay.banner_count(), 3)
	assert_eq(PhoneOverlay.banner().body_text(), "+", "последнее снизу")
	await wait_process_frames(2)
	var shown: Array[PhoneBanner] = PhoneOverlay._banners
	for i: int in 2:
		assert_lt(shown[i].get_global_rect().end.y, shown[i + 1].get_global_rect().position.y, "не налезают")
	Messenger.deliver("msg_test")
	assert_eq(PhoneOverlay.banner_count(), 3)
	assert_eq(PhoneOverlay.banner().contact(), "roommate")
	PhoneOverlay.banner().chat_requested.emit("roommate")
	assert_eq(PhoneOverlay.banner_count(), 0, "открыл чат — стопки нет")
	PhoneOverlay.close()


func test_no_banner_while_reading_messages() -> void:
	PhoneOverlay.open("messages")
	Messenger.deliver("msg_test")
	assert_false(PhoneOverlay.banner().visible, "открыты «Сообщения» — плашка не нужна")
	PhoneOverlay.close()


func test_typing_and_write_first_in_the_app() -> void:
	GameState.set_flag("world.test_chat")
	PhoneOverlay.open("messages")
	var app: MessagesApp = PhoneOverlay.app_node() as MessagesApp
	app.open_chat("roommate")
	assert_not_null(app.write_button(0), "можно написать первым")
	app.write_button(0).emit_signal("pressed")
	assert_string_contains(app.thread_text(), "Ты дома?")
	assert_true(app.is_showing_typing(), "«печатает…» до ответа")
	PhoneOverlay.close()
