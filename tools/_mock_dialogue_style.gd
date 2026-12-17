extends Node
## Временный: макеты цвета окна диалога (сравнение для разработчика). Удаляется после выбора.

const VARIANTS: Dictionary = {
	"current": {},
	"warm_night": {"bg": Color("#17151A", 0.94), "border": Color("#E87B2E", 0.45), "radius": 2, "tab": Color("#17151A", 0.94), "tab_text": Color("#E6EAEF")},
	"glass": {"bg": Color("#0D0F14", 0.72), "border": Color(1, 1, 1, 0.16), "radius": 10, "tab": Color("#0D0F14", 0.85), "tab_text": Color("#E6EAEF")},
}


func _ready() -> void:
	var root: Window = get_tree().root
	root.size = Vector2i(1280, 720)
	GameState.reset()
	GameState.minute = 19 * 60 + 30
	var back := TextureRect.new()
	back.texture = load("res://assets/backgrounds/room/bg_room_main_evening_pc_off.png") as Texture2D
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(back)
	root.theme = GameTheme.build()
	DialogueManager.request("dlg_test")
	DialogueOverlay.set_speed(0.0)
	DialogueOverlay.show_node()
	DialogueManager.advance()
	for key: String in VARIANTS.keys():
		var v: Dictionary = VARIANTS[key]
		if not v.is_empty():
			_style(v)
		for i: int in 6:
			await get_tree().process_frame
		get_tree().root.get_texture().get_image().save_png("res://tools/out/style_%s.png" % key)
	get_tree().quit()


func _style(v: Dictionary) -> void:
	var box: PanelContainer = DialogueOverlay.box
	var framed: StyleBoxFlat = (box.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	framed.bg_color = v["bg"]
	framed.border_color = v["border"]
	framed.set_corner_radius_all(int(v["radius"]))
	box.add_theme_stylebox_override("panel", framed)
	var tab: PanelContainer = DialogueOverlay.find_child("SpeakerTab", true, false) as PanelContainer
	if tab == null:
		for node: Node in DialogueOverlay.find_children("*", "PanelContainer", true, false):
			if node != box and node.find_child("*", false, false) is Label:
				tab = node as PanelContainer
	if tab != null:
		var t: StyleBoxFlat = (tab.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
		t.bg_color = v["tab"]
		t.border_color = v["border"]
		t.set_corner_radius_all(int(v["radius"]))
		tab.add_theme_stylebox_override("panel", t)
	for choice: Node in DialogueOverlay.find_child("Choices", true, false).get_children():
		var b: Button = choice as Button
		if b == null:
			continue
		for state: String in ["normal", "hover", "pressed"]:
			var s: StyleBoxFlat = StyleBoxFlat.new()
			s.bg_color = Color(v["bg"], 0.9) if state == "normal" else Color(v["border"], 0.5)
			s.border_color = v["border"]
			s.set_border_width_all(1)
			s.set_corner_radius_all(int(v["radius"]))
			s.set_content_margin_all(8)
			b.add_theme_stylebox_override(state, s)
