extends GutTest
## Режиссёр диалогов (docs/tech/dialogue-format.md, «Режиссёр диалогов»): прогон без последствий,
## шаг назад, «липкие» поля, запись в файл диалога (в копию в user://).

const DIR: String = "user://director_test"
const SOURCE: String = "res://data/dialogues/dlg_test.json"


func before_each() -> void:
	GameState.reset()
	DirAccess.make_dir_recursive_absolute(DIR)
	var copy := FileAccess.open(DIR.path_join("dlg_test.json"), FileAccess.WRITE)
	copy.store_string(FileAccess.get_file_as_string(SOURCE))
	copy.close()
	DialogueDirector.dir_override = DIR


func after_each() -> void:
	DialogueDirector.dir_override = ""
	DialogueManager.clear()


func _copy() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("dlg_test.json"))) as Dictionary


func test_new_field_goes_right_after_speaker() -> void:
	var node: Dictionary = DialogueDirector.with_field({"speaker": "x", "text": "t"}, "pose", "cross")
	assert_eq(node.keys(), ["speaker", "pose", "text"])
	assert_eq(DialogueDirector.with_field(node, "pose", "").keys(), ["speaker", "text"], "пусто — поля нет")


func test_outfits_from_sprite_files() -> void:
	var files := PackedStringArray(["chr_a_home_calm_neutral.png", "chr_a_outdoor_calm_smile.png", "chr_b_home_calm_neutral.png", "chr_a_home_calm_neutral.png.import"])
	assert_eq(DialogueDirector.outfits("a", files), PackedStringArray(["home", "outdoor"]))


func test_directing_has_no_consequences_and_shows_all_choices() -> void:
	assert_true(DialogueManager.direct("dlg_test"))
	var run: DialogueRun = DialogueManager.current
	assert_true(run.directing)
	DialogueManager.advance()
	assert_eq(run.node_id, "ask")
	DialogueManager.choose(0)
	assert_eq(run.node_id, "more")
	assert_false(GameState.has_flag("world.test_dialogue_more"), "эффекты узла не применяются")
	assert_true(DialogueRun.journal().is_empty(), "журнал не пишется")


func test_back_restores_the_previous_line_and_look() -> void:
	DialogueManager.direct("dlg_test")
	var run: DialogueRun = DialogueManager.current
	assert_false(run.can_go_back())
	DialogueManager.advance()
	assert_eq(run.look()["emotion"], "neutral")
	DialogueManager.back()
	assert_eq(run.node_id, "hello")
	assert_eq(run.look()["emotion"], "smile")


func test_pick_writes_only_what_changes() -> void:
	DialogueManager.direct("dlg_test")
	DialogueManager.advance()  # ask: держится smile от hello, в узле — neutral
	var run: DialogueRun = DialogueManager.current
	assert_eq(run.inherited_look(), {"pose": "calm", "emotion": "smile"})
	assert_eq(DialogueManager.direct_look("hold", "smile"), "")
	var ask: Dictionary = (_copy()["nodes"] as Dictionary)["ask"] as Dictionary
	assert_eq(str(ask.get("pose")), "hold", "новая поза — в узел")
	assert_false(ask.has("emotion"), "эмоция совпала с той, что держится, — поля нет")
	assert_eq(run.look(), {"pose": "hold", "emotion": "smile"})
	assert_eq(ask.keys()[0], "speaker")
	assert_eq(ask.keys()[1], "pose", "сразу за speaker")


func test_pick_keeps_the_rest_of_the_file() -> void:
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE)) as Dictionary
	DialogueManager.direct("dlg_test")
	DialogueManager.direct_look("cross", "smile")
	var after: Dictionary = _copy()
	var hello: Dictionary = (after["nodes"] as Dictionary)["hello"] as Dictionary
	assert_eq(str(hello["pose"]), "cross")
	(after["nodes"] as Dictionary)["hello"] = (before["nodes"] as Dictionary)["hello"]
	assert_eq(after, before, "остальной файл не тронут")
	assert_false(FileAccess.get_file_as_string(DIR.path_join("dlg_test.json")).contains(".0"), "целые без .0")


func test_normal_run_is_not_directing() -> void:
	DialogueManager.request("dlg_test")
	assert_false(DialogueManager.is_directing())
	assert_ne(DialogueManager.direct_look("cross", "smile"), "", "вне режиссёра не пишет")
