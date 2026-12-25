extends GutTest
## Диалоги (docs/tech/dialogue-format.md): разметка текста, ход диалога, выборы и развилки,
## время на паузе, журнал, цель квеста «поговорить», проверка данных. Диалог — dlg_test.


func before_each() -> void:
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()


func after_each() -> void:
	DialogueManager.clear()


# --- Текст ------------------------------------------------------------------------

func test_names_are_substituted() -> void:
	assert_eq(DialogueText.with_names("Я {name_roommate}."), "Я %s." % str(DataLoader.names()["name_roommate"]))


func test_hero_name_is_tinted_in_text() -> void:
	GameState.set_var("hero.name", "Ма[кс")
	var bb: String = DialogueText.to_bbcode("Ночи, {name_hero}. Это {name_roommate}.", "#111111", false, "#e3c07a")
	assert_string_contains(bb, "Ночи, [color=#e3c07a]Ма[lb]кс[/color]. Это ")
	assert_eq(bb.count("[color="), 1, "красится только имя героя")
	assert_eq(DialogueText.plain("Ночи, {name_hero}."), "Ночи, Ма[кс.", "без разметки — без границ")
	GameState.set_var("hero.name", "")


## Имена и названия красятся сами, в любом падеже; похожее слово и имя героя — нет.
func test_names_from_list_are_tinted_in_any_case() -> void:
	var line := func(text: String) -> String: return DialogueText.to_bbcode(text, "#111111", false, "#e3c07a")
	var person: String = "#" + GameTheme.color("person", "dialogue").to_html(false)
	assert_eq(line.call("Напиши Максу Миллеру, [он] ждёт."), "Напиши [color=%s]Максу Миллеру[/color], [lb]он[rb] ждёт." % person)
	assert_eq(line.call("Макс?"), "[color=%s]Макс[/color]?" % person)
	assert_eq(line.call("Максимум"), "Максимум")
	var company: String = "#" + GameTheme.color("company", "dialogue").to_html(false)
	assert_eq(line.call("В {name_company_1}."), "В [color=%s]%s[/color]." % [company, DataLoader.names()["name_company_1"]])
	assert_eq(DialogueText.to_bbcode("Макс"), "Макс", "справочник и окна ПК — без цвета")
	GameState.set_var("hero.name", "Макс")
	assert_eq(line.call("{name_hero}, это Макс."), "[color=#e3c07a]Макс[/color], это [color=%s]Макс[/color]." % person)
	GameState.set_var("hero.name", "")


## До знакомства имя цветом не выдаётся ни в окне, ни в истории.
func test_unknown_name_is_not_tinted() -> void:
	assert_eq(DialogueText.to_bbcode("{name_roommate}.", "#111111", false, "#e3c07a"), "Джейн.")
	CharacterNames.reveal("roommate")
	assert_eq(DialogueText.to_bbcode("{name_roommate}.", "#111111", false, "#e3c07a"), "[color=#b58fe0]Джейн[/color].")


## Каомодзи берут знаки из шрифта игры, а не системы: на другом компьютере вид тот же.
func test_kaomoji_glyphs_ship_with_game() -> void:
	for role: String in GameTheme.FONT_FILES:
		var chain: Array = [GameTheme.font(role)] + Array(GameTheme.font(role).fallbacks)
		var plain: FontFile = (GameTheme.font(role) as FontFile).duplicate() as FontFile
		plain.fallbacks = []
		assert_eq(GameTheme.font(role).get_height(20), plain.get_height(20), "строки не стали выше: " + role)
		for ch: String in "(￣▽￣;)〜¯\\_ツ/・ω╯°□︵┻━◕‿ಠʕᴥʔ≧◡≦ﾉヮ･ﾟ✧╥﹏":
			assert_true(chain.any(func(f: Font) -> bool: return f.has_char(ch.unicode_at(0))), "%s: %s" % [role, ch])


func test_terms_become_links_with_hint() -> void:
	var bb: String = DialogueText.to_bbcode("Запусти [[passhound]] на порт.")
	assert_string_contains(bb, "[url=term:passhound]passhound[/url]")
	assert_string_contains(DialogueText.hint("passhound"), "дамп")
	assert_eq(DialogueText.plain("Запусти [[passhound|программу]]."), "Запусти программу.")


func test_plain_square_brackets_are_not_markup() -> void:
	var bb: String = DialogueText.to_bbcode("Файл [важно].")
	assert_false(bb.contains("[важно]"), "скобки экранированы, а не приняты за тег")
	assert_eq(DialogueText.plain("Файл [важно]."), "Файл [важно].")


# --- Ход диалога ----------------------------------------------------------------------

func test_dialogue_runs_through_choice_to_end() -> void:
	assert_true(Effects.apply({"start_dialogue": "dlg_test"}))
	assert_true(DialogueManager.is_active())
	assert_true(Clock.is_paused(), "в диалоге время стоит")
	assert_eq(DialogueManager.current.node_id, "hello")
	DialogueManager.advance()
	assert_eq(DialogueManager.current.node_id, "ask")
	DialogueManager.advance()
	assert_eq(DialogueManager.current.node_id, "ask", "у узла с выборами клик не продвигает")
	assert_true(DialogueManager.choose(0))
	assert_eq(DialogueManager.current.node_id, "more")
	assert_true(GameState.has_flag("world.test_dialogue_more"), "эффект узла")
	DialogueManager.advance()  # bye
	DialogueManager.advance()  # narr
	DialogueManager.advance()  # конец
	assert_false(DialogueManager.is_active())
	assert_false(Clock.is_paused(), "диалог кончился — время пошло")


func test_choice_effects_apply() -> void:
	DialogueManager.request("dlg_test")
	DialogueManager.advance()
	DialogueManager.choose(1)
	assert_eq(int(GameState.get_var_or("rep.roommate", 0)), -1)


func test_hidden_choice_needs_its_condition() -> void:
	var run := DialogueRun.new()
	run._def = {"start": "a", "nodes": {"a": {"text": "?", "choices": [
		{"text": "всегда", "next": "a"}, {"text": "по флагу", "next": "a", "requires": [{"flag": "world.x"}]}]}}}
	run._enter("a")
	assert_eq(run.choices().size(), 1)
	GameState.set_flag("world.x")
	assert_eq(run.choices().size(), 2)


func test_branch_picks_first_matching() -> void:
	var run := DialogueRun.new()
	run._def = {"start": "b", "nodes": {
		"b": {"branch": [{"requires": [{"flag": "world.y"}], "next": "yes"}, {"next": "no"}]},
		"yes": {"text": "да", "end": true}, "no": {"text": "нет", "end": true}}}
	run._enter("b")
	assert_eq(run.node_id, "no")
	GameState.set_flag("world.y")
	run._enter("b")
	assert_eq(run.node_id, "yes")


func test_second_dialogue_waits_in_queue() -> void:
	DialogueManager.request("dlg_test")
	DialogueManager.request("dlg_test")
	for i: int in 3:
		DialogueManager.advance()
	DialogueManager.choose(1)
	DialogueManager.advance()
	DialogueManager.advance()
	assert_true(DialogueManager.is_active(), "первый кончился — начался следующий из очереди")
	assert_eq(DialogueManager.current.node_id, "hello")


func test_journal_keeps_lines_and_choices() -> void:
	DialogueManager.request("dlg_test")
	DialogueManager.advance()
	DialogueManager.choose(1)
	var journal: Array = DialogueRun.journal()
	assert_eq(str(journal[0]["speaker"]), "roommate")
	assert_true(bool(journal[2]["choice"]), "выбор игрока — в журнале")
	assert_false(str(journal[1]["text"]).contains("[["), "разметки в журнале нет")
	var saved: Dictionary = GameState.to_dict()
	GameState.reset()
	GameState.from_dict(saved)
	assert_eq(DialogueRun.journal().size(), journal.size(), "журнал — в сейве")


func test_unknown_dialogue_is_refused() -> void:
	assert_false(DialogueManager.request("dlg_ghost"))
	assert_push_error_count(1)


# --- Квест «поговорить» ---------------------------------------------------------------

func test_talk_objective_closes_when_dialogue_ends() -> void:
	var objective: Dictionary = {"type": "talk", "dialogue": "dlg_test"}
	assert_true(QuestObjectives.matches(objective, {"event": "dialogue_ended", "dialogue": "dlg_test"}))
	assert_false(QuestObjectives.matches(objective, {"event": "dialogue_ended", "dialogue": "dlg_other"}))


# --- Проверка данных -------------------------------------------------------------------

func test_validator_catches_broken_dialogues() -> void:
	var v := DialogueValidator.new()
	v.validate({
		"dlg_bad": {"id": "dlg_bad", "start": "a", "nodes": {
			"a": {"speaker": "ghost", "emotion": "rage", "text": "[[nope]]", "next": "zzz"},
			"b": {"text": "два выхода", "next": "a", "end": true},
		}},
		"talk_x": {"id": "talk_x", "start": "q", "nodes": {}},
	}, DataLoader.characters(), DataLoader.notes())
	var text: String = "\n".join(v.errors)
	assert_string_contains(text, "неизвестный говорящий")
	assert_string_contains(text, "неизвестная эмоция")
	assert_string_contains(text, "несуществующий узел 'zzz'")
	assert_string_contains(text, "ровно одно")
	assert_string_contains(text, "статьи 'nope'")
	assert_string_contains(text, "должен начинаться с 'dlg_'")
	assert_string_contains("\n".join(v.warnings), "недостижим")


func test_real_dialogues_are_valid() -> void:
	var v := DialogueValidator.new()
	v.validate(DataLoader.dialogues(), DataLoader.characters(), DataLoader.notes())
	assert_eq(v.errors.size(), 0, "\n".join(v.errors))


# --- Настройки ------------------------------------------------------------------------

func test_text_speed_is_saved_in_settings() -> void:
	var path: String = "user://test_settings_text.cfg"
	var settings := AppSettings.new()
	settings.text_speed = 80.0
	settings.save_to(path)
	var loaded := AppSettings.new()
	loaded.load_from(path)
	assert_eq(loaded.text_speed, 80.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# --- Узлы новеллы (решено 12.12.2026) --------------------------------------------

func test_name_input_rules() -> void:
	assert_eq(str(DialogueInput.clean("  анна ")["value"]), "Анна", "края обрезаны, первая заглавная")
	assert_true(bool(DialogueInput.clean("Mary-Jane")["ok"]), "дефис можно")
	assert_true(bool(DialogueInput.clean("Ли Мин")["ok"]), "пробел можно")
	assert_false(bool(DialogueInput.clean("")["ok"]), "пустое не проходит")
	assert_false(bool(DialogueInput.clean("A")["ok"]), "меньше двух")
	assert_false(bool(DialogueInput.clean("Абвгдежзийклмнопр")["ok"]), "больше шестнадцати")
	assert_false(bool(DialogueInput.clean("R2D2")["ok"]), "цифры нельзя")


func test_novel_dialogue_background_input_and_fade() -> void:
	DialogueManager.request("dlg_test_novel")
	var run: DialogueRun = DialogueManager.current
	assert_eq(run.background, "res://assets/backgrounds/intro/bg_ward_talk.png", "свой фон")
	DialogueManager.advance()
	assert_true(run.has_input(), "узел ввода")
	DialogueManager.advance()
	assert_eq(run.node_id, "ask_name", "без ввода дальше не идёт")
	assert_ne(DialogueManager.submit("7"), "", "неверное — отказ с причиной")
	assert_eq(DialogueManager.submit(" вера "), "")
	assert_eq(str(GameState.get_var_or("hero.name", "")), "Вера")
	assert_eq(run.node_id, "greet")
	assert_eq(DialogueText.with_names("{name_hero}"), "Вера", "имя подставляется в тексты")
	assert_eq(run.background, "res://assets/backgrounds/intro/bg_ward_talk.png", "фон держится")
	var before: int = GameState.minute
	DialogueManager.advance()
	assert_eq(run.node_id, "later")
	assert_eq(GameState.minute, before + 90, "затемнение проматывает часы")
	DialogueManager.advance()
	assert_eq(run.background, "", "пустой image — снова сцена")


func test_call_dialogue_is_marked() -> void:
	DialogueManager.request("dlg_test_call")
	assert_true(DialogueManager.current.is_call())


func test_validator_checks_input_and_image() -> void:
	var v := DialogueValidator.new()
	v.validate({"dlg_x": {"id": "dlg_x", "start": "a", "nodes": {
		"a": {"text": "?", "input": {"var": "story.secret"}, "next": "b"},
		"b": {"image": "res://nope.png", "text": "!", "end": true},
	}}}, DataLoader.characters(), DataLoader.notes())
	assert_string_contains("\n".join(v.errors), "у input нужна переменная")
	assert_string_contains("\n".join(v.warnings), "нет картинки фона")


# --- Кто в кадре и его спрайт ------------------------------------------------------------

func test_stage_keeps_last_speaker_and_sticky_look() -> void:
	DialogueManager.request("dlg_test")
	var run: DialogueRun = DialogueManager.current
	assert_eq(run.stage, "roommate")
	assert_eq(run.look(), {"pose": "calm", "emotion": "smile"}, "поза по умолчанию, эмоция из узла")
	DialogueManager.advance()  # ask: neutral
	DialogueManager.choose(0)  # more: serious, cross
	assert_eq(run.look(), {"pose": "cross", "emotion": "serious"})
	DialogueManager.advance()  # bye: мысль героя
	assert_eq(run.stage, "roommate", "на мысли героя собеседник остаётся в кадре")
	assert_eq(run.look(), {"pose": "cross", "emotion": "serious"}, "поза и эмоция держатся")
	DialogueManager.advance()  # narr: автор
	assert_eq(run.stage, "roommate", "и на тексте автора")


func test_sprite_path_falls_back_to_calm_and_neutral() -> void:
	var have: Array = ["res://assets/portraits/chr_x_outdoor_calm_smile.png", "res://assets/portraits/chr_x_home_calm_neutral.png"]
	var exists := func(p: String) -> bool: return have.has(p)
	assert_eq(DialogueSprite.path("x", "outdoor", "cross", "smile", exists), have[0], "позы нет в наряде — спокойная")
	assert_eq(DialogueSprite.path("x", "", "hold", "serious", exists), have[1], "наряд по умолчанию, нейтральная")
	assert_eq(DialogueSprite.path("x", "outdoor", "calm", "serious", exists), "", "нет ни своей, ни нейтральной — плашка")
	assert_eq(DialogueSprite.path("", "home", "calm", "smile", exists), "")


func test_talk_sprite_is_pair_of_found_one() -> void:
	var have: Array = ["res://assets/portraits/chr_x_home_calm_smile_talk.png"]
	var exists := func(p: String) -> bool: return have.has(p)
	assert_eq(DialogueSprite.talk_path("res://assets/portraits/chr_x_home_calm_smile.png", exists), have[0])
	assert_eq(DialogueSprite.talk_path("res://assets/portraits/chr_x_home_calm_surprise.png", exists), "",
		"пары нет (удивление) — обычный кадр")
	assert_eq(DialogueSprite.talk_path("", exists), "")


func test_only_stage_character_speaking_aloud_opens_mouth() -> void:
	assert_true(DialogueSprite.speaks("roommate", {"speaker": "roommate"}, false))
	assert_false(DialogueSprite.speaks("roommate", {"speaker": "hero"}, false), "говорит герой — молчит")
	assert_false(DialogueSprite.speaks("roommate", {"speaker": "roommate", "thought": true}, false), "мысль")
	assert_false(DialogueSprite.speaks("roommate", {"speaker": "roommate"}, true), "звонок — её не видно")
	assert_false(DialogueSprite.speaks("roommate", {}, false), "авторский текст")
	assert_false(DialogueSprite.speaks("", {"speaker": ""}, false))


func test_sprite_tone_is_half_strength() -> void:
	var balance: Dictionary = {"dialogue_sprite_tone": {"strength": 0.5, "night": [0.7, 0.72, 0.84]}}
	assert_eq(DialogueSprite.tone("day", balance), Color.WHITE, "днём без тона")
	assert_almost_eq(DialogueSprite.tone("night", balance).r, 0.85, 0.001)

