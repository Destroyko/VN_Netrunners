extends Node
## Имя героя разными цветами: над его репликой и внутри реплики Джейн; каомодзи в окне и в терминале.
##   godot --path . res://tools/shot_hero_name.tscn
## Кладёт tools/out/name_<цвет>_<кадр>.png.

const COLORS: Dictionary = {"now": "#d0d4dc", "sand": "#e3c07a", "blue": "#86b6ea", "green": "#a9c77a"}
const BACK: String = "res://assets/backgrounds/room/bg_room_main_evening_pc_off.png"


func _ready() -> void:
	var root: Window = get_tree().root
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	GameState.reset()
	GameState.minute = 21 * 60
	var back := TextureRect.new()
	back.texture = load(BACK) as Texture2D
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(back)
	root.theme = GameTheme.build()
	GameState.set_var("hero.name", "Макс")
	CharacterNames.reveal("roommate")
	var hero: Dictionary = DataLoader.characters()["hero"] as Dictionary
	for id: String in COLORS:
		hero["color"] = COLORS[id]
		DialogueManager.drop()
		DialogueManager.request("dlg_day1_usb_return")
		await _shot(id, "hero", "speaker", "hero")
		await _shot(id, "jane", "text", "{name_hero}")
		DialogueOverlay.toggle_journal()
		await get_tree().create_timer(0.3).timeout
		_save(id, "history")
		DialogueOverlay.toggle_journal()
	DialogueManager.drop()
	await get_tree().create_timer(1.0).timeout
	var box := VBoxContainer.new()
	box.position = Vector2(60, 60)
	add_child(box)
	for role: String in ["body", "italic", "mono", "heading"]:
		var label := Label.new()
		label.add_theme_font_override("font", GameTheme.font(role))
		label.add_theme_font_size_override("font_size", 40)
		label.text = "Ещё увидимся (￣▽￣;)  〜(￣▽￣〜)  ¯\\_(ツ)_/¯  (・ω・)  (╯°□°)╯︵ ┻━┻\n(◕‿◕)  ಠ_ಠ  ʕ•ᴥ•ʔ  (≧◡≦)  (´｡• ᵕ •｡`)  ( ͡° ͜ʖ ͡°)  (ﾉ◕ヮ◕)ﾉ*:･ﾟ✧  (╥﹏╥)"
		box.add_child(label)
	await get_tree().create_timer(0.3).timeout
	_save("all", "kaomoji")
	get_tree().quit()


## Листать до реплики, у которой в поле `field` есть `part`, и снять её.
func _shot(id: String, what: String, field: String, part: String) -> void:
	while not str(DialogueManager.current.node().get(field, "")).contains(part) or bool(DialogueManager.current.node().get("thought", false)):
		DialogueManager.advance()
	await get_tree().create_timer(1.0).timeout
	DialogueOverlay.set_speed(0.0)
	DialogueOverlay.show_node()
	while not DialogueOverlay.is_settled():
		await get_tree().process_frame
	await get_tree().create_timer(0.2).timeout
	_save(id, what)


func _save(id: String, what: String) -> void:
	get_tree().root.get_texture().get_image().save_png("res://tools/out/name_%s_%s.png" % [id, what])
