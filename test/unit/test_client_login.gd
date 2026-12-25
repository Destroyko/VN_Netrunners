extends "res://test/unit/terminal_fixture.gd"
## Учётная запись из заказа: имя и пароль в `reveal_node`. На сервере игрок вводит оба, на ПК — пароль
## (docs/gameplay/hacking.md, «Пароль после перехвата», п. 5).

const PC: String = "node_training_pc"
const SERVER: String = "node_job3_server"


func _give(node_id: String, user: String, password: String) -> void:
	Effects.apply({"reveal_node": {"node": node_id, "open": ["svc_login"], "user": user, "password": password}})


func login(user: String, password: String) -> String:
	run(user)
	return run(password)


func test_server_asks_in_the_console_with_the_user_name() -> void:
	_give(SERVER, "backup", "harbor27")
	assert_string_contains(run("connect 203.0.113.31"), "соединение с 203.0.113.31 установлено")
	assert_true(last.request.is_empty(), "у сервера экрана нет — только консоль")
	assert_eq(t.prompt(), "имя пользователя: ")
	assert_false(t.password_pending(), "имя видно на экране")
	run("backup")
	assert_eq(t.prompt(), "пароль для backup@203.0.113.31: ")
	assert_true(t.password_pending())
	assert_false(t.session.has_connection())
	assert_string_contains(run("harbor27"), "вход выполнен")
	assert_eq(t.prompt(), "backup@203.0.113.31:/home$ ")
	assert_false(t.history().has("harbor27"), "пароль не попадает в историю")


func test_pc_opens_the_lock_screen_with_the_name_from_the_order() -> void:
	_give(PC, "dana", "harbor27")
	run("connect 10.0.0.7")
	assert_eq(last.request.get("type"), "remote")
	assert_eq(RemoteWindows.desktop_of(t.net, PC)["user"], "dana")


func test_pc_asks_only_for_the_password_in_the_console_too() -> void:
	_give(PC, "dana", "harbor27")
	run("connect 10.0.0.7")
	assert_eq(t.prompt(), "пароль для dana@10.0.0.7: ")
	assert_true(t.password_pending(), "пароль не печатается")
	var before: int = minute()
	assert_eq(run("harbor72"), "доступ запрещён")
	assert_eq(minute(), before, "опечатка времени не стоит")
	assert_eq(t.prompt(), "пароль для dana@10.0.0.7: ", "имя осталось")
	assert_string_contains(run("harbor27"), "вход выполнен")


func test_order_without_a_password_lets_in_at_once() -> void:
	reveal(SERVER, ["svc_login"])
	assert_string_contains(run("connect 203.0.113.31"), "вход выполнен")


func test_wrong_name_or_password_costs_nothing_and_can_be_retried() -> void:
	_give(SERVER, "backup", "harbor27")
	run("connect 203.0.113.31")
	var before: int = minute()
	for pair: Array in [["backup", "harbor72"], ["bakcup", "harbor27"], ["backup", "backup"]]:
		assert_eq(login(pair[0], pair[1]), "доступ запрещён")
		assert_eq(t.prompt(), "имя пользователя: ", "снова с имени")
	assert_eq(minute(), before, "опечатка времени не стоит")
	assert_string_contains(login(" Backup", "  Harbor27 "), "вход выполнен", "регистр и пробелы по краям не важны")


func test_cancelled_login_is_asked_again() -> void:
	_give(SERVER, "backup", "harbor27")
	run("connect 203.0.113.31")
	assert_string_contains(run(""), "вход отменён")
	run("connect 203.0.113.31")
	run("backup")
	assert_string_contains(run("dc"), "вход отменён", "и на вопросе пароля тоже")
	run("connect 203.0.113.31")
	assert_eq(t.prompt(), "имя пользователя: ")


func test_password_is_remembered_for_this_node_only() -> void:
	_give(SERVER, "backup", "harbor27")
	_give(PC, "dana", "maple614")
	run("connect 203.0.113.31")
	login("backup", "harbor27")
	run("dc")
	assert_string_contains(run("connect 203.0.113.31"), "вход выполнен", "второй раз не спрашивает")
	run("dc")
	run("connect 10.0.0.7")
	assert_true(t.login_pending(), "у другого узла свой пароль")
	assert_string_contains(run("harbor27"), "доступ запрещён")


func test_repeated_effect_keeps_the_entered_password_and_a_new_one_is_asked() -> void:
	_give(SERVER, "backup", "harbor27")
	run("connect 203.0.113.31")
	login("backup", "harbor27")
	run("dc")
	_give(SERVER, "backup", "harbor27")
	assert_string_contains(run("connect 203.0.113.31"), "вход выполнен")
	run("dc")
	_give(SERVER, "backup", "maple614")
	run("connect 203.0.113.31")
	assert_true(t.login_pending(), "новый заказ — новый пароль")


func test_save_and_load_keep_the_password() -> void:
	_give(SERVER, "backup", "harbor27")
	_give(PC, "dana", "maple614")
	run("connect 203.0.113.31")
	login("backup", "harbor27")
	run("dc")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	GameState.reset()
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	t = Terminal.new()
	assert_string_contains(run("connect 203.0.113.31"), "вход выполнен", "введённый пароль помнится")
	run("dc")
	run("connect 10.0.0.7")
	assert_string_contains(run("maple614"), "вход выполнен", "ещё не введённый — ждёт")


func test_save_during_the_password_question_is_not_a_dead_end() -> void:
	_give(SERVER, "backup", "harbor27")
	run("connect 203.0.113.31")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	t = Terminal.new()
	assert_eq(t.prompt(), "home:/home$ ")
	run("connect 203.0.113.31")
	assert_string_contains(login("backup", "harbor27"), "вход выполнен")


func test_cracked_and_order_passwords_both_fit_and_are_asked_once() -> void:
	_give(PC, "dana", "maple614")
	var access: NodeAccess = Network.for_game().access
	access.remember_password(PC, "svc_login", "метро")
	run("connect 10.0.0.7")
	assert_string_contains(run("метро"), "вход выполнен", "перехваченный")
	run("dc")
	assert_string_contains(run("connect 10.0.0.7"), "вход выполнен", "паролем из письма уже не спрашивают")
	run("dc")
	access.remember_password(PC, "svc_login", "лампа")
	run("connect 10.0.0.7")
	assert_string_contains(run("maple614"), "вход выполнен", "из письма")


func test_entered_password_survives_a_reset_of_the_defence() -> void:
	_give(SERVER, "backup", "harbor27")
	run("connect 203.0.113.31")
	login("backup", "harbor27")
	run("dc")
	# Доступ без заказа живёт неделю, как вскрытый сервис, а учётная запись — нет.
	Clock.set_time(9, 12 * 60)
	assert_string_contains(run("connect 203.0.113.31"), "вход отклонён")
	run("dc")
	_give(SERVER, "backup", "harbor27")
	assert_string_contains(run("connect 203.0.113.31"), "вход выполнен", "пароль уже вводили")


# --- Валидатор ------------------------------------------------------------------

func _problems(extra: Dictionary) -> String:
	var value: Dictionary = {"node": SERVER, "open": ["svc_login"]}
	value.merge(extra, true)
	return "\n".join(NodeValidator.check_reveal("тест", value, DataLoader.nodes()))


func test_validator_checks_the_account() -> void:
	assert_eq(_problems({"user": "backup", "password": "harbor27"}), "")
	assert_string_contains(_problems({"password": "harbor27"}), "user в reveal_node", "имя видно на экране или вводится")
	assert_string_contains(_problems({"user": "backup"}), "нет password")
	assert_string_contains(_problems({"user": "backup", "password": "harbor27", "open": []}), "без open")
	for bad: Variant in ["", " harbor27", "DC", 1234.0]:
		assert_string_contains(_problems({"user": "backup", "password": bad}), "непустая строка")
