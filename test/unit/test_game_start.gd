extends GutTest
## GameStart: одно начало новой игры для всех кнопок (найдено 17.11.2026: кнопка главного меню
## пропускала стартовые деньги и запуск первой подработки).


func after_each() -> void:
	DialogueManager.clear()
	GameState.reset()
	Clock.stop()


func test_new_game_gives_start_money_and_starts_the_prologue() -> void:
	GameStart.begin()
	assert_eq(GameState.money, 150, "стартовые деньги")
	assert_true(Clock.running, "время пошло")
	assert_true(DialogueManager.is_active(), "game_started: пролог")
	assert_eq(DialogueManager.current.id, "dlg_intro_pick", "пока сравниваем два пролога — выбор")
	assert_false(PcPower.is_on(), "старый ПК выключен")
	assert_eq(Room.os_level(), Terminal.OS_OLD)
	assert_false(Quests.is_active("side_first_job"), "подработку начнёт сюжет, не новая игра")
