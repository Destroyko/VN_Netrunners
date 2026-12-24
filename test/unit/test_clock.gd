extends GutTest
## Clock: движение времени и переход через полночь.

const TEST_DAY: int = 100  # короткий день, чтобы переходы было видно в тесте


func before_each() -> void:
	GameState.reset()
	Clock.configure({
		"minutes_per_day": TEST_DAY,
		"time_of_day_bounds": {"morning": 25, "day": 45, "evening": 70, "night": 90},
	})


func after_each() -> void:
	# Возвращаем настройки из balance.json, чтобы не влиять на другие тесты.
	Clock.reload_config()
	Clock.stop()
	Clock.resume("dialog")


func test_advance_moves_minutes() -> void:
	Clock.advance(30)
	assert_eq(GameState.minute, 30)
	assert_eq(GameState.day, 1, "день не сменился")


func test_advance_zero_or_negative_does_nothing() -> void:
	Clock.advance(0)
	Clock.advance(-10)
	assert_eq(GameState.minute, 0)


func test_midnight_starts_new_day() -> void:
	watch_signals(EventBus)
	Clock.advance(TEST_DAY + 20)
	assert_eq(GameState.day, 2)
	assert_eq(GameState.minute, 20)
	assert_signal_emitted_with_parameters(EventBus, "day_started", [2])


func test_long_action_can_cross_several_days() -> void:
	watch_signals(EventBus)
	Clock.advance(TEST_DAY * 3 + 5)
	assert_eq(GameState.day, 4, "брутфорс на несколько дней")
	assert_eq(GameState.minute, 5)
	assert_signal_emit_count(EventBus, "day_started", 3, "событие на каждый день")


func test_time_advanced_reports_spent_minutes() -> void:
	watch_signals(EventBus)
	Clock.advance(15)
	assert_signal_emitted_with_parameters(EventBus, "time_advanced", [15, 15])


func test_set_time_does_not_send_events() -> void:
	watch_signals(EventBus)
	Clock.set_time(5, 50)
	assert_eq(GameState.day, 5)
	assert_eq(GameState.minute, 50)
	assert_signal_not_emitted(EventBus, "day_started", "перевод времени — не событие игры")


func test_set_time_clamps_values() -> void:
	Clock.set_time(0, TEST_DAY + 500)
	assert_eq(GameState.day, 1, "день меньше первого невозможен")
	assert_eq(GameState.minute, TEST_DAY - 1)


func test_minutes_until_next_day() -> void:
	Clock.advance(40)
	assert_eq(Clock.minutes_until_next_day(), TEST_DAY - 40)


func test_time_of_day_segments() -> void:
	Clock.set_time(1, 10)
	assert_eq(Clock.time_of_day(), "night")
	Clock.set_time(1, 30)
	assert_eq(Clock.time_of_day(), "morning")
	Clock.set_time(1, 50)
	assert_eq(Clock.time_of_day(), "day")
	Clock.set_time(1, 75)
	assert_eq(Clock.time_of_day(), "evening")
	Clock.set_time(1, 95)
	assert_eq(Clock.time_of_day(), "night")


func test_hours_and_format_use_real_day_length() -> void:
	Clock.reload_config()  # 1440 минут в сутках
	Clock.set_time(3, 14 * 60 + 30)
	assert_eq(Clock.hour(), 14)
	assert_eq(Clock.minute_of_hour(), 30)
	assert_eq(Clock.format_time(), "День 3, 14:30")


# --- Ход в реальном времени ---------------------------------------------------

func test_time_does_not_run_until_the_game_starts() -> void:
	Clock.tick(60.0)
	assert_eq(GameState.minute, 0, "в меню и в тестах часы стоят")


func test_running_clock_counts_real_seconds() -> void:
	Clock.configure({"minutes_per_day": TEST_DAY, "real_seconds_per_minute": 4})
	Clock.start()
	Clock.tick(3.0)
	assert_eq(GameState.minute, 0, "минута ещё не набежала")
	Clock.tick(1.0)
	assert_eq(GameState.minute, 1)
	Clock.tick(8.5)
	assert_eq(GameState.minute, 3, "остаток секунд не теряется")


func test_dialog_pauses_the_clock() -> void:
	Clock.configure({"minutes_per_day": TEST_DAY, "real_seconds_per_minute": 4})
	Clock.start()
	Clock.pause("dialog")
	Clock.tick(40.0)
	assert_eq(GameState.minute, 0)
	Clock.resume("dialog")
	Clock.tick(4.0)
	assert_eq(GameState.minute, 1)


func test_program_minutes_run_faster_under_a_bar() -> void:
	Clock.configure({"minutes_per_day": TEST_DAY, "real_seconds_per_minute": 4, "program_speedup": 10, "program_min_minutes": 3})
	Clock.start()
	Clock.fast_forward(15)
	assert_true(Clock.is_fast_forwarding(), "rootstep на 15 минут — под полоской")
	assert_eq(GameState.minute, 0, "минуты ещё не прошли")
	Clock.tick(3.0)
	assert_eq(GameState.minute, 7, "×10: за 3 секунды — 7 минут")
	assert_almost_eq(Clock.fast_progress(), 7.5 / 15.0, 0.01, "с долей текущей минуты — плавно")
	Clock.tick(3.0)
	assert_eq(GameState.minute, 15, "отрезок программы не перескакивает дальше своих минут")
	assert_false(Clock.is_fast_forwarding())
	Clock.tick(4.0)
	assert_eq(GameState.minute, 16, "дальше — обычный темп")
	Clock.stop()


func test_short_actions_and_tests_spend_time_at_once() -> void:
	Clock.configure({"minutes_per_day": TEST_DAY, "program_min_minutes": 3})
	Clock.start()
	Clock.fast_forward(1)
	assert_eq(GameState.minute, 1, "короткое действие — сразу, без полоски")
	Clock.stop()
	Clock.fast_forward(15)
	assert_eq(GameState.minute, 16, "часы стоят (тесты) — тоже сразу")
	assert_false(Clock.is_fast_forwarding())


func test_progress_text_is_a_console_bar() -> void:
	assert_eq(TerminalView.progress_text(0.5), "[lb]############............[rb]  50%")


# --- Дата ------------------------------------------------------------------

func test_first_day_is_saturday_4_april() -> void:
	Clock.reload_config()
	assert_eq(Clock.format_date(1), "сб, 4 апреля")


func test_date_follows_day_counter_across_month() -> void:
	Clock.reload_config()
	assert_eq(Clock.format_date(7), "пт, 10 апреля", "аренда по пятницам — на 7-й день")
	assert_eq(Clock.format_date(28), "пт, 1 мая")


func test_format_now_has_date_and_time() -> void:
	Clock.reload_config()
	Clock.set_time(1, 14 * 60 + 30)
	assert_eq(Clock.format_now(), "сб, 4 апреля 14:30")


func test_shifted_moment_crosses_midnight_both_ways() -> void:
	Clock.set_time(1, 10)
	assert_eq(Clock.shifted(0), {"day": 1, "minute": 10})
	assert_eq(Clock.shifted(-30), {"day": 0, "minute": 80}, "западнее ещё вчера")
	Clock.set_time(3, 90)
	assert_eq(Clock.shifted(20), {"day": 4, "minute": 10})
