extends GutTest
## Размытый экран своего ПК под разговором (docs/tech/dialogue-format.md, «Экран ПК под разговором»).

const DIALOGUE: String = "dlg_day2_job_search"
const DIR: String = "user://test_saves_pc_view"


func before_each() -> void:
	SaveSystem.dir = DIR
	GameState.reset()
	DialogueManager.clear()
	Clock.reset_pauses()
	PcView.show_view("")


func after_each() -> void:
	DialogueManager.clear()
	PcView.show_view("")
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR


func _go_to(node_id: String) -> void:
	while DialogueManager.current.node_id != node_id:
		DialogueManager.advance()


func test_page_follows_nodes_and_holds_between_them() -> void:
	DialogueManager.request(DIALOGUE)
	assert_false(PcView.visible, "первые мысли — в комнате")
	_go_to("l03")
	assert_eq(PcView.current_view(), PcViewPage.LIST)
	_go_to("l05")
	assert_eq(PcView.current_view(), PcViewPage.LIST, "держится, пока узел не сменит")
	_go_to("l20")
	assert_eq(PcView.current_view(), PcViewPage.INBOX)


func test_screen_leaves_after_the_dialogue() -> void:
	DialogueManager.request(DIALOGUE)
	_go_to("l22")
	DialogueManager.advance()
	await wait_seconds(DialogueSpriteSwap.EXIT_SECONDS + 0.2)
	assert_false(PcView.visible)


func test_save_in_the_middle_keeps_the_page() -> void:
	DialogueManager.request(DIALOGUE)
	_go_to("l10")
	SaveSystem.save(SaveSystem.SLOT_MANUAL)
	DialogueManager.drop()
	assert_false(PcView.visible)
	SaveSystem.load_slot(SaveSystem.SLOT_MANUAL)
	assert_eq(PcView.current_view(), PcViewPage.VACANCY)
	assert_true(PcView.is_settled(), "страница сразу в конечном виде")


func test_desk_shows_only_what_the_hero_can_use() -> void:
	assert_eq(Desktop.ready_apps(), PackedStringArray(["terminal", "files", "mail", "bank", "tasks", "messenger"]))
	GameState.set_var("pc.os", "hacker")
	assert_true(Desktop.ready_apps().has("map"), "карта сети — с хакерской ОС")
	GameState.set_flag(Gates.NEWS)
	assert_true(Desktop.ready_apps().has("news"))


func test_deleted_shortcut_stays_deleted() -> void:
	Desktop.ensure_shortcuts()
	var fs: Filesystem = Filesystem.for_node(Network.HOME_ID)
	fs.remove("/", str(Desktop.shortcut_apps()["bank"]), true, true)
	GameState.set_filesystem_state(Network.HOME_ID, fs.to_dict())
	assert_false(Desktop.ready_apps().has("bank"))
