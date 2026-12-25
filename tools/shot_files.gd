extends Node
## Снимки «Файлов» на своём и чужом ПК, в широком и узком окне:
##   python tools/shot.py res://tools/shot_files.tscn
## PNG в tools/out/files_<что>.png.

const JOB_PC: String = "node_job2_pc"


func _ready() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	DesktopWindow.animate = false
	GameStart.begin()
	GameState.set_var("pc.os", "normal")
	var desktop: Desktop = (load(Screens.DESKTOP) as PackedScene).instantiate() as Desktop
	add_child(desktop)
	await get_tree().process_frame
	DialogueManager.clear()
	desktop.open_files("/home")
	var own: DesktopWindow = desktop.window_of("files")
	var browser: FileBrowser = (own.body.get_child(0) as HomeFiles).browser
	browser.select_file("/home/readme.txt")
	# Стол проявляется из темноты.
	await get_tree().create_timer(1.5).timeout
	await _shoot("own_screen", null)
	await _shoot("own", own)
	desktop.open_files(Terminal.DESKTOP_DIR)
	await _shoot("own_desktop", own)
	browser.open_folder("/")
	browser.search("s")
	await _shoot("own_search", own)
	browser.open_folder("/home/mail")
	own.size = own.minimum_window_size
	await _shoot("own_narrow", own)
	browser.toggle_tree()
	await _shoot("own_narrow_tree", own)
	own.close()

	Effects.apply({"reveal_node": {"node": JOB_PC, "open": ["svc_login"]}})
	var view: TerminalView = desktop.open_app("terminal").body.get_child(0) as TerminalView
	view.submit("connect " + str(Network.for_game().definition(JOB_PC)["address"]))
	await get_tree().process_frame
	var remote: DesktopWindow = desktop.window_of("remote")
	var session: RemoteSession = remote.body.get_child(0) as RemoteSession
	var there: FileBrowser = session.open_app("files").body.get_child(0) as FileBrowser
	there.open_folder("/home/work")
	await _shoot("remote", null)
	there.open_folder("/")
	there.search("report")
	await _shoot("remote_search", remote)
	there.open_folder("/home/work")
	remote.size = remote.smallest_size()
	await _shoot("remote_narrow", remote)
	get_tree().quit()


## Снимок окна `window`; null — весь экран.
func _shoot(what: String, window: DesktopWindow) -> void:
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var picture: Image = get_tree().root.get_texture().get_image()
	if window != null:
		picture = picture.get_region(Rect2i(get_tree().root.get_final_transform() * window.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, window.size).grow(12)))
	picture.save_png("res://tools/out/files_%s.png" % what)
	print("files_", what)
