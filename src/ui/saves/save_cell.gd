class_name SaveCell
extends Button
## Ячейка окна сохранений: картинка, день и время, место. Пустая и повреждённая — одним словом.
## Только вид: что делает нажатие, решает `SavesScreen`.

const CAPTION: float = 44.0
const BORDER: int = 1

var slot: String


static func picture_size(width: int) -> Vector2i:
	return Vector2i(width - BORDER * 2, roundi((width - BORDER * 2) * 9.0 / 16.0))


## `word` — что написать вместо картинки, когда показывать нечего ("" — ячейка с сохранением).
func _init(at: String, width: int, unit: float, word: String = "") -> void:
	slot = at
	name = "Save_" + at
	var picture: Vector2i = picture_size(width)
	custom_minimum_size = Vector2(width, picture.y + BORDER + roundi(CAPTION * unit))
	DialogueSkin.style_cell(self, false)
	# Мышь и клавиатура ведут один выбор, как в меню: подсвечена всегда одна ячейка.
	add_theme_stylebox_override("focus", get_theme_stylebox("pressed"))
	mouse_entered.connect(func() -> void:
		if not disabled:
			grab_focus()
			UiSound.hover())
	if word.is_empty():
		return
	add_theme_stylebox_override("normal", get_theme_stylebox("disabled"))
	text = word
	add_theme_font_size_override("font_size", roundi(16 * unit))
	var dim: Color = DialogueSkin.color("text_dim").lerp(DialogueSkin.color("panel"), 0.3)
	add_theme_color_override("font_color", dim)
	add_theme_color_override("font_disabled_color", dim)


func fill(texture: Texture2D, when: String, place: String, unit: float) -> void:
	var picture: Vector2i = picture_size(roundi(custom_minimum_size.x))
	var shot := TextureRect.new()
	shot.name = "Picture"
	shot.texture = texture
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot.position = Vector2(BORDER, BORDER)
	shot.size = picture
	add_child(shot)
	var top: Label = _line("When", when, 16, "text", picture.y + roundi(3 * unit), unit)
	_line("Place", place, 14, "text_dim", picture.y + roundi(22 * unit), unit)
	focus_entered.connect(func() -> void: top.add_theme_color_override("font_color", DialogueSkin.color("accent")))
	focus_exited.connect(func() -> void: top.add_theme_color_override("font_color", DialogueSkin.color("text")))


func _line(node_name: String, words: String, font_size: float, role: String, y: int, unit: float) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = words
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", roundi(font_size * unit))
	label.add_theme_color_override("font_color", DialogueSkin.color(role))
	label.position = Vector2(roundi(9 * unit), y)
	label.size.x = custom_minimum_size.x - 18 * unit
	add_child(label)
	return label
