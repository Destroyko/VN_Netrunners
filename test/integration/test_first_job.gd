extends "res://test/unit/terminal_fixture.gd"
## Первая подработка: письмо о работе, шесть заказов подряд через настоящий терминал и почту
## (docs/story/side-quests/first-job.md).

## Паузы приёма на работу: сколько Макс молчит после согласия и сколько потом до первой заявки.
const HIRED_MINUTES: int = 10
const ORDER_MINUTES: int = 23
const MAX: String = "maxmiller@pinegate.com"
const LAPTOP: String = "203.0.113.61"
const STRANGER: String = "198.51.100.77"
const TRANSCRIPTS: PackedStringArray = [
	"/home/work/transcript_2026-03-10.txt", "/home/work/transcript_2026-03-31.txt",
	"/home/work/transcript_2026-04-07.txt", "/home/personal/transcript_2026-02-17.txt"]
const CLIENTS: String = "/home/corp/clients.db"

var _thoughts: PackedStringArray = []


func before_each() -> void:
	super()
	_thoughts = []
	if not EventBus.hero_thought.is_connected(_on_thought):
		EventBus.hero_thought.connect(_on_thought)


func after_each() -> void:
	EventBus.hero_thought.disconnect(_on_thought)


func _on_thought(text: String) -> void:
	_thoughts.append(text)


func _thought(part: String) -> bool:
	return Array(_thoughts).any(func(text: String) -> bool: return text.contains(part))


func _read_all_mail() -> void:
	for e: Dictionary in Mailbox.inbox():
		Mailbox.mark_read(str(e["uid"]))
		EventBus.mail_closed.emit(str(e["uid"]), str(e["id"]))


func _start_week() -> void:
	Clock.set_time(1, 8 * 60)
	GameState.set_flag("story.first_job_started")
	Clock.advance(60)


## Принят на работу, первая заявка прочитана.
func _start_job_chain() -> void:
	_start_week()
	_read_all_mail()
	Mailbox.reply(str(Mailbox.latest("mail_job_offer")["uid"]), "accept")
	Clock.advance(HIRED_MINUTES)
	Clock.advance(ORDER_MINUTES)
	_read_all_mail()


func _unlock(id: String) -> void:
	Effects.apply({"unlock_quest": id})
	_read_all_mail()


func _report() -> void:
	assert_true(Mailbox.send(MAX, "Re", "", PackedStringArray()))


## Войти по адресу с паролем из письма. Сервер спрашивает и имя.
func _login(address: String, password: String, user: String = "") -> String:
	run("connect " + address)
	if not user.is_empty():
		run(user)
	return run(password)


func _save_job1_attachments() -> void:
	for index: int in 2:
		Mailbox.save_attachment(str(Mailbox.latest("mail_job_1")["uid"]), index)


func _inbox_ids() -> Array:
	return Mailbox.inbox().map(func(e: Dictionary) -> String: return str(e["id"]))


# --- Ответы на отклики --------------------------------------------------------------

func _close(mail_id: String) -> void:
	EventBus.mail_closed.emit(str(Mailbox.latest(mail_id)["uid"]), mail_id)


func test_refusals_come_one_by_one_before_the_offer() -> void:
	Clock.set_time(1, 8 * 60)
	GameState.set_flag("story.first_job_started")
	assert_eq(_inbox_ids(), [])
	var expected: Array = []
	for id: String in ["mail_reply_store", "mail_reply_helpline", "mail_reply_delivery", "mail_reply_flyers"]:
		Clock.advance(5 if expected.is_empty() else 10)
		expected.push_front(id)
		assert_eq(_inbox_ids(), expected)
	assert_eq(Mailbox.contacts().size(), 0, "отвечать им не нужно")
	_close("mail_reply_flyers")
	assert_true(_thought("запасной вариант"))
	Clock.advance(25)
	assert_eq(_inbox_ids()[0], "mail_job_offer")


func test_late_riser_still_gets_refusals_first() -> void:
	Clock.set_time(1, 11 * 60)
	GameState.set_flag("story.first_job_started")
	Clock.advance(35)
	assert_eq(_inbox_ids().size(), 4)
	assert_false(_inbox_ids().has("mail_job_offer"))
	Clock.advance(10)
	assert_eq(_inbox_ids()[0], "mail_job_offer")
	_close("mail_reply_flyers")
	assert_false(_thought("запасной вариант"), "письмо о работе уже пришло")


func test_same_phrase_noticed_once_in_any_order() -> void:
	_start_week()
	for order: String in ["mail_reply_delivery", "mail_reply_helpline"]:
		_close(order)
	assert_false(_thought("уже читал"))
	_close("mail_reply_store")
	_close("mail_reply_delivery")
	_close("mail_reply_store")
	assert_eq(Array(_thoughts).filter(func(t: String) -> bool: return t.contains("уже читал")).size(), 1)


# --- Приём на работу ----------------------------------------------------------------

func test_offer_reply_and_first_order() -> void:
	_start_week()
	assert_eq(_inbox_ids()[0], "mail_job_offer")
	_read_all_mail()
	assert_eq(str(Planner.current_steps("side_first_job")[0]["text"]), "Ответить на письмо")
	assert_false(GameState.has_flag("gate.notes"))
	Mailbox.reply(str(Mailbox.latest("mail_job_offer")["uid"]), "accept")
	assert_eq(_inbox_ids()[0], "mail_job_offer", "живой человек отвечает не мгновенно")
	assert_eq(str(Planner.current_steps("side_first_job")[0]["text"]), "Дождаться ответа")
	assert_false(GameState.has_flag("gate.notes"))
	Clock.advance(HIRED_MINUTES)
	assert_eq(_inbox_ids()[0], "mail_job_hired")
	assert_true(GameState.has_flag("gate.notes"), "справочник — вместе с письмом Макса")
	assert_eq(Notes.known().size(), 4)
	assert_eq(str(Planner.current_steps("side_first_job")[0]["text"]), "Дождаться первой заявки")
	Clock.advance(ORDER_MINUTES - 1)
	assert_false(Quests.is_active("side_job_1"), "не мгновенно")
	Clock.advance(1)
	assert_eq(GameState.get_quest_stage("side_job_1"), "mail", "сначала — проверить почту")
	assert_false(Mailbox.contacts().has("hr@pinegate.com"))


func _accept() -> void:
	_start_week()
	_read_all_mail()
	Mailbox.reply(str(Mailbox.latest("mail_job_offer")["uid"]), "accept")


## Отсчёт — в настоящих секундах игры: 40 до ответа, 90 до заявки; в меню паузы он стоит.
func test_pauses_run_in_real_seconds_and_stop_in_the_menu() -> void:
	_accept()
	Clock.start()
	Clock.pause("pause_menu")
	Clock.tick(300.0)
	assert_eq(_inbox_ids()[0], "mail_job_offer", "в меню отсчёт стоит")
	Clock.resume("pause_menu")
	Clock.tick(36.0)
	assert_eq(_inbox_ids()[0], "mail_job_offer")
	Clock.tick(4.0)
	assert_eq(_inbox_ids()[0], "mail_job_hired")
	Clock.tick(88.0)
	assert_false(Quests.is_active("side_job_1"))
	Clock.tick(4.0)
	assert_eq(_inbox_ids()[0], "mail_job_1")
	Clock.stop()


func test_answer_survives_save_and_load() -> void:
	_accept()
	Clock.advance(4)
	var data: Dictionary = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	GameState.from_dict(data)
	Clock.advance(HIRED_MINUTES - 5)
	assert_eq(_inbox_ids()[0], "mail_job_offer")
	Clock.advance(1)
	assert_eq(_inbox_ids()[0], "mail_job_hired")
	Clock.advance(ORDER_MINUTES)
	assert_eq(_inbox_ids().slice(0, 2), ["mail_job_1", "mail_job_hired"], "каждое письмо по одному разу")


## И «Подождать», и дневной сон кончаются на письме, которого герой ждёт.
func test_waiting_and_daytime_sleep_stop_at_the_letter() -> void:
	_accept()
	var now: int = Clock.total_minutes()
	Rest.wait_until(posmod(GameState.minute + 120, 1440))
	assert_eq(Clock.total_minutes() - now, HIRED_MINUTES)
	assert_eq(_inbox_ids()[0], "mail_job_hired")
	now = Clock.total_minutes()
	Rest.sleep_until(posmod(GameState.minute + 60, 1440))
	assert_eq(_inbox_ids()[0], "mail_job_1")
	assert_eq(Clock.total_minutes() - now, ORDER_MINUTES)


## Заказ 5 приходит в 03:12 и спящего не будит; заказ 6 поднимает вечером, сколько бы ни стояло на будильнике.
func test_night_order_lets_him_sleep_and_the_last_one_wakes() -> void:
	_start_job_chain()
	_job_1()
	Clock.advance(15)
	_job_2()
	Clock.set_time(2, 9 * 60 - 1)
	Clock.advance(1)
	_job_3()
	Clock.advance(20)
	_job_4()
	Clock.set_time(2, 23 * 60)
	assert_eq(str(Rest.sleep_until(8 * 60)["interrupted"]), "")
	assert_eq([GameState.day, GameState.minute], [3, 8 * 60])
	assert_eq(_inbox_ids()[0], "mail_job_5")
	_job_5()
	Needs.set_energy(80.0)
	assert_eq(str(Rest.sleep_until(7 * 60)["interrupted"]), "mail_job_6")
	assert_eq([GameState.day, GameState.minute], [3, 22 * 60 + 10])


# --- Шесть заказов подряд -----------------------------------------------------------

func test_whole_week_in_a_row() -> void:
	_start_job_chain()
	GameState.set_money(0)
	_job_1()
	EventBus.bank_viewed.emit()
	assert_true(_thought("Первая зарплата"))
	Clock.advance(15)
	assert_false(_thought("Вчера сидел"), "письмо об оплате ещё не открыто")
	_read_all_mail()
	assert_true(_thought("Вчера сидел"))
	_job_2()
	var said: int = _thoughts.size()
	EventBus.pc_left.emit()
	assert_eq(_thoughts.size(), said, "встал из-за ПК молча")
	assert_false(Quests.is_active("side_job_3"))
	Clock.set_time(2, 9 * 60 - 1)
	Clock.advance(1)
	_job_3()
	assert_true(_thought("И всё?"), "сразу после ответа Максу")
	_read_all_mail()
	Clock.advance(20)
	var paid: int = GameState.money
	_job_4()
	assert_eq(GameState.money, paid, "просьба коллеги не оплачена")
	assert_eq(_inbox_ids()[0], "mail_job_4", "и ответа нет")
	Clock.set_time(3, 3 * 60 + 11)
	assert_false(Quests.is_active("side_job_5"))
	Clock.advance(1)
	assert_eq(int(Mailbox.latest("mail_job_5")["minute"]), 3 * 60 + 12, "в письме время отправки — ночное")
	Clock.set_time(3, 9 * 60)
	_job_5()
	Clock.set_time(3, 21 * 60 + 59)
	assert_false(Quests.is_active("side_job_6"))
	Clock.advance(1)
	Clock.advance(10)
	_read_all_mail()
	assert_eq(GameState.get_quest_stage("side_job_6"), "do")
	assert_gt(GameState.money, 200, "на аренду хватает без оплаты заказа 4")


func test_mom_calls_after_job_4_and_sends_school_address() -> void:
	_start_job_chain()
	_job_1()
	Clock.advance(15)
	_job_2()
	EventBus.pc_left.emit()
	Clock.set_time(2, 9 * 60 - 1)
	Clock.advance(1)
	EventBus.pc_left.emit()
	assert_false(DialogueManager.is_active(), "заявка 3 ещё не сдана")
	_job_3()
	EventBus.pc_left.emit()
	assert_false(DialogueManager.is_active(), "впереди ещё заявка 4")
	Clock.advance(20)
	_job_4()
	assert_false(DialogueManager.is_active(), "ещё за ПК")
	Clock.set_time(2, 23 * 60 + 30)
	EventBus.pc_left.emit()
	assert_false(DialogueManager.is_active(), "ночью мама не звонит")
	Clock.set_time(2, 12 * 60)
	EventBus.pc_left.emit()
	assert_eq(DialogueManager.current.id, "dlg_day4_mom_call")
	for i: int in 100:
		if not DialogueManager.is_active():
			break
		if DialogueManager.current.choices().is_empty():
			DialogueManager.advance()
		else:
			DialogueManager.choose(0)
	assert_false(DialogueManager.is_active())
	assert_eq(Messenger.thread("mother").size(), 0, "адрес приходит после звонка")
	watch_signals(EventBus)
	Clock.advance(2)
	assert_signal_emitted_with_parameters(EventBus, "notice_requested", ["new_location"])
	assert_string_contains(Messenger.text_of(Messenger.thread("mother")[-1]), "Ривер-стрит, 18")
	EventBus.pc_left.emit()
	assert_false(DialogueManager.is_active(), "второй раз не звонит")


func _job_1() -> void:
	_read_all_mail()
	_save_job1_attachments()
	for pc: Array in [["203.0.113.11", "harbor27"], ["203.0.113.12", "maple614"]]:
		_login(pc[0], pc[1])
		run("put /home/mail/reportStinger_2_1.exe /home/work")
		run("put /home/mail/readme.txt /home/work")
		run("dc")
	assert_true(_thought("настоящий чужой рабочий стол"))
	assert_eq(GameState.get_quest_stage("side_job_1"), "report")
	assert_true(_thought("Вроде всё"))
	_report()
	assert_ne(_inbox_ids()[0], "mail_job_1_done", "Макс отвечает не мгновенно")
	EventBus.bank_viewed.emit()
	assert_false(_thought("Первая зарплата"), "оплата ещё не пришла")
	Clock.advance(7)
	assert_eq(GameState.money, 60)
	assert_eq(_inbox_ids()[0], "mail_job_1_done")


func _job_2() -> void:
	_read_all_mail()
	_login("203.0.113.21", "lantern58")
	run("cat /home/personal/todo.txt")
	EventBus.file_closed.emit("node_job2_pc", "/home/personal/todo.txt")
	assert_true(_thought("записку про стул"))
	run("rm /home/personal/*")
	run("rm /home/work/*.tmp")
	assert_eq(GameState.get_quest_stage("side_job_2"), "do", "остался старый отчёт")
	run("rm /home/work/old_report.doc")
	run("dc")
	_report()
	assert_true(GameState.is_quest_completed("side_job_2"))
	Clock.advance(6)
	assert_eq(_inbox_ids()[0], "mail_job_2_done")


func _job_3() -> void:
	_read_all_mail()
	_login("203.0.113.31", "copper31", "support")
	assert_true(_thought("Ни окон, ни иконок"))
	run("rm /home/backup/2025*")
	assert_eq(GameState.get_quest_stage("side_job_3"), "do", "осталась копия старше 2025 года")
	run("rm /home/backup/2024-11-15.bak")
	run("dc")
	_report()
	assert_true(GameState.is_quest_completed("side_job_3"))
	Clock.advance(8)
	assert_eq(_inbox_ids()[0], "mail_job_3_done")


func _job_4() -> void:
	_read_all_mail()
	EventBus.mail_closed.emit(str(Mailbox.latest("mail_job_4")["uid"]), "mail_job_4")
	assert_true(_thought("Ладно, выручу"))
	assert_false(_thought("уже и компьютер чиню"), "письмо ещё не повод")
	_login("203.0.113.41", "penguin19")
	assert_true(_thought("уже и компьютер чиню"))
	run("get /home/work/weekly_report.doc")
	run("dc")
	var report: String = Terminal.DUMP_DIR + "/weekly_report.doc"
	assert_true(Mailbox.send("manager@pinegate.com", "Отчёт", "", PackedStringArray([report])))
	assert_true(GameState.is_quest_completed("side_job_4"))
	assert_false(Mailbox.contacts().has("manager@pinegate.com"))
	assert_false(Mailbox.contacts().has("kyle@pinegate.com"))


func _job_5() -> void:
	_read_all_mail()
	_login("203.0.113.51", "walnut42")
	var path: String = "/home/work/equipment_march.txt"
	var text: String = str(t.execute("edit " + path).request["text"])
	assert_string_contains(text, "Мониторы на складе: 18")
	t.save_edit("node_job5_pc", path, text.replace("18", "11"))
	run("dc")
	_report()
	assert_true(GameState.is_quest_completed("side_job_5"))
	Clock.advance(7)
	assert_eq(_inbox_ids()[0], "mail_job_5_done")


## Отчёт Норы переименовали и стёрли под новым именем: он всё равно возвращается, иначе заявку не сдать.
func test_report_comes_back_after_rename_and_removal() -> void:
	_start_job_chain()
	_unlock("side_job_5")
	_login("203.0.113.51", "walnut42")
	var path: String = "/home/work/equipment_march.txt"
	run("mv %s /home/work/old.txt" % path)
	run("rm /home/work/old.txt")
	Clock.advance(3)
	assert_true(Filesystem.for_node("node_job5_pc").has_file(path))
	# Вернул файл сам и поправил, пока прежний был в пути: правку не затирает.
	run("mv %s /home/work/old.txt" % path)
	run("mv /home/work/old.txt " + path)
	t.save_edit("node_job5_pc", path, "Мониторы на складе: 11")
	Clock.advance(3)
	assert_eq(str(Filesystem.for_node("node_job5_pc").file_data(path)["text"]), "Мониторы на складе: 11")


func test_rename_is_not_removal() -> void:
	_start_job_chain()
	_unlock("side_job_3")
	_login("203.0.113.31", "copper31", "support")
	for name: String in ["2024-11-15", "2025-01-10", "2025-02-02"]:
		run("mv /home/backup/%s.bak /home/%s.old" % [name, name])
	assert_eq(GameState.get_quest_stage("side_job_3"), "do", "файлы всё ещё на сервере")


## Письмо отправлено в 03:12. Прочитал его сам ночью — удивляться нечему, и утром мысль не вспоминается.
func test_three_in_the_morning_thought_only_by_day() -> void:
	Clock.set_time(5, 3 * 60 + 20)
	EventBus.mail_closed.emit("u1", "mail_job_5")
	Clock.set_time(5, 9 * 60)
	EventBus.mail_closed.emit("u1", "mail_job_5")
	assert_false(_thought("три часа ночи"))
	GameState.reset()
	Clock.set_time(5, 9 * 60)
	EventBus.mail_closed.emit("u1", "mail_job_5")
	assert_true(_thought("три часа ночи"))


# --- Заказ 6: ловушка (24.12.2026) --------------------------------------------------

func _enter_job6() -> void:
	_start_job_chain()
	Quests._enter_stage("side_first_job", "job_6")
	_unlock("side_job_6")
	_login(LAPTOP, "cobalt88")


func _texts() -> Array:
	return Messenger.thread("roommate").map(func(e: Dictionary) -> String: return Messenger.text_of(e))


func _delete_transcripts() -> void:
	for path: String in TRANSCRIPTS:
		run("rm " + path)


## Читать, скачивать и удалять базу можно спокойно: предупреждение — после последней стенограммы.
func test_job6_only_the_last_transcript_springs_the_trap() -> void:
	_enter_job6()
	assert_false(_thought("Меньше знаешь"), "файлов ещё не видел")
	run("ls /home")
	assert_false(_thought("Меньше знаешь"))
	run("ls /home/personal")
	assert_true(_thought("Меньше знаешь"))
	for path: String in TRANSCRIPTS:
		run("cat " + path)
		run("get " + path)
	for i: int in 3:
		run("rm " + TRANSCRIPTS[i])
	assert_eq(GameState.get_quest_stage("side_job_6"), "do")
	assert_eq(_texts(), [])
	run("rm " + TRANSCRIPTS[3])
	assert_eq(GameState.get_quest_stage("side_job_6"), "leave", "база ещё на месте")
	assert_eq(_texts(), ["срочно отключайся от ноутбука", "это Джейн, тебя отслеживают"])
	assert_eq(Planner.urgent_seconds("side_first_job"), 30.0, "отсчёт виден у недели")
	assert_eq(QuestTracker.goals("side_first_job"), PackedStringArray(["Отключиться от ноутбука", "Удалить базу клиентов"]))
	QuestTimer.tick(5.0)
	var left: float = Planner.urgent_seconds("side_first_job")
	assert_lt(left, 30.0)
	run("rm " + CLIENTS)
	assert_eq(Planner.urgent_seconds("side_first_job"), left, "удаление базы отсчёт не останавливает")
	assert_eq(QuestTracker.goals("side_first_job"), PackedStringArray(["Отключиться от ноутбука"]))


## Трейс — дело хакерской ОС: в заказах подработки нет ни полоски, ни рамки экрана, ни удара.
func test_jobs_have_no_trace() -> void:
	for id: String in ["node_job1_pc_a", "node_job1_pc_b", "node_job2_pc", "node_job3_server", "node_job4_pc", "node_job5_pc", "node_job6_laptop"]:
		assert_eq(int(Network.for_game().definition(id).get("trace_minutes", -1)), 0, id)
	_enter_job6()
	_delete_transcripts()
	assert_eq(GameState.get_quest_stage("side_job_6"), "leave", "отсчёт цели идёт")
	assert_false(HackSession.new(Network.for_game()).is_tracing())
	for command: String in ["help", "probe " + LAPTOP]:
		assert_false(run(command).to_lower().contains("трейс"), command)


func test_job6_clients_first() -> void:
	_enter_job6()
	run("rm " + CLIENTS)
	assert_eq(GameState.get_quest_stage("side_job_6"), "do")
	_delete_transcripts()
	assert_eq(QuestTracker.goals("side_first_job"), PackedStringArray(["Отключиться от ноутбука"]))


## Отключился раньше времени — можно вернуться, удалённое остаётся удалённым.
func test_job6_can_be_left_and_finished_later() -> void:
	_enter_job6()
	run("rm " + TRANSCRIPTS[0])
	run("rm " + CLIENTS)
	run("dc")
	assert_eq(GameState.get_quest_stage("side_job_6"), "do")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	t = Terminal.new()
	run("connect " + LAPTOP)
	if not t.session.has_connection():
		run("cobalt88")
	assert_true(t.session.has_connection())
	var laptop: Filesystem = Filesystem.for_node("node_job6_laptop")
	assert_false(laptop.has_file(TRANSCRIPTS[0]))
	assert_false(laptop.has_file(CLIENTS))
	for i: int in [1, 2, 3]:
		run("rm " + TRANSCRIPTS[i])
	assert_eq(GameState.get_quest_stage("side_job_6"), "leave")


## Чужой вход виден в журнале ПК «Кайла» и в журнале своего ПК. ПК закрыт паролем.
func _log_with_stranger(node: String) -> Dictionary:
	var fs: Filesystem = Filesystem.for_node(node)
	for path: String in Logbook.for_node(node).entry_paths():
		if str(fs.file_data(path)["text"]).contains(STRANGER):
			return fs.file_data(path)
	return {}


func test_stranger_was_on_the_colleague_pc_before_the_hero() -> void:
	_start_job_chain()
	Clock.set_time(4, 15 * 60)
	Effects.apply({"unlock_quest": "side_job_4"})
	Clock.advance(7)
	_read_all_mail()
	_login("203.0.113.41", "penguin19")
	var entry: Dictionary = _log_with_stranger("node_job4_pc")
	assert_false(entry.is_empty(), "запись есть")
	assert_eq([int(entry["day"]), int(entry["minute"])], [4, 15 * 60], "вход незнакомца — когда пришло письмо")
	assert_eq(GameState.heat, 0)
	run("dc")
	assert_eq(GameState.heat, 0, "чужая запись герою не в счёт")
	assert_false(run("nodes").contains(STRANGER), "игра адрес не подсказывает")
	assert_string_contains(run("connect " + STRANGER), "вход отклонён")
	assert_false(t.session.has_connection(), "до взлома внутрь не попасть")
	assert_false(GameState.has_flag("world.job6_stranger_visited"))
	assert_true(run("nodes").contains(STRANGER), "после попытки адрес в книге")


func test_stranger_address_stays_in_own_log_until_the_player_can_hack() -> void:
	_enter_job6()
	assert_true(_log_with_stranger(Network.HOME_ID).is_empty())
	_delete_transcripts()
	run("dc")
	assert_eq(QuestTracker.goals("side_first_job"), PackedStringArray(["Выключить ПК"]))
	PcPower.shut_down()
	assert_true(GameState.has_flag("story.first_job_done"))
	# Новая ОС — переменная `pc.os`: журнал на диске она не трогает.
	GameState.set_var("pc.os", "hacker")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	var home: Logbook = Logbook.for_node(Network.HOME_ID)
	for i: int in Logbook.max_entries_from_balance() + 5:
		home.append(Logbook.CATEGORY_SESSION, "x", 6, i)
	assert_false(_log_with_stranger(Network.HOME_ID).is_empty(), "запись пережила ОС, сейв и ротацию")
	t = Terminal.new()
	assert_string_contains(run("connect " + STRANGER), "вход отклонён")
	# Пароль подобран (головоломка проверяется в своих тестах) — игрок вводит его сам.
	var net: Network = Network.for_game()
	net.access.mark_cracked("node_job6_stranger", "svc_login", Clock.total_minutes())
	net.access.remember_password("node_job6_stranger", "svc_login", "amber")
	run("connect " + STRANGER)
	run("amber")
	assert_true(t.session.has_connection())
	assert_string_contains(run("cat /home/note.txt"), "(￣▽￣;)")
	assert_true(GameState.has_flag("world.job6_stranger_visited"))


func test_job6_in_time_then_turn_the_pc_off() -> void:
	_enter_job6()
	_delete_transcripts()
	run("dc")
	assert_eq(GameState.get_quest_stage("side_job_6"), "pc_off")
	assert_eq(_texts().back(), "и приходи на кухню")
	assert_eq(str(StoryEngine.attempt("attempt.open_pc")["text"]), "Джейн просила выключить его.")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_false(bool(StoryEngine.attempt("attempt.open_pc")["ok"]), "и после загрузки")
	PcPower.shut_down()
	assert_true(bool(StoryEngine.attempt("attempt.open_pc")["ok"]), "запрет снят вместе с целью")
	assert_eq(str(StoryEngine.attempt("attempt.pc_power_on")["text"]), "Джейн просила пока его не трогать.")
	assert_true(GameState.has_flag("story.first_job_done"))
	assert_false(GameEnding.is_running())


## Выключил сразу ПК — оба шага закрыты, тупика нет.
func test_job6_pc_off_at_once() -> void:
	_enter_job6()
	_delete_transcripts()
	PcPower.shut_down()
	assert_true(GameState.has_flag("story.first_job_done"))


func test_job6_too_late_ends_the_game() -> void:
	_enter_job6()
	_delete_transcripts()
	QuestTimer.tick(60.0)
	assert_eq(str(GameState.quest_entry("side_job_6")["outcome"]), "failed")
	assert_eq(str(GameState.quest_entry("side_first_job")["outcome"]), "failed", "неделя провалена вместе с заказом")
	assert_eq(Planner.tracked(), "", "с экрана пропало")
	assert_eq(_texts().back(), "Думаю, это конец")
	assert_false(GameState.has_flag("story.first_job_done"))
	assert_eq(SaveSystem.block_reason(), SaveSystem.URGENT_ERROR, "проигранную игру не записать")
	assert_false(DialogueManager.is_active(), "сообщение успевают прочитать")
	Clock.advance(2)
	assert_true(DialogueManager.is_active())
	assert_true(GameEnding.ends_with(DialogueManager.current.id))
	DialogueManager.drop()


func test_job_machines_keep_no_logs_under_cover() -> void:
	_start_job_chain()
	_save_job1_attachments()
	assert_true(GameState.has_flag("gate.cover"), "на подработке за героем подчищают")
	_login("203.0.113.11", "harbor27")
	run("put /home/mail/readme.txt /home/work")
	run("dc")
	assert_true(Logbook.for_node("node_job1_pc_a").is_empty(), "записей о герое в логе клиента нет")


# --- Доступ действует, пока заказ активен (ISS-030) --------------------------------

func test_order_can_be_done_more_than_a_week_later() -> void:
	_start_job_chain()
	_unlock("side_job_3")
	Clock.set_time(11, 12 * 60)
	EventBus.day_started.emit(11)
	assert_true(Quests.is_active("side_job_3"), "без срока заказ ждёт")
	assert_string_contains(_login("203.0.113.31", "copper31", "support"), "вход выполнен", "доступ не истёк за десять дней")
	assert_true(t.admin(), "логин администратора тоже")
	run("rm /home/backup/2024*")
	run("rm /home/backup/2025*")
	assert_true(t.session.has_connection())
	_report()
	assert_true(GameState.is_quest_completed("side_job_3"), "выполнен спустя неделю")
	run("dc")
	assert_string_contains(run("connect 203.0.113.31"), "вход отклонён", "заказ сдан — доступ закрыт")


func test_order_password_works_after_a_week_a_trace_and_a_load() -> void:
	_unlock("side_job_3")
	Clock.set_time(11, 12 * 60)
	Network.for_game().access.reset_services("node_job3_server")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	t = Terminal.new()
	assert_string_contains(_login("203.0.113.31", "copper31", "support"), "вход выполнен")
	run("dc")
	Quests.finish("side_job_3", Quests.OUTCOME_DONE)
	assert_true(Network.for_game().access.client_login("node_job3_server").is_empty(), "учётная запись закрыта вместе с заказом")


func test_deadline_of_the_order_closes_the_access() -> void:
	# Срок доступа — срок самого заказа (`deadline_days`): истёк — исход `expired`, дверь закрыта.
	var def: Dictionary = DataLoader.quests()["side_job_3"] as Dictionary
	def["deadline_days"] = 2
	_unlock("side_job_3")
	Clock.set_time(3, 12 * 60)
	Quests.on_day_started(3)
	assert_string_contains(_login("203.0.113.31", "copper31", "support"), "вход выполнен", "последний день срока")
	run("dc")
	Clock.set_time(4, 12 * 60)
	Quests.on_day_started(4)
	def.erase("deadline_days")
	assert_string_contains(run("connect 203.0.113.31"), "вход отклонён")
