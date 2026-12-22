class_name DirectorPanel
extends PanelContainer
## Панель режиссёра диалогов (docs/tech/dialogue-format.md, «Режиссёр диалогов»): только в режиме
## `direct`, в обычной игре её нет. Миниатюры всех сочетаний поза × эмоция того, кто в кадре; клик —
## спрайт сразу меняется, поля `pose` и `emotion` пишутся в файл диалога. Реплики листаются назад
## и вперёд; на выборах окно диалога показывает все ветки. Правил здесь нет: `DialogueManager`.

const THUMB: Vector2 = Vector2(62, 72)
## Миниатюра — верх спрайта (лицо и плечи): доли ширины и высоты картинки.
const FACE_REGION: Rect2 = Rect2(0.3, 0.07, 0.4, 0.32)

var _title: Label
var _status: Label
var _back: Button
var _next: Button
var _outfit: OptionButton
var _grid: GridContainer
var _note: Label


func _init() -> void:
	name = "DirectorPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	_title = Label.new()
	_title.name = "Title"
	box.add_child(_title)
	var row := HBoxContainer.new()
	box.add_child(row)
	_back = _button(row, "Back", "◀ Назад", DialogueManager.back)
	_next = _button(row, "Next", "Дальше ▶", DialogueManager.advance)
	_outfit = OptionButton.new()
	_outfit.name = "Outfit"
	_outfit.item_selected.connect(_on_outfit)
	row.add_child(_outfit)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	# Первый столбец — подпись позы, первая строка — подписи эмоций.
	_grid.columns = DialogueValidator.EMOTIONS.size() + 1
	box.add_child(_grid)
	_status = Label.new()
	_status.name = "Status"
	box.add_child(_status)
	_note = Label.new()
	_note.name = "Note"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_note)


func _button(parent: Node, button_name: String, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.pressed.connect(on_press)
	parent.add_child(button)
	return button


## Перечитать после смены реплики или выбора.
func refresh() -> void:
	var run: DialogueRun = DialogueManager.current
	if run == null or not run.directing:
		visible = false
		return
	visible = true
	_title.text = "Режиссёр · %s · %s" % [run.id, run.node_id]
	_back.disabled = not run.can_go_back()
	_next.disabled = run.has_choices()
	var character: Dictionary = DataLoader.characters().get(run.stage, {}) as Dictionary
	var portrait: String = str(character.get("portrait", ""))
	_fill_outfits(run, portrait)
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	if run.is_call() or run.stage.is_empty() or run.node().has("fade"):
		_status.text = ""
		_note.text = "Звонок — на месте спрайта телефон." if run.is_call() else "В кадре никого: позу ставить некому."
		return
	_note.text = "" if not run.has_choices() else "Выбор: дальше — по ответу в окне диалога."
	var look: Dictionary = run.look()
	var outfit: String = _current_outfit()
	_grid.add_child(_caption(""))
	for emotion: String in DialogueValidator.EMOTIONS:
		_grid.add_child(_caption(emotion))
	for pose: String in DialogueValidator.POSES:
		_grid.add_child(_caption(pose))
		for emotion: String in DialogueValidator.EMOTIONS:
			_grid.add_child(_thumb(portrait, outfit, pose, emotion, look))
	_status.text = "%s: %s (%s) · %s (%s)" % [run.stage,
		look.get("pose", ""), _origin(run, "pose"),
		look.get("emotion", ""), _origin(run, "emotion")]


func _origin(run: DialogueRun, field: String) -> String:
	return "в этой реплике" if run.node().has(field) else "держится с прошлых"


func _caption(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _thumb(portrait: String, outfit: String, pose: String, emotion: String, look: Dictionary) -> Button:
	var button := Button.new()
	button.name = "Look_%s_%s" % [pose, emotion]
	button.custom_minimum_size = THUMB
	button.toggle_mode = true
	button.button_pressed = str(look.get("pose", "")) == pose and str(look.get("emotion", "")) == emotion
	button.tooltip_text = "%s · %s" % [pose, emotion]
	var path: String = DialogueDirector.sprite_file(portrait, outfit, pose, emotion)
	if ResourceLoader.exists(path):
		var full: Texture2D = load(path) as Texture2D
		var atlas := AtlasTexture.new()
		atlas.atlas = full
		var size: Vector2 = full.get_size()
		atlas.region = Rect2(FACE_REGION.position * size, FACE_REGION.size * size)
		button.icon = atlas
		button.expand_icon = true
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		button.text = "%s\n%s" % [pose, emotion]
		button.disabled = true
	button.pressed.connect(func() -> void: pick(pose, emotion))
	return button


## Выбрать сочетание: в узел и в файл. Ошибку — в строку статуса.
func pick(pose: String, emotion: String) -> void:
	var error: String = DialogueManager.direct_look(pose, emotion)
	if not error.is_empty():
		_status.text = error


func _fill_outfits(run: DialogueRun, portrait: String) -> void:
	var list: PackedStringArray = DialogueDirector.outfits(portrait) if not portrait.is_empty() else PackedStringArray()
	var wanted: String = run.preview_outfit
	if wanted.is_empty():
		wanted = str(CharacterSchedule.shown_entry(run.stage).get("outfit", DialogueSprite.DEFAULT_OUTFIT))
	_outfit.clear()
	for outfit: String in list:
		_outfit.add_item(outfit)
		if outfit == wanted:
			_outfit.select(_outfit.item_count - 1)
	_outfit.visible = not list.is_empty()


func _current_outfit() -> String:
	return _outfit.get_item_text(_outfit.selected) if _outfit.item_count > 0 and _outfit.selected >= 0 else DialogueSprite.DEFAULT_OUTFIT


func _on_outfit(index: int) -> void:
	var run: DialogueRun = DialogueManager.current
	if run == null:
		return
	run.preview_outfit = _outfit.get_item_text(index)
	EventBus.dialogue_node_changed.emit(run.id, run.node_id)
