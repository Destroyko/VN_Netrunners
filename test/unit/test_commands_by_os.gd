extends GutTest
## Обычная ОС: в терминале только разрешённый набор (багрепорт 25.12.2026: работали `scan` и `probe`).
## Проверяются все команды справки и все программы из данных, по одной.

## Меняется осознанно: новая команда здесь сама не появится.
const ALLOWED: PackedStringArray = ["cat", "cd", "clear", "connect", "cp", "dc", "edit", "get", "help", "history", "ls",
	"mkdir", "mv", "put", "pwd", "reboot", "rm"]

var t: Terminal


func before_each() -> void:
	GameState.reset()
	Clock.set_time(1, 12 * 60)
	for id: String in Programs.ids():
		GameState.set_flag(Programs.flag_for(id))
	t = Terminal.new()


func _all() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray(TerminalHelp.COMMANDS.keys())
	names.append_array(Programs.ids())
	return names


func _unknown(name: String) -> String:
	return "команда не найдена: %s" % name


func test_only_the_allowed_set_runs_on_the_normal_os() -> void:
	for name: String in _all():
		if name == "reboot":
			continue
		var answer: String = t.execute(name).text()
		if ALLOWED.has(name):
			assert_false(answer.contains("команда не найдена"), name)
		else:
			assert_eq(answer, _unknown(name), "как любое неизвестное слово")


func test_the_same_on_a_remote_pc_and_at_its_door() -> void:
	Effects.apply({"reveal_node": {"node": "node_training_pc", "open": ["svc_login"], "user": "dana", "password": "harbor27"}})
	t.execute("connect 10.0.0.7")
	for name: String in ["probe", "passhound", "run", "nodes"]:
		assert_false(t.login_pending() and t.execute(name).text().contains("ПОРТ"), name)
	t.execute("connect 10.0.0.7")
	t.execute("harbor27")
	assert_true(t.is_remote())
	for name: String in _all():
		if not ALLOWED.has(name):
			assert_eq(t.execute(name).text(), _unknown(name))


func test_help_and_tab_do_not_mention_the_rest() -> void:
	var listed: String = t.execute("help").text()
	var by_tab: PackedStringArray = Autocomplete.complete("", t)["options"]
	for name: String in _all():
		if ALLOWED.has(name):
			assert_has(by_tab, name)
			continue
		assert_does_not_have(by_tab, name)
		assert_eq(t.execute("help " + name).text(), _unknown(name))
		assert_false(RegEx.create_from_string("(?m)^%s " % name).search(listed) != null, name)
	assert_eq((Autocomplete.complete("probe ", t)["options"] as PackedStringArray).size(), 0)
	assert_eq((Autocomplete.complete("run ", t)["options"] as PackedStringArray).size(), 0)


func test_hacker_os_has_everything() -> void:
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_HACKER)
	GameState.set_flag(Gates.AUTOCRACK)
	for name: String in _all():
		if name != "reboot":
			assert_false(t.execute(name).text().contains("команда не найдена"), name)
