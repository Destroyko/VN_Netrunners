extends GutTest
## Rest: сон и ожидание до будильника, будящие события
## (docs/gameplay/needs.md, «Сон и будильник»).

func before_each() -> void:
	GameState.reset()
	Clock.reload_config()


func _at(hour: int, minute: int = 0) -> void:
	Clock.set_time(GameState.day, hour * 60 + minute)


func test_minutes_until_wraps_past_midnight() -> void:
	_at(22)
	assert_eq(Rest.minutes_until(8 * 60), 600, "с 22:00 до 08:00 — 10 часов")
	assert_eq(Rest.minutes_until(23 * 60), 60)


func test_alarm_on_current_minute_means_next_day() -> void:
	_at(8)
	assert_eq(Rest.minutes_until(8 * 60), 1440)


func test_sleep_wakes_on_alarm_next_day() -> void:
	_at(22)
	var report: Dictionary = Rest.sleep_until(12 * 60)
	assert_eq(GameState.day, 2)
	assert_eq(GameState.minute, 12 * 60, "проснулся по будильнику, а не когда выспался")
	assert_eq(int(report["minutes"]), 14 * 60)
	assert_eq(str(report["interrupted"]), "")


func test_waiting_passes_time_but_is_not_sleep() -> void:
	_at(22)
	var report: Dictionary = Rest.wait_until(8 * 60)
	assert_eq(GameState.minute, 8 * 60)


func test_asleep_only_while_sleeping() -> void:
	var seen: Dictionary = {"asleep": false}
	var spy := func(_m: int, _p: int) -> void:
		if Rest.is_asleep():
			seen["asleep"] = true
	EventBus.time_advanced.connect(spy)
	_at(22)
	Rest.sleep_until(23 * 60)
	EventBus.time_advanced.disconnect(spy)
	assert_true(bool(seen["asleep"]), "пока идёт сон, слушатели часов видят, что герой спит")
	assert_false(Rest.is_asleep(), "проснулся")


func test_wake_event_interrupts_sleep() -> void:
	var knock := func(minute: int, _p: int) -> void:
		if minute == 2 * 60:
			EventBus.wake_requested.emit("стук в дверь")
	EventBus.time_advanced.connect(knock)
	_at(23)
	var report: Dictionary = Rest.sleep_until(8 * 60)
	EventBus.time_advanced.disconnect(knock)
	assert_eq(GameState.minute, 2 * 60, "проснулся на минуте события")
	assert_eq(str(report["interrupted"]), "стук в дверь")


func test_wake_request_outside_sleep_is_ignored() -> void:
	EventBus.wake_requested.emit("звонок")
	_at(22)
	assert_eq(str(Rest.sleep_until(23 * 60)["interrupted"]), "")


## Письмо `id` приходит через десять минут после начала. Возвращает, сколько минут прошло и что разбудило.
func _rest_with_mail(id: String, hour: int, mode: String) -> Array:
	_at(hour)
	var start: int = Clock.total_minutes()
	var post := func(_now: int, _passed: int) -> void:
		if Clock.total_minutes() == start + 10:
			Mailbox.deliver(id)
	EventBus.time_advanced.connect(post)
	var report: Dictionary = Rest.pass_time(60, mode)
	EventBus.time_advanced.disconnect(post)
	return [int(report["minutes"]), str(report["interrupted"])]


func test_only_important_mail_interrupts() -> void:
	for mode: String in [Rest.MODE_SLEEP, Rest.MODE_WAIT]:
		assert_eq(_rest_with_mail("mail_job_1", 14, mode), [10, "mail_job_1"], mode)
		assert_eq(_rest_with_mail("mail_job_1_done", 14, mode), [60, ""], "письмо об оплате: " + mode)
		assert_eq(_rest_with_mail("mail_reply_flyers", 14, mode), [60, ""], "отказ: " + mode)


func test_at_night_only_always_wakes_the_sleeper() -> void:
	assert_eq(_rest_with_mail("mail_job_5", 3, Rest.MODE_SLEEP), [60, ""])
	assert_eq(_rest_with_mail("mail_job_5", 3, Rest.MODE_WAIT), [10, "mail_job_5"], "не спит - видит сразу")
	assert_eq(_rest_with_mail("mail_job_6", 22, Rest.MODE_SLEEP), [10, "mail_job_6"])


func test_important_message_interrupts_sleep() -> void:
	_at(23)
	var ring := func(_now: int, _passed: int) -> void:
		if GameState.minute == 23 * 60 + 10:
			Messenger.deliver("msg_test_urgent")
	EventBus.time_advanced.connect(ring)
	var report: Dictionary = Rest.sleep_until(8 * 60)
	EventBus.time_advanced.disconnect(ring)
	assert_eq(int(report["minutes"]), 10)


## Сил нет совсем: письмо подняло бы героя только затем, чтобы он упал снова.
func test_mail_does_not_wake_after_passing_out() -> void:
	_at(14)
	Needs.set_energy(0.0)
	var post := func(now: int, _passed: int) -> void:
		if now == 14 * 60 + 10:
			Mailbox.deliver("mail_job_6")
	EventBus.time_advanced.connect(post)
	var report: Dictionary = Rest.sleep_until_rested()
	EventBus.time_advanced.disconnect(post)
	assert_gt(int(report["minutes"]), 10)
	assert_eq(str(report["interrupted"]), "")


func test_sleep_moves_trace_like_any_time() -> void:
	# Сон — обычное течение времени: всё, что слушает часы, видит каждую минуту.
	var count: Dictionary = {"n": 0}
	var spy := func(_m: int, passed: int) -> void: count["n"] += passed
	EventBus.time_advanced.connect(spy)
	_at(22)
	Rest.wait_until(23 * 60)
	EventBus.time_advanced.disconnect(spy)
	assert_eq(int(count["n"]), 60)


func test_parse_clock() -> void:
	assert_eq(Rest.parse_clock("08:00"), 480)
	assert_eq(Rest.parse_clock("23:59"), 1439)
	assert_eq(Rest.parse_clock("24:00"), -1)
	assert_eq(Rest.parse_clock("8"), -1)


func test_bed_console_command() -> void:
	_at(22)
	var text: String = DebugCommands.run("bed sleep 07:00")
	assert_string_contains(text, "прошло 540 мин")
	assert_eq(GameState.minute, 7 * 60)
	assert_string_contains(DebugCommands.run("bed nap 07:00"), "bed:")
	assert_string_contains(DebugCommands.run("bed wait 7"), "чч:мм")


func test_suggested_alarm_is_an_hour_ahead_by_day_and_morning_by_night() -> void:
	Needs.set_energy(80.0)
	for pair: Array in [[13 * 60 + 40, 14 * 60 + 40], [13 * 60 + 41, 14 * 60 + 45], [20 * 60 + 59, 22 * 60], [7 * 60, 8 * 60],
			[21 * 60, 8 * 60], [2 * 60, 8 * 60]]:
		Clock.set_time(2, int(pair[0]))
		assert_eq(Rest.suggested_alarm(Rest.MODE_SLEEP), int(pair[1]), str(pair))
	Clock.set_time(2, 23 * 60 + 30)
	assert_eq(Rest.suggested_alarm(Rest.MODE_WAIT), 30, "ждут на час и ночью")
	Clock.set_time(2, 18 * 60)
	Needs.set_energy(20.0)
	assert_eq(Rest.suggested_alarm(Rest.MODE_SLEEP), 8 * 60, "без сил — до утра")
