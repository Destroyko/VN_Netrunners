extends GutTest
## Переводы (docs/tech/localization.md): Loc переводит код и данные, сборщик шаблона находит
## тексты для игрока и пропускает сообщения разработчику.

var _locale: String
var _translation: Translation


func before_each() -> void:
	_locale = TranslationServer.get_locale()
	_translation = Translation.new()
	_translation.locale = "en"
	_translation.add_message("файл не найден: %s", "file not found: %s")
	_translation.add_message("терминал занят", "terminal busy")
	_translation.add_message("Блокнот", "Notepad")
	_translation.add_message("не найден", "not found")
	_translation.add_message("сб", "Sat")


func after_each() -> void:
	TranslationServer.remove_translation(_translation)
	Loc._loaded.erase("en")
	TranslationServer.set_locale(_locale)
	DataLoader.clear_cache()


func _switch_to_english() -> void:
	TranslationServer.add_translation(_translation)
	Loc._loaded["en"] = true
	TranslationServer.set_locale("en")


func test_source_language_returns_the_key() -> void:
	TranslationServer.set_locale("ru")
	assert_eq(Loc.t("терминал занят"), "терминал занят")


func test_translation_applies_before_formatting() -> void:
	_switch_to_english()
	assert_eq(Loc.t("файл не найден: %s") % "a.txt", "file not found: a.txt")
	assert_eq(Loc.t("нет такой строки"), "нет такой строки", "нет перевода — исходный текст")


func test_terminal_answer_is_translated() -> void:
	_switch_to_english()
	assert_eq(Loc.t(Terminal.BUSY_TEXT), "terminal busy")


func test_data_texts_are_translated_but_ids_and_notes_are_not() -> void:
	_switch_to_english()
	var data: Dictionary = {"id": "app_notes", "title": "Блокнот", "_note": "Блокнот",
		"list": ["Блокнот", "node_x"]}
	var got: Dictionary = Loc.translate_data(data) as Dictionary
	assert_eq(str(got["title"]), "Notepad")
	assert_eq(str(got["_note"]), "Блокнот", "заметки для людей не переводятся")
	assert_eq((got["list"] as Array)[0], "Notepad")
	assert_eq(str(got["id"]), "app_notes")


func test_without_translation_data_stays_as_is() -> void:
	TranslationServer.set_locale("ru")
	var data: Dictionary = {"title": "Блокнот"}
	assert_eq(str((Loc.translate_data(data) as Dictionary)["title"]), "Блокнот")


func test_source_text_is_cyrillic() -> void:
	assert_true(Loc.is_source_text("файл"))
	assert_false(Loc.is_source_text("node_home_pc"))
	assert_false(Loc.is_source_text("/home/downloads"))


func test_available_always_has_the_source_language() -> void:
	assert_true(Loc.available().has("ru"))


func test_language_names_are_in_their_own_language() -> void:
	assert_eq(Loc.language_name("ru"), "Русский")
	assert_eq(Loc.language_name("en"), "English")


func test_po_file_in_user_folder_is_picked_up() -> void:
	# Мододел кладёт translations/<язык>/game.po — язык появляется без сборки игры.
	var dir: String = "user://translations/xx"
	DirAccess.make_dir_recursive_absolute(dir)
	var file := FileAccess.open(dir.path_join("game.po"), FileAccess.WRITE)
	file.store_string("\n".join(["msgid \"\"", "msgstr \"\"", "\"Content-Type: text/plain; charset=UTF-8\\n\"", "",
		"msgid \"терминал занят\"", "msgstr \"xx busy\"", ""]))
	file.close()
	assert_true(Loc.available().has("xx"))
	Loc.set_language("xx")
	assert_eq(Loc.t("терминал занят"), "xx busy")
	Loc._loaded.erase("xx")
	DirAccess.remove_absolute(dir.path_join("game.po"))
	DirAccess.remove_absolute(dir)


func test_highlight_finds_translated_marks() -> void:
	# Подсветка ищет кусочки вывода — при другом языке их перевод.
	_switch_to_english()
	assert_eq(TerminalHighlight.role_of("file not found: a.txt"), "error")


func test_weekday_condition_matches_translated_data() -> void:
	# «сб» в данных переводится при чтении — условие сравнивает с переведённым днём.
	_switch_to_english()
	var today: String = Clock.WEEKDAYS[int(Clock.date_of(GameState.day)["weekday"])]
	var in_data: String = Loc.t(today)
	assert_true(Conditions.check({"weekday": in_data}))


# --- Сборщик шаблона ------------------------------------------------------------

func test_pot_takes_player_texts_and_skips_developer_messages() -> void:
	var pot := PotBuilder.new()
	pot.add_code("res://src/systems/x.gd", "\n".join([
		"# комментарий: \"не текст\"",
		"\tresult.add(Loc.t(\"файл не найден: %s\") % path)",
		"\tpush_error(\"сообщение разработчику\")",
		"\tvar id: String = \"node_home_pc\"",
		"\tresult.add(\"ok\")  # \"хвостовой комментарий\"",
	]))
	assert_true(pot.entries.has("файл не найден: %s"))
	assert_eq((pot.entries["файл не найден: %s"] as Array)[0], "res://src/systems/x.gd:2", "место строки")
	assert_false(pot.entries.has("сообщение разработчику"))
	assert_false(pot.entries.has("не текст"))
	assert_false(pot.entries.has("хвостовой комментарий"))
	assert_false(pot.entries.has("node_home_pc"))


func test_pot_skips_validators_and_debug_console() -> void:
	var pot := PotBuilder.new()
	pot.add_code("res://src/core/node_validator.gd", "x = \"ошибка в данных\"")
	pot.add_code("res://src/debug/debug_commands.gd", "x = \"команда консоли\"")
	assert_eq(pot.entries.size(), 0)


func test_pot_takes_data_texts_with_escapes() -> void:
	var pot := PotBuilder.new()
	pot.add_data("res://data/x.json", {"_note": "заметка", "text": "строка 1\n«строка» \"2\"", "id": "x"})
	assert_eq(pot.entries.size(), 1)
	assert_true(pot.entries.has("строка 1\\n«строка» \\\"2\\\""))
	assert_string_contains(pot.render(), "msgid \"строка 1\\n«строка» \\\"2\\\"\"")
