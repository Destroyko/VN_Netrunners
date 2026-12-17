extends GutTest
## Панель режиссёра в окне диалога: видна только в режиме `direct`, миниатюры поза × эмоция, клик
## меняет спрайт и пишет в файл (копия в user://).

const DIR: String = "user://director_panel_test"


func before_each() -> void:
	GameState.reset()
	DirAccess.make_dir_recursive_absolute(DIR)
	var copy := FileAccess.open(DIR.path_join("dlg_test.json"), FileAccess.WRITE)
	copy.store_string(FileAccess.get_file_as_string("res://data/dialogues/dlg_test.json"))
	copy.close()
	DialogueDirector.dir_override = DIR


func after_each() -> void:
	DialogueDirector.dir_override = ""
	DialogueManager.clear()


func _panel() -> DirectorPanel:
	return DialogueOverlay.find_child("DirectorPanel", true, false) as DirectorPanel


func test_panel_only_in_director_mode() -> void:
	DialogueManager.request("dlg_test")
	assert_false(_panel().visible, "в обычном диалоге панели нет")
	DialogueManager.clear()
	DialogueManager.direct("dlg_test")
	assert_true(_panel().visible)


func test_grid_has_every_pose_and_emotion() -> void:
	DialogueManager.direct("dlg_test")
	var grid: GridContainer = _panel().find_child("Grid", true, false) as GridContainer
	await wait_frames(1)
	var thumbs: int = grid.get_children().filter(func(c: Node) -> bool: return c is Button).size()
	assert_eq(thumbs, DialogueValidator.POSES.size() * DialogueValidator.EMOTIONS.size())
	var current: Button = grid.get_node("Look_calm_smile") as Button
	assert_true(current.button_pressed, "отмечено то, что сейчас на спрайте")


func test_click_on_thumb_changes_the_look() -> void:
	DialogueManager.direct("dlg_test")
	_panel().pick("cross", "serious")
	assert_eq(DialogueManager.current.look(), {"pose": "cross", "emotion": "serious"})
	var nodes: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("dlg_test.json"))) as Dictionary)["nodes"] as Dictionary
	assert_eq(str((nodes["hello"] as Dictionary)["emotion"]), "serious")


func test_back_button_goes_to_previous_line() -> void:
	DialogueManager.direct("dlg_test")
	var back: Button = _panel().find_child("Back", true, false) as Button
	assert_true(back.disabled)
	DialogueManager.advance()
	assert_false(back.disabled)
	back.pressed.emit()
	assert_eq(DialogueManager.current.node_id, "hello")
