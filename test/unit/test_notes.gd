extends GutTest
## Notes: справочник — откуда берутся статьи, что видно игроку, поиск (docs/gameplay/notebook.md).

## Пробные статьи: настоящие тексты пишутся отдельно.
const SAMPLE: Dictionary = {
	"remote": {"id": "remote", "title": "Удалённый компьютер", "hint": "Чужой компьютер.", "section": "network",
		"text": "Откройте [[terminal|терминал]] и введите [[cmd_connect]]. Отключиться: [[cmd_dc]]."},
	"terminal": {"id": "terminal", "title": "Терминал", "hint": "Окно с командами.", "section": "computer"},
	"secret": {"id": "secret", "title": "Тайна терминала", "hint": "Рано.", "section": "people"},
	"commands": {"id": "commands", "title": "Команды терминала", "hint": "Что можно набрать.", "section": "computer",
		"groups": [{"title": "Подключение", "commands": ["cmd_connect", "cmd_dc"]}, {"title": "Навигация", "commands": ["cmd_ls", "cmd_cd"]}]},
}


func before_each() -> void:
	GameState.reset()
	DataLoader.clear_cache()
	DataLoader._cache["@notes"] = SAMPLE.duplicate(true)


func after_each() -> void:
	DataLoader.clear_cache()
	DialogueManager.clear()


func test_effect_adds_one_or_several_notes_once() -> void:
	assert_true(Effects.apply({"add_note": "terminal"}))
	assert_true(Effects.apply({"add_note": ["terminal", "cmd_dc"]}))
	assert_eq(Notes.known(), PackedStringArray(["terminal", "commands"]))
	assert_eq(Notes.unread_count(), 2)


func test_unknown_note_is_refused() -> void:
	assert_false(Effects.apply({"add_note": "ghost"}))
	assert_push_error_count(1)
	assert_eq(Notes.known().size(), 0)


func test_command_note_comes_from_terminal_help() -> void:
	var note: Dictionary = Notes.definition("cmd_connect")
	assert_eq(str(note["title"]), "connect")
	assert_eq(str(note["syntax"]), str((TerminalHelp.COMMANDS["connect"] as Array)[0]))
	assert_eq(str(note["hint"]), "Подключиться к узлу.")
	assert_false(Notes.exists("cmd_ghost"))


func test_opening_a_note_reads_it_and_brings_linked_ones() -> void:
	Notes.add("remote")
	assert_true(Notes.open("remote"))
	assert_true(Notes.is_read("remote"))
	assert_eq(Notes.known(), PackedStringArray(["remote", "terminal", "commands"]))
	assert_false(Notes.is_read("cmd_dc"), "по ссылке пришла, но ещё не прочитана")


func test_unseen_note_cannot_be_opened_or_found() -> void:
	Notes.add("terminal")
	assert_false(Notes.open("secret"))
	assert_eq(_found("терминал"), ["terminal"])
	assert_eq(Notes.sections().size(), 1, "пустых разделов нет: их названия — подсказка о будущем")


func test_filter_ignores_case_and_yo() -> void:
	for id: String in ["remote", "terminal"]:
		Notes.add(id)
	assert_eq(_found("ТЕРМИНАЛ"), ["terminal", "remote"], "по тексту статьи тоже")
	assert_eq(_found("удаленный"), ["remote"])
	assert_eq(_found("ничего такого"), [])


func test_filter_narrows_from_the_first_letter() -> void:
	for id: String in ["remote", "terminal", "cmd_dc", "cmd_cd"]:
		Notes.add(id)
	assert_eq(_found("т"), ["commands", "terminal", "remote"], "буква есть в этих названиях")
	assert_eq(_found("d"), ["commands"], "короткое слово — только по названию: в тексте remote есть dc")
	assert_eq(_found("dc"), ["commands"])


func test_commands_share_one_article() -> void:
	assert_true(Notes.add("cmd_dc"))
	assert_false(Notes.add("cmd_connect"), "статья одна на все команды")
	assert_eq(Notes.unread_count(), 1)
	assert_true(Notes.open("cmd_ls"))
	assert_eq(Notes.unread_count(), 0)
	assert_eq(DialogueText.hint("cmd_dc"), "Разорвать соединение.", "подсказка у команды своя")


func test_search_leads_to_the_command() -> void:
	assert_eq(Notes.find_command("cd"), "cmd_cd")
	assert_eq(Notes.find_command("C"), "cmd_connect", "начало имени раньше середины")
	assert_eq(Notes.find_command("соединение"), "cmd_dc", "и по описанию")
	assert_eq(Notes.find_command("rm"), "", "этой команды в статье нет")
	assert_eq(Notes.find_command(""), "")


## Что осталось в списке при запросе, сверху вниз.
func _found(query: String) -> Array:
	var result: Array = []
	for section: Dictionary in Notes.sections(query):
		result.append_array(section["notes"] as Array)
	return result


func test_term_in_a_shown_line_adds_the_note() -> void:
	DataLoader._cache["res://data/dialogues/dlg_test.json"] = {"id": "dlg_test", "start": "a", "nodes": {
		"a": {"speaker": "hero", "text": "Открой [[terminal]].", "next": "b"},
		"b": {"speaker": "hero", "text": "И [[remote]].", "end": true}}}
	DialogueManager.request("dlg_test")
	assert_eq(Notes.known(), PackedStringArray(["terminal"]), "вторую реплику игрок ещё не видел")
	DialogueManager.advance()
	assert_true(Notes.is_known("remote"))


func test_memo_in_a_letter_opens_notes_and_is_not_a_file() -> void:
	DataLoader._cache["res://data/mail/mail_test_order.json"] = {"id": "mail_test_order", "from": "a@b", "subject": "s", "body": "b",
		"attachments": [{"name": "Памятка", "notes": ["remote", "cmd_ls"]}, {"name": "a.txt", "text": "x"}]}
	Mailbox.deliver("mail_test_order")
	var uid: String = str(Mailbox.inbox()[0]["uid"])
	assert_eq(Notes.known().size(), 0, "письмо пришло, памятку ещё не открыли")
	assert_eq(Mailbox.save_attachment(uid, 0), "")
	assert_eq(Mailbox.open_memo(uid, 1), "", "обычный файл — не памятка")
	assert_eq(Mailbox.open_memo(uid, 0), "remote")
	assert_eq(Notes.known(), PackedStringArray(["remote", "commands"]))


func test_known_notes_survive_a_save() -> void:
	Notes.add("terminal")
	Notes.open("terminal")
	var state: Variant = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	GameState.reset()
	GameState.from_dict(state as Dictionary)
	assert_true(Notes.is_read("terminal"))


func test_note_missing_from_data_is_skipped() -> void:
	GameState.set_var(Notes.VAR_KNOWN, {"gone": false, "terminal": false})
	assert_eq(Notes.known(), PackedStringArray(["terminal"]))
	assert_eq(Notes.unread_count(), 1)
