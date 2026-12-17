extends CanvasLayer
## Окно диалогов поверх любой сцены и журнал реплик (`H`) (docs/tech/dialogue-format.md).
## Правил здесь нет: показывает `DialogueManager.current` и зовёт `advance()` / `choose()`.
##
## Текст набирается постепенно со скоростью из настроек; клик, пробел или Enter во время набора —
## вся строка сразу, после — следующая реплика. Термины `[[id]]` — ссылки, при наведении
## подсказка из глоссария.
##
## Оформление — общая тема экранов (`GameTheme.current_id`): панель, рамка и цвета берутся по ролям.
## Свой цвет у окна только один — цвет имени персонажа из `data/characters.json`.
##
## Раскладка — макет B (art/characters-in-scenes.md, «Вид кадра диалога»): панель реплики у левого
## края, справа от неё спрайт того, кто в кадре, почти во всю высоту; под ними — размытый кадр.
## Кто в кадре, его поза и эмоция — `DialogueRun.stage` / `look()`, файл — `DialogueSprite`.

## Панель: правый край — доля ширины экрана, высота — на три строки реплики и строку кнопок. Талия спрайта
## (SPRITE_CENTER) — посередине между краем панели и краем экрана (разработчик, 14.12.2026).
const BOX_RIGHT: float = 0.58
const BOX_HEIGHT: float = 190.0
const BOX_MARGIN: float = 12.0
## Спрайт: высота — доля высоты экрана, низ уходит за край на долю высоты спрайта. Талия персонажа —
## в центре картинки (sprite_scene.center_waist), центр ставится на долю ширины экрана: во всех позах
## персонаж стоит на одном месте (разработчик, 14.12.2026).
const SPRITE_HEIGHT: float = 1.12
const SPRITE_DROP: float = 0.17
const SPRITE_CENTER: float = 0.79
## Плашка вместо спрайта, пока арта нет.
const PLAQUE_SIZE: Vector2 = Vector2(240, 320)
const CHOICES_WIDTH: float = 420.0
const BLUR_SHADER: String = "res://src/ui/dialogue/dialogue_blur.gdshader"
const SPEAKER_FONT_SIZE: int = 20
## Телефон у уха на время звонка: картинка и её место в кадре 2560×1440 (art/blender-scenes.md).
const PHONE_IMAGE: String = "res://assets/ui/phone/phone_call.png"
const PHONE_LAYOUT: String = "res://assets/ui/phone/phone_call.json"
const FADE_SECONDS: float = 0.6

var box: PanelContainer
## Размытый кадр под окном — когда у диалога нет своего фона.
var _blur: ColorRect
var _sprite: TextureRect
var _frame: DialogueFrame
var _name_tab: PanelContainer
## Прозрачная подложка на весь экран: клик где угодно — дальше; сцена под диалогом не кликается.
var _blocker: Control
## Свой фон диалога (узел `image`) — поверх сцены, под окном.
var _backdrop: TextureRect
## Телефон у уха при звонке — над фоном, под окном, не кликается.
var _phone: TextureRect
## Затемнение с подписью (узел `fade`).
var _fade: ColorRect
var _fade_label: Label
## Поле ввода (узел `input`) и строка с причиной отказа.
var _input: LineEdit
var _input_done: Button
var _input_error: Label
var _plaque: Panel
var _plaque_style: StyleBoxFlat
var _plaque_label: Label
var _name: Label
var _text: RichTextLabel
var _choices: VBoxContainer
## Место вариантов ответа: столбик по центру над панелью, левее спрайта.
var _choices_area: CenterContainer
var _tooltip: PanelContainer
var _tooltip_label: Label
var _journal: PanelContainer
var _journal_list: RichTextLabel
## Панель режиссёра (`direct` в консоли F1) — только в его режиме.
var _director: DirectorPanel
var _chars_per_second: float = AppSettings.DEFAULT_TEXT_SPEED
var _typing: float = 0.0
## Тема, которой сейчас нарисовано окно ("" — ещё не применяли).
var _theme_id: String = ""


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_apply_theme()
	_set_shown(false)
	_journal.visible = false
	EventBus.dialogue_started.connect(func(_id: String) -> void: _on_started())
	EventBus.dialogue_node_changed.connect(func(_id: String, _node: String) -> void: show_node())
	EventBus.dialogue_ended.connect(func(_id: String) -> void:
		_set_shown(false)
		_tooltip.visible = false)
	get_viewport().size_changed.connect(_place_phone)
	get_viewport().size_changed.connect(_place_sprite)


func _on_started() -> void:
	var settings := AppSettings.new()
	settings.load_from()
	_chars_per_second = settings.text_speed
	_apply_theme()
	_set_shown(true)
	show_node()


## Показать текущий узел: говорящий, портрет, текст (набирается заново), выборы.
func show_node() -> void:
	var run: DialogueRun = DialogueManager.current
	if run == null:
		_set_shown(false)
		return
	var node: Dictionary = run.node()
	_director.refresh()
	_place_choices()
	_show_backdrop(run.background)
	_blur.visible = not _backdrop.visible
	_phone.visible = run.is_call()
	_place_phone()
	if node.has("fade"):
		_show_fade(str(node["fade"]))
		return
	_fade.visible = false
	_set_box(true)
	var speaker: String = str(node.get("speaker", ""))
	var character: Dictionary = DataLoader.characters().get(speaker, {}) as Dictionary
	var thought: bool = bool(node.get("thought", false))
	_name_tab.visible = not speaker.is_empty() and not thought
	_name.text = DialogueText.with_names(str(character.get("name", speaker)))
	_name.add_theme_color_override("font_color", _character_color(character, "text"))
	# Звонок: собеседника не видно — на его месте телефон у уха.
	_show_sprite(run.stage, run.look(), not run.is_call())
	var bb: String = _themed_terms(str(node.get("text", "")))
	# Мысль героя — курсивом и приглушённо: так её не спутать со сказанным вслух.
	_text.text = "[i][color=%s]%s[/color][/i]" % [_hex("text_dim"), bb] if thought else bb
	_text.visible_characters = 0 if _chars_per_second > 0.0 else -1
	_typing = 0.0
	_fill_choices(run)


func is_typing() -> bool:
	return _text.visible_characters >= 0 and _text.visible_characters < _text.get_total_character_count()


## Клик / пробел / Enter: набор идёт — показать всю строку; нет — дальше (если нет выборов).
func proceed() -> void:
	if DialogueManager.current == null:
		return
	if is_typing():
		_text.visible_characters = -1
		_choices.visible = true
		return
	if not DialogueManager.current.has_choices() and not DialogueManager.current.has_input():
		DialogueManager.advance()


func _process(delta: float) -> void:
	if not box.visible or not is_typing():
		return
	_typing += delta * _chars_per_second
	_text.visible_characters = int(_typing)
	if not is_typing():
		_choices.visible = true


func _set_shown(on: bool) -> void:
	_set_box(on)
	_blocker.visible = on
	if not on:
		_backdrop.visible = false
		_blur.visible = false
		_sprite.visible = false
		_plaque.visible = false
		_phone.visible = false
		_fade.visible = false
		_choices_area.visible = false
		_director.visible = false


## Варианты ответа — столбиком над панелью; при режиссёре — правее его панели, чтобы не перекрывались.
func _place_choices() -> void:
	var directing: bool = _director.visible
	_director.reset_size()
	_choices_area.offset_left = _director.size.x + BOX_MARGIN * 2.0 if directing else 0.0
	var room: float = get_viewport().get_visible_rect().size.x * BOX_RIGHT - _choices_area.offset_left - BOX_MARGIN
	_choices.custom_minimum_size.x = minf(CHOICES_WIDTH, room) if directing else CHOICES_WIDTH


## Панель реплики вместе с рамкой, ярлыком имени и вариантами ответа.
func _set_box(on: bool) -> void:
	box.visible = on
	_frame.visible = on
	_choices_area.visible = on
	if not on:
		_name_tab.visible = false


func _show_backdrop(path: String) -> void:
	var has_image: bool = not path.is_empty() and ResourceLoader.exists(path)
	_backdrop.visible = has_image
	if has_image and (_backdrop.texture == null or _backdrop.texture.resource_path != path):
		_backdrop.texture = load(path) as Texture2D


## Затемнение: окно реплики прячется, по центру подпись; клик — дальше (время уже прошло).
func _show_fade(caption: String) -> void:
	_set_box(false)
	_fade_label.text = DialogueText.plain(caption)
	if not _fade.visible:
		_fade.modulate.a = 0.0
		_fade.visible = true
		create_tween().tween_property(_fade, "modulate:a", 1.0, FADE_SECONDS)


## Телефон — в том же месте кадра, что на рендере: прямоугольник из `phone_call.json`, растянутый
## под окно.
func _place_phone() -> void:
	if _phone == null or not _phone.visible:
		return
	var layout: Dictionary = DataLoader.load_json(PHONE_LAYOUT) as Dictionary if FileAccess.file_exists(PHONE_LAYOUT) else {}
	var frame: Array = layout.get("frame", [2560, 1440]) as Array
	var view: Vector2 = get_viewport().get_visible_rect().size
	var k: Vector2 = Vector2(view.x / float(frame[0]), view.y / float(frame[1]))
	_phone.position = Vector2(float(layout.get("x", 2137)), float(layout.get("y", 145))) * k
	_phone.size = Vector2(float(layout.get("w", 423)), float(layout.get("h", 1295))) * k


## Клик по подложке или по панели — то же, что пробел.
func _on_click(event: InputEvent) -> void:
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		proceed()


func _unhandled_input(event: InputEvent) -> void:
	if box.visible and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		proceed()
		return
	# H — журнал реплик, но не пока игрок печатает (буквы в поле ввода — это текст).
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_H and not _typing_in_field():
		get_viewport().set_input_as_handled()
		toggle_journal()


func toggle_journal() -> void:
	_journal.visible = not _journal.visible
	if not _journal.visible:
		return
	var lines: PackedStringArray = []
	for entry: Dictionary in DialogueRun.journal():
		var speaker: String = str(entry.get("speaker", ""))
		var name: String = ""
		if not speaker.is_empty():
			name = DialogueText.with_names(str((DataLoader.characters().get(speaker, {}) as Dictionary).get("name", speaker)))
		var prefix: String = "→ " if bool(entry.get("choice", false)) else ("%s: " % name if not name.is_empty() else "")
		lines.append("%s%s" % [prefix, str(entry.get("text", ""))])
	_journal_list.text = "\n".join(lines) if not lines.is_empty() else Loc.t("Пока пусто.")


func _fill_choices(run: DialogueRun) -> void:
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	if run.has_input():
		_add_input(run)
		return
	var visible_choices: Array = run.choices() if run.has_choices() else []
	for i: int in visible_choices.size():
		var button := Button.new()
		button.name = "Choice_%d" % i
		button.text = DialogueText.plain(str((visible_choices[i] as Dictionary).get("text", "")))
		# Во всю ширину столбца и текстом слева: варианты читаются списком, длинный — переносится.
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void: DialogueManager.choose(i))
		_choices.add_child(button)
	_choices.visible = not is_typing()


## Поле ввода на месте выборов (как в Ren'Py): «Готово» доступно, когда набрано не меньше `min`.
func _add_input(run: DialogueRun) -> void:
	var spec: Dictionary = run.node().get("input", {}) as Dictionary
	var min_len: int = int(spec.get("min", DialogueInput.DEFAULT_MIN))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_input = LineEdit.new()
	_input.name = "Input"
	_input.max_length = int(spec.get("max", DialogueInput.DEFAULT_MAX))
	_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_input)
	_input_done = Button.new()
	_input_done.name = "InputDone"
	_input_done.text = Loc.t("Готово")
	_input_done.disabled = true
	row.add_child(_input_done)
	_choices.add_child(row)
	_input_error = Label.new()
	_input_error.name = "InputError"
	_input_error.add_theme_color_override("font_color", GameTheme.color("danger", _theme_id))
	_choices.add_child(_input_error)
	_input.text_changed.connect(func(text: String) -> void:
		_input_done.disabled = text.strip_edges().length() < min_len
		_input_error.text = "")
	_input.text_submitted.connect(func(_text: String) -> void: submit_input())
	_input_done.pressed.connect(submit_input)
	_choices.visible = not is_typing()
	# Отложенно и с проверкой: к следующему кадру поле могло уйти (диалог сброшен, загрузка).
	var field: LineEdit = _input
	(func() -> void:
		if is_instance_valid(field) and field.is_inside_tree():
			field.grab_focus()).call_deferred()


## Отправить набранное: отказ — причина под полем, принято — диалог идёт дальше.
func submit_input() -> void:
	if _input == null or not is_instance_valid(_input):
		return
	var error: String = DialogueManager.submit(_input.text)
	if not error.is_empty() and is_instance_valid(_input_error):
		_input_error.text = error


## Спрайт того, кто в кадре: файл по наряду из расписания, позе и эмоции; тон времени суток
## вполсилы. Файла нет — плашка цветом персонажа с именем, позой и эмоцией.
func _show_sprite(who: String, look: Dictionary, shown: bool) -> void:
	var character: Dictionary = DataLoader.characters().get(who, {}) as Dictionary
	shown = shown and not who.is_empty()
	var pose: String = str(look.get("pose", DialogueRun.DEFAULT_POSE))
	var emotion: String = str(look.get("emotion", DialogueRun.DEFAULT_EMOTION))
	var outfit: String = str(CharacterSchedule.entry(who).get("outfit", "")) if shown else ""
	# Режиссёр смотрит спрайты в выбранном наряде, а не по расписанию.
	if shown and DialogueManager.current != null and not DialogueManager.current.preview_outfit.is_empty():
		outfit = DialogueManager.current.preview_outfit
	var path: String = DialogueSprite.path(str(character.get("portrait", "")), outfit, pose, emotion,
		func(p: String) -> bool: return ResourceLoader.exists(p)) if shown else ""
	_sprite.visible = not path.is_empty()
	_plaque.visible = shown and path.is_empty()
	if _sprite.visible:
		if _sprite.texture == null or _sprite.texture.resource_path != path:
			_sprite.texture = load(path) as Texture2D
		_sprite.modulate = DialogueSprite.tone(Clock.time_of_day(), DataLoader.balance())
		_place_sprite()
	elif shown:
		_plaque_style.bg_color = _character_color(character, "panel_raised").darkened(0.4)
		_plaque_label.text = "%s\n(%s, %s)" % [DialogueText.with_names(str(character.get("name", who))), pose, emotion]


## Спрайт справа от панели: высота от высоты экрана, ширина — по пропорциям картинки, центр картинки
## (талия) — на одном месте во всех позах.
func _place_sprite() -> void:
	if _sprite == null or _sprite.texture == null:
		return
	var view: Vector2 = get_viewport().get_visible_rect().size
	var tex: Vector2 = _sprite.texture.get_size()
	var height: float = view.y * SPRITE_HEIGHT
	var width: float = height * tex.x / tex.y
	_sprite.size = Vector2(width, height)
	_sprite.position = Vector2(view.x * SPRITE_CENTER - width * 0.5, view.y + height * SPRITE_DROP - height)


func _on_meta_hover(meta: Variant) -> void:
	var id: String = str(meta).trim_prefix(DialogueText.TERM_PREFIX)
	var hint: String = DialogueText.hint(id)
	if hint.is_empty():
		return
	_tooltip_label.text = hint
	_tooltip.visible = true
	_tooltip.position = _text.get_global_mouse_position() + Vector2(12, -48)


## Цвет персонажа из данных; не задан — роль темы `fallback_role`.
func _character_color(character: Dictionary, fallback_role: String) -> Color:
	var value: String = str(character.get("color", ""))
	return Color(value) if not value.is_empty() else GameTheme.color(fallback_role, _theme_id)


func _hex(role: String) -> String:
	return "#" + GameTheme.color(role, _theme_id).to_html(false)


## Термины в окне — цвет роли `accent_alt` темы.
func _themed_terms(text: String) -> String:
	return DialogueText.to_bbcode(text, _hex("accent_alt"))


func _typing_in_field() -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func _build() -> void:
	_backdrop = TextureRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.visible = false
	add_child(_backdrop)
	_blur = ColorRect.new()
	_blur.name = "Blur"
	_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blur_material := ShaderMaterial.new()
	blur_material.shader = load(BLUR_SHADER) as Shader
	_blur.material = blur_material
	_blur.visible = false
	add_child(_blur)
	_blocker = Control.new()
	_blocker.name = "ClickCatcher"
	_blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_blocker.gui_input.connect(_on_click)
	add_child(_blocker)
	_phone = TextureRect.new()
	_phone.name = "PhoneCall"
	_phone.texture = load(PHONE_IMAGE) as Texture2D if ResourceLoader.exists(PHONE_IMAGE) else null
	_phone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_phone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	_phone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phone.visible = false
	add_child(_phone)
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.color = Color.BLACK
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.visible = false
	add_child(_fade)
	_fade_label = Label.new()
	_fade_label.name = "FadeCaption"
	_fade_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fade_label.add_theme_font_size_override("font_size", 26)
	_fade_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	_fade.add_child(_fade_label)
	# Спрайт и плашка — над фоном и телефоном, под панелью: рука у края спрайта может зайти под панель.
	_sprite = TextureRect.new()
	_sprite.name = "Sprite"
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.visible = false
	add_child(_sprite)
	_plaque = Panel.new()
	_plaque.name = "Plaque"
	_plaque.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_plaque.offset_left = -PLAQUE_SIZE.x - 60.0
	_plaque.offset_right = -60.0
	_plaque.offset_top = -PLAQUE_SIZE.y * 0.5 - 40.0
	_plaque.offset_bottom = PLAQUE_SIZE.y * 0.5 - 40.0
	_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plaque.visible = false
	_plaque_style = StyleBoxFlat.new()
	_plaque.add_theme_stylebox_override("panel", _plaque_style)
	add_child(_plaque)
	_plaque_label = Label.new()
	_plaque_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_plaque_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_plaque_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plaque_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_plaque_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_plaque.add_child(_plaque_label)

	box = PanelContainer.new()
	box.name = "DialogueBox"
	_anchor_box(box)
	box.gui_input.connect(_on_click)
	add_child(box)
	_frame = DialogueFrame.new()
	_anchor_box(_frame)
	add_child(_frame)
	# Клик по любому месту панели — дальше: всё внутри пропускает мышь к панели. Иначе текст и
	# плашка «съедали» клик (плейтест M3).
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	box.add_child(column)
	_text = RichTextLabel.new()
	# Мысли героя в `[i]` — настоящим курсивом Plex Sans, без искусственного наклона.
	_text.add_theme_font_override("italics_font", GameTheme.font("italic"))
	_text.name = "Text"
	_text.bbcode_enabled = true
	_text.scroll_active = false
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# PASS, а не IGNORE: наведение на термин должно работать, а клик — уйти дальше к панели.
	_text.mouse_filter = Control.MOUSE_FILTER_PASS
	_text.meta_hover_started.connect(_on_meta_hover)
	_text.meta_hover_ended.connect(func(_meta: Variant) -> void: _tooltip.visible = false)
	column.add_child(_text)
	# Строка кнопок окна, как в Ren'Py: пока — журнал реплик.
	var quick := HBoxContainer.new()
	quick.name = "QuickMenu"
	quick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quick.add_theme_constant_override("separation", 18)
	column.add_child(quick)
	var history := Button.new()
	history.name = "History"
	history.text = Loc.t("История")
	history.flat = true
	history.focus_mode = Control.FOCUS_NONE
	history.pressed.connect(toggle_journal)
	quick.add_child(history)

	# Имя говорящего — ярлыком над левым краем панели.
	_name_tab = PanelContainer.new()
	_name_tab.name = "SpeakerTab"
	_name_tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_tab.anchor_top = 1.0
	_name_tab.anchor_bottom = 1.0
	_name_tab.offset_left = BOX_MARGIN * 3.0
	_name_tab.offset_bottom = -BOX_HEIGHT - BOX_MARGIN
	_name_tab.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_name_tab.visible = false
	add_child(_name_tab)
	_name = Label.new()
	_name.name = "Speaker"
	_name.add_theme_font_size_override("font_size", SPEAKER_FONT_SIZE)
	# Имя — шрифтом заголовков (IBM Plex Mono SemiBold), реплика — обычным.
	_name.add_theme_font_override("font", GameTheme.font("heading"))
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_tab.add_child(_name)

	_choices_area = CenterContainer.new()
	_choices_area.name = "ChoicesArea"
	_choices_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices_area.anchor_right = BOX_RIGHT
	_choices_area.anchor_bottom = 1.0
	_choices_area.offset_bottom = -BOX_HEIGHT - BOX_MARGIN * 4.0
	_choices_area.visible = false
	add_child(_choices_area)
	_choices = VBoxContainer.new()
	_choices.name = "Choices"
	_choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices.custom_minimum_size = Vector2(CHOICES_WIDTH, 0)
	_choices.add_theme_constant_override("separation", 8)
	_choices_area.add_child(_choices)

	_tooltip = PanelContainer.new()
	_tooltip.name = "TermHint"
	_tooltip.visible = false
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_label = Label.new()
	_tooltip_label.custom_minimum_size = Vector2(260, 0)
	_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip.add_child(_tooltip_label)
	add_child(_tooltip)

	_journal = PanelContainer.new()
	_journal.name = "Journal"
	_journal.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_journal.custom_minimum_size = Vector2(640, 420)
	_journal.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_journal.grow_vertical = Control.GROW_DIRECTION_BOTH
	var journal_box := VBoxContainer.new()
	journal_box.add_theme_constant_override("separation", 8)
	_journal.add_child(journal_box)
	var title := Label.new()
	title.text = Loc.t("Журнал реплик (H — закрыть)")
	title.theme_type_variation = "HeaderLabel"
	journal_box.add_child(title)
	journal_box.add_child(HSeparator.new())
	_journal_list = RichTextLabel.new()
	_journal_list.name = "Lines"
	_journal_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_journal_list.scroll_following = true
	_journal_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_box.add_child(_journal_list)
	add_child(_journal)
	_director = DirectorPanel.new()
	_director.visible = false
	_director.position = Vector2(BOX_MARGIN, BOX_MARGIN)
	add_child(_director)


## Панель и её рамка — у левого края внизу, правый край — доля ширины экрана.
func _anchor_box(control: Control) -> void:
	control.anchor_left = 0.0
	control.anchor_right = BOX_RIGHT
	control.anchor_top = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = BOX_MARGIN
	control.offset_right = 0.0
	control.offset_top = -BOX_HEIGHT - BOX_MARGIN
	control.offset_bottom = -BOX_MARGIN


## Оформление по общей теме: кнопки, подписи и текст — из `GameTheme.build`, панели — свои
## плашки по ролям (панель реплики прилегает к низу экрана, поэтому скруглена только сверху).
func _apply_theme() -> void:
	if _theme_id == GameTheme.current_id:
		return
	_theme_id = GameTheme.current_id
	var shape: Dictionary = GameTheme.load_theme(_theme_id).get("shape", {}) as Dictionary
	var radius: int = int(shape.get("radius", 4))
	var border_width: int = int(shape.get("border_width", 1))
	var panel: Color = GameTheme.color("panel", _theme_id)
	var border: Color = GameTheme.color("border", _theme_id)
	var built: Theme = GameTheme.build(_theme_id)
	for control: Control in [box, _name_tab, _choices_area, _tooltip, _journal]:
		control.theme = built

	# Панель без прозрачности (разработчик, 14.12.2026): текст читается на любом фоне.
	var solid: Color = Color(panel, 1.0)
	var framed := StyleBoxFlat.new()
	framed.bg_color = solid
	framed.border_color = border
	framed.set_border_width_all(border_width)
	framed.set_corner_radius_all(radius)
	framed.content_margin_left = 26
	framed.content_margin_right = 26
	framed.content_margin_top = 18
	framed.content_margin_bottom = 8
	framed.shadow_color = Color(0, 0, 0, 0.3)
	framed.shadow_size = 10
	box.add_theme_stylebox_override("panel", framed)
	var tab: StyleBoxFlat = framed.duplicate() as StyleBoxFlat
	tab.content_margin_left = 16
	tab.content_margin_right = 16
	tab.content_margin_top = 4
	tab.content_margin_bottom = 4
	tab.shadow_size = 0
	_name_tab.add_theme_stylebox_override("panel", tab)
	_frame.color = GameTheme.color("accent", _theme_id)

	# Подсказка и журнал всплывают над сценой — с тенью, иначе сливаются с фоном.
	for control: PanelContainer in [_tooltip, _journal]:
		var floating := StyleBoxFlat.new()
		floating.bg_color = GameTheme.color("panel_raised", _theme_id) if control == _tooltip else panel
		floating.border_color = border
		floating.set_border_width_all(border_width)
		floating.set_corner_radius_all(radius + 1)
		floating.set_content_margin_all(10.0 if control == _tooltip else 16.0)
		floating.shadow_color = Color(0, 0, 0, 0.35)
		floating.shadow_size = 8
		floating.shadow_offset = Vector2(0, 3)
		control.add_theme_stylebox_override("panel", floating)

	_plaque_style.border_color = border
	_plaque_style.set_border_width_all(border_width)
	_plaque_style.set_corner_radius_all(radius + 1)
	_plaque_label.add_theme_color_override("font_color", GameTheme.color("text", _theme_id))


## Для тестов: текст реплики и подписи как их видит игрок.
func shown_text() -> String:
	return _text.get_parsed_text()


func backdrop_visible() -> bool:
	return _backdrop.visible


func phone_visible() -> bool:
	return _phone.visible


func portrait_shown() -> bool:
	return _sprite.visible or _plaque.visible


func sprite_path() -> String:
	return _sprite.texture.resource_path if _sprite.visible and _sprite.texture != null else ""


func blur_visible() -> bool:
	return _blur.visible


func fade_text() -> String:
	return _fade_label.text if _fade.visible else ""


func input_field() -> LineEdit:
	return _input if _input != null and is_instance_valid(_input) else null


func speaker_text() -> String:
	return _name.text if _name_tab.visible else ""


func journal_text() -> String:
	return _journal_list.get_parsed_text()


func journal_visible() -> bool:
	return _journal.visible


func set_speed(chars_per_second: float) -> void:
	_chars_per_second = chars_per_second
