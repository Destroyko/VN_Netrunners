extends GutTest
## Скрытое имя до знакомства (docs/tech/dialogue-format.md, «Персонажи»): «???», эффект reveal_name,
## журнал помнит подпись на момент реплики.

const WHO: String = "test_stranger"


func before_each() -> void:
	GameState.reset()


func after_each() -> void:
	DialogueManager.clear()


func test_hidden_until_revealed() -> void:
	assert_false(CharacterNames.is_known(WHO))
	assert_eq(CharacterNames.display(WHO), "???")
	assert_true(Effects.apply({"reveal_name": WHO}))
	assert_true(CharacterNames.is_known(WHO))
	assert_eq(CharacterNames.display(WHO), "Сосед снизу")


func test_character_without_hidden_name_is_known() -> void:
	assert_true(CharacterNames.is_known("landlord"))
	assert_false(CharacterNames.display("landlord").contains("{"), "подстановка имени")


func test_dialogue_reveals_name_and_journal_keeps_old_caption() -> void:
	DialogueManager.request("dlg_test_stranger")
	assert_eq(CharacterNames.display(WHO), "???")
	DialogueManager.advance()  # hero
	DialogueManager.advance()  # intro: reveal_name
	assert_eq(CharacterNames.display(WHO), "Сосед снизу")
	var names: Array = DialogueRun.journal().filter(func(e: Dictionary) -> bool: return str(e["speaker"]) == WHO).map(func(e: Dictionary) -> String: return str(e["name"]))
	assert_eq(names, ["???", "Сосед снизу"], "первая строка — до знакомства")


func test_messenger_uses_the_same_caption() -> void:
	assert_eq(MessagesApp.name_of(WHO), "???")
	CharacterNames.reveal(WHO)
	assert_eq(MessagesApp.name_of(WHO), "Сосед снизу")


func test_hero_is_you_until_the_name_is_entered() -> void:
	assert_eq(CharacterNames.display("hero"), "Вы")
	GameState.set_var("hero.name", "Макс")
	assert_eq(CharacterNames.display("hero"), "Макс")


func test_validator_knows_the_effect() -> void:
	assert_true(Effects.is_known("reveal_name"))


func test_dialogue_window_shows_hidden_caption() -> void:
	DialogueManager.request("dlg_test_stranger")
	assert_eq(DialogueOverlay.speaker_text(), "???")
	DialogueManager.advance()
	DialogueManager.advance()
	assert_eq(DialogueOverlay.speaker_text(), "Сосед снизу")
	DialogueOverlay.toggle_journal()
	assert_string_contains(DialogueOverlay.journal_text(), "???: Это вы шумите по ночам?")
	DialogueOverlay.toggle_journal()
