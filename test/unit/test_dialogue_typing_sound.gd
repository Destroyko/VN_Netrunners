extends GutTest
## Звук набора текста: на какие буквы приходится стук (docs/art/sound-list.md, «Звук текста»).


## Сколько стуков за всю строку, если буквы появляются по одной.
func _count(text: String, step: int) -> int:
	var total: int = 0
	for i: int in text.length():
		if DialogueTypingSound.crosses_tick(text, i, i + 1, step):
			total += 1
	return total


func test_every_fourth_letter_ticks() -> void:
	assert_eq(_count("абвгдежз", 4), 2, "первая и пятая")
	assert_eq(_count("а", 4), 1, "короткая реплика тоже слышна")


func test_spaces_and_marks_are_silent() -> void:
	assert_eq(_count("… ?!, —", 4), 0)
	assert_eq(_count("а б, в. г!", 4), 1, "знаки в счёт не идут")


func test_long_frame_catches_the_letter() -> void:
	assert_true(DialogueTypingSound.crosses_tick("абвгдежз", 1, 7, 4), "пятая буква внутри куска")
	assert_false(DialogueTypingSound.crosses_tick("абвгдежз", 1, 4, 4))


func test_fast_text_does_not_crackle() -> void:
	assert_eq(DialogueTypingSound.step_for(20.0), 4)
	assert_eq(DialogueTypingSound.step_for(40.0), 4)
	assert_eq(DialogueTypingSound.step_for(80.0), 8, "быстрый текст — не чаще 10 раз в секунду")
