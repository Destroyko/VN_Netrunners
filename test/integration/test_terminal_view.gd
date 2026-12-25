extends GutTest
## Окно терминала: заставка, ввод, вывод, история, автодополнение, трейс.
## Правила терминала проверяют свои тесты; здесь — что окно их показывает и передаёт команды.

var desktop: Desktop
var view: TerminalView


func before_each() -> void:
	GameState.reset()
	Clock.set_time(1, 12 * 60)
	var scene: PackedScene = load(Screens.DESKTOP) as PackedScene
	desktop = scene.instantiate() as Desktop
	add_child_autofree(desktop)
	await wait_frames(2)
	view = desktop.open_app("terminal").body.get_child(0) as TerminalView
	await wait_frames(1)


func test_terminal_opens_with_the_os_banner() -> void:
	assert_not_null(view)
	assert_string_contains(view.output_text(), "ядро", "заставка с версией ОС, как у настоящей консоли")
	assert_string_contains(view.output_text(), "help <команда>", "заставка подсказывает справку (вычитка 25.11.2026)")


func test_command_is_echoed_and_answered() -> void:
	view.submit("pwd")
	var text: String = view.output_text()
	assert_string_contains(text, "home:/home$ pwd")
	assert_string_contains(text, "/home")


func test_unknown_command_is_reported() -> void:
	view.submit("abracadabra")
	assert_string_contains(view.output_text(), "abracadabra")


func test_terminal_is_a_single_screen_without_side_panels() -> void:
	assert_eq(view.find_children("*", "ItemList", true, false).size(), 0)


func test_entry_has_no_context_menu() -> void:
	assert_false(view.entry().context_menu_enabled)


func test_banner_follows_the_os_level() -> void:
	GameState.set_var(Terminal.VAR_OS, Terminal.OS_OLD)
	assert_string_contains("
".join(desktop.terminal.banner()), "i686")


func test_question_is_shown_and_answered() -> void:
	view.submit("rm /sys/theme.sys")
	assert_string_contains(view.output_text(), "(y/n)")
	view.submit("n")
	assert_string_contains(view.output_text(), "отменено")


func test_clear_wipes_the_screen() -> void:
	view.submit("pwd")
	view.submit("clear")
	assert_false(view.output_text().contains("home:/home$ pwd"))


func test_trace_indicator_hidden_when_not_tracing() -> void:
	assert_false(view.trace_visible())


func test_closing_the_window_keeps_the_terminal_history() -> void:
	view.submit("pwd")
	desktop.window_of("terminal").close()
	await wait_frames(2)
	assert_eq(desktop.terminal.history(), PackedStringArray(["pwd"]))


func test_entry_keeps_focus_after_a_command() -> void:
	# Баг второго прогона: после каждой команды приходилось снова щёлкать по строке ввода.
	assert_true(view.entry().get("keep_editing_on_text_submit"), "после Enter строка остаётся в редактировании")
	view.focus_entry()
	view.entry().text_submitted.emit("pwd")
	await wait_frames(2)
	assert_true(view.entry().has_focus())


func test_activating_the_terminal_window_focuses_the_entry() -> void:
	view.entry().release_focus()
	desktop.focus(desktop.window_of("terminal"))
	await wait_frames(2)
	assert_true(view.entry().has_focus())



func test_prompt_line_follows_output_without_blank_line() -> void:
	# Баг F9 24.11.2026: после команды приглашение съезжало вниз — под выводом была пустая строка.
	view.submit("pwd")
	assert_false(view.output_text().ends_with("\n"), "вывод без пустой строки в конце")
	assert_eq(view.line_text().strip_edges(), "home:/home$", "строка ввода — приглашение и курсор")


func test_typed_text_is_shown_in_the_console_line() -> void:
	view.entry().text = "ls /home"
	view.entry().caret_column = 8
	view.focus_entry()
	await wait_process_frames(1)
	assert_string_contains(view.line_text(), "home:/home$ ls /home")


## Баг F9 25.12.2026: блок курсора был шире клетки и закрывал край соседней буквы.
func test_cursor_is_exactly_one_cell() -> void:
	var line: RichTextLabel = view.find_child("Line", true, false) as RichTextLabel
	assert_eq(line.get_theme_constant("text_highlight_h_padding"), 0)
	assert_eq(line.get_theme_constant("text_highlight_v_padding"), 0)
