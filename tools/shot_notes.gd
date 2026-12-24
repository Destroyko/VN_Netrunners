extends Node
## Приложение «Справочник» в окне игры, клики настоящей мышью (docs/gameplay/notebook.md):
##   godot --path . res://tools/shot_notes.tscn
## Нужен режим с окном. Статьи пробные: настоящие тексты переносятся после вычитки. PNG в tools/out/notes_<шаг>.png.

const SAMPLE: Dictionary = {
	"terminal": {"id": "terminal", "title": "Терминал", "hint": "Окно, в котором компьютером управляют командами.",
		"section": "computer", "text": "Список команд покажет [[cmd_help]]."},
	"files": {"id": "files", "title": "Файлы и папки", "hint": "Где что лежит на компьютере и как это открыть.",
		"section": "computer", "text": "Список файлов в папке покажет [[cmd_ls]]."},
	"remote": {"id": "remote", "title": "Удалённый компьютер", "hint": "Чужой компьютер, к которому подключаются через терминал.",
		"section": "network", "text": "Чтобы подключиться, откройте [[terminal|терминал]] и введите [[cmd_connect]] с адресом.\n\n"
		+ "Откроется окно с рабочим столом другого компьютера. Если он попросит пароль, введите его и нажмите Enter.\n\n"
		+ "Папки на нём устроены так же, как на вашем: [[files|файлы и папки]].\n\nЧтобы отключиться, закройте это окно или введите [[cmd_dc]]."},
}
const MEMO: Array = ["remote", "terminal", "commands"]

var _app: NotesApp


func _ready() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	DesktopWindow.animate = false
	GameStart.begin()
	GameState.set_var("pc.os", "normal")
	# Команды — из настоящих данных, остальное пробное.
	DataLoader.notes().merge(SAMPLE.duplicate(true), true)
	DataLoader._cache["res://data/mail/mail_test_order.json"] = {"id": "mail_test_order", "from": "max@test", "subject": "Начало работы",
		"body": "Памятка во вложении.", "attachments": [{"name": "Памятка", "notes": MEMO}]}
	var desktop := (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child(desktop)
	await get_tree().process_frame
	DialogueManager.clear()
	Clock.set_time(3, 11 * 60 + 20)
	# Вступление новой игры гаснет не сразу.
	await get_tree().create_timer(3.0).timeout
	Mailbox.deliver("mail_test_order")
	Effects.apply({"set_flag": Gates.NOTES})
	var mail: DesktopWindow = desktop.open_app("mail")
	(mail.body.get_child(0) as MailApp).open(str(Mailbox.inbox()[0]["uid"]))
	await _shoot("1_memo")
	await _click(mail.find_child("Memo_0", true, false) as Control)
	var window: DesktopWindow = desktop.window_of("notes")
	_app = window.body.get_child(0) as NotesApp
	print("памятка открыла: ", _app.open_id)
	window.position = (desktop._windows.size - window.size) / 2.0
	await _shoot("2_article")
	await _click_link("term:cmd_dc")
	print("ссылка открыла: ", _app.open_id)
	await _shoot("3_command")
	var search := _app.find_child("Search", true, false) as LineEdit
	await _click(search)
	await _type("c")
	await _shoot("4_search_c")
	await _click(_app.find_child("Note_commands", true, false) as Control)
	await _click(search)
	search.clear()
	await _type("cp")
	await _shoot("4_search")
	search.clear()
	search.text_changed.emit("")
	# Новым строкам нужен кадр на раскладку, иначе щелчок придётся мимо.
	await get_tree().create_timer(0.1).timeout
	await _click(_app.find_child("Section_computer", true, false) as Control)
	await _shoot("6_folded")
	window.size = Vector2(400, 420)
	await _shoot("5_narrow")
	get_tree().quit()


## Нажать ссылку в последней строке статьи: щёлкаем вдоль строки, пока не сработает нужная.
func _click_link(meta: String) -> void:
	var body := _app.find_child("Body", true, false) as RichTextLabel
	var hit: Array = []
	body.meta_clicked.connect(func(found: Variant) -> void: hit.append(str(found)))
	var y: float = body.get_line_offset(body.get_line_count() - 1) + 12.0
	for x: int in range(4, int(body.size.x), 10):
		await _press(body.get_global_transform_with_canvas() * Vector2(x, y))
		if hit.has(meta):
			return
	print("ссылка не найдена: ", meta)


func _type(text: String) -> void:
	for letter: String in text:
		var key := InputEventKey.new()
		key.unicode = letter.unicode_at(0)
		key.pressed = true
		get_viewport().push_input(key)
		await get_tree().process_frame


func _click(control: Control) -> void:
	await _press(control.get_global_transform_with_canvas() * (control.size / 2.0))


func _move(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	get_viewport().push_input(event, true)


func _press(at: Vector2) -> void:
	_move(at)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func _shoot(step: String) -> void:
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png("res://tools/out/notes_%s.png" % step)
