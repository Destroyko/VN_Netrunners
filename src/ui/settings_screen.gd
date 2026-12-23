extends Control
## Настройки: один экран с разделами «Игра», «Дисплей», «Звук».
##
## Вся логика — в AppSettings (src/core/app_settings.gd), здесь только показ и ввод.
## Сохраняем сразу при изменении: отдельная кнопка «Применить» на двух настройках —
## лишний шаг, на котором игрок теряет изменения, если уйдёт назад.

signal closed

## Правый столбец: поля всех строк одной ширины и начинаются на одной линии.
const FIELD_WIDTH: float = 230.0
const VALUE_WIDTH: float = 52.0
const SECTION_HEIGHT: float = 38.0

## Открыты поверх игры из паузы: позади сцена, «Назад» возвращает в паузу, а не в главное меню.
var in_game: bool = false

var _settings := AppSettings.new()

@onready var _volume: HSlider = $Rows/VolumeRow/Volume
@onready var _volume_value: Label = $Rows/VolumeRow/Value
@onready var _fullscreen: CheckButton = $Rows/Fullscreen
@onready var _ui_scale: OptionButton = $Rows/ScaleRow/Scale
@onready var _resolution: OptionButton = $Rows/ResolutionRow/Resolution


func _ready() -> void:
	_settings.load_from()

	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.value = _settings.master_volume
	_fullscreen.button_pressed = _settings.fullscreen
	_update_volume_label()
	_fill_ui_scales()
	_fill_resolutions()

	_volume.value_changed.connect(_on_volume_changed)
	_fullscreen.toggled.connect(_on_fullscreen_toggled)
	_ui_scale.item_selected.connect(_on_ui_scale_selected)
	_resolution.item_selected.connect(_on_resolution_selected)
	_add_text_speed()
	_add_text_sound()
	_add_menu_animation()
	_add_language()
	$Rows/Back.pressed.connect(_on_back)
	MenuPanel.attach(self, $Rows, not in_game)
	get_viewport().size_changed.connect(_fit_fields)
	_fit_fields()


func _fit_fields() -> void:
	var unit: float = RoomHud.unit_for(get_viewport_rect().size)
	for row: Node in $Rows.get_children():
		if str(row.name).ends_with("Section"):
			(row as Control).custom_minimum_size.y = roundf(SECTION_HEIGHT * unit)
		elif row is HBoxContainer:
			var field: Control = row.get_child(1) as Control
			field.custom_minimum_size.x = roundf(FIELD_WIDTH * unit)
	var gap: float = float(($Rows/VolumeRow as HBoxContainer).get_theme_constant("separation"))
	_volume_value.custom_minimum_size.x = roundf(VALUE_WIDTH * unit)
	_volume.custom_minimum_size.x -= _volume_value.custom_minimum_size.x + gap


## Скорость текста в диалогах (docs/tech/dialogue-format.md): строка собирается кодом, чтобы не
## править сцену ради одного выпадающего списка.
func _add_text_speed() -> void:
	var row := HBoxContainer.new()
	row.name = "TextSpeedRow"
	var label := Label.new()
	label.text = Loc.t("Скорость текста")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var speed := OptionButton.new()
	speed.name = "TextSpeed"
	for item: Dictionary in AppSettings.TEXT_SPEEDS:
		speed.add_item(Loc.t(str(item["title"])))
		speed.set_item_metadata(speed.item_count - 1, float(item["cps"]))
		if is_equal_approx(float(item["cps"]), _settings.text_speed):
			speed.select(speed.item_count - 1)
	speed.item_selected.connect(func(index: int) -> void:
		_settings.text_speed = float(speed.get_item_metadata(index))
		_apply_and_save())
	row.add_child(speed)
	$Rows.add_child(row)
	$Rows.move_child(row, $Rows/DisplaySection.get_index())


## Выключатель стука, с которым печатается реплика (docs/art/sound-list.md, «Звук текста»).
func _add_text_sound() -> void:
	var toggle := CheckButton.new()
	toggle.name = "TextSound"
	toggle.text = Loc.t("Звук набора текста")
	toggle.button_pressed = _settings.text_sound
	toggle.toggled.connect(func(pressed: bool) -> void:
		_settings.text_sound = pressed
		_apply_and_save())
	$Rows.add_child(toggle)
	$Rows.move_child(toggle, $Rows/Spacer.get_index())


## Живой город за меню можно остановить: слабому компьютеру хватит неподвижной картинки.
func _add_menu_animation() -> void:
	var toggle := CheckButton.new()
	toggle.name = "MenuAnimation"
	toggle.text = Loc.t("Анимация фона в меню")
	toggle.button_pressed = _settings.menu_animation
	toggle.toggled.connect(func(pressed: bool) -> void:
		_settings.menu_animation = pressed
		_apply_and_save())
	$Rows.add_child(toggle)
	$Rows.move_child(toggle, $Rows/ScaleRow.get_index() + 1)


## Язык (docs/tech/localization.md): строка есть, только когда выбирать есть из чего.
func _add_language() -> void:
	var languages: PackedStringArray = Loc.available()
	if languages.size() < 2:
		return
	var row := HBoxContainer.new()
	row.name = "LanguageRow"
	var label := Label.new()
	label.text = Loc.t("Язык")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var choice := OptionButton.new()
	choice.name = "Language"
	var current: String = _settings.language if not _settings.language.is_empty() else Loc.system_default()
	for lang: String in languages:
		choice.add_item(Loc.language_name(lang))
		choice.set_item_metadata(choice.item_count - 1, lang)
		if lang == current:
			choice.select(choice.item_count - 1)
	choice.item_selected.connect(func(index: int) -> void:
		_settings.language = str(choice.get_item_metadata(index))
		_apply_and_save())
	row.add_child(choice)
	$Rows.add_child(row)
	$Rows.move_child(row, $Rows/DisplaySection.get_index())


## Список разрешений: только те, что влезают в экран, плюс «по размеру окна» —
## его выбирает тот, кто тянул окно мышкой.
func _fill_resolutions() -> void:
	_resolution.clear()
	_resolution.add_item(Loc.t("По размеру окна"))
	_resolution.set_item_metadata(0, AppSettings.RESOLUTION_WINDOW)

	var screen: Vector2i = (
		DisplayServer.screen_get_size()
		if DisplayServer.get_name() != "headless"
		else Vector2i(1920, 1080)
	)
	for item: Dictionary in AppSettings.resolutions_for_screen(screen):
		var size: Vector2i = item["size"] as Vector2i
		_resolution.add_item("%d×%d (%s)" % [size.x, size.y, item["aspect"]])
		_resolution.set_item_metadata(_resolution.item_count - 1, size)

	for index: int in _resolution.item_count:
		if (_resolution.get_item_metadata(index) as Vector2i) == _settings.resolution:
			_resolution.select(index)
			return
	_resolution.select(0)


func _on_resolution_selected(index: int) -> void:
	_settings.set_resolution(_resolution.get_item_metadata(index) as Vector2i)
	_apply_and_save()


## Масштаб интерфейса: «Авто» плюс фиксированные значения (docs/tech/resolution.md).
func _fill_ui_scales() -> void:
	_ui_scale.clear()
	_ui_scale.add_item(Loc.t("Авто"))
	_ui_scale.set_item_metadata(0, AppSettings.UI_SCALE_AUTO)
	for scale: float in AppSettings.UI_SCALES:
		_ui_scale.add_item("%d%%" % roundi(scale * 100.0))
		_ui_scale.set_item_metadata(_ui_scale.item_count - 1, scale)
	for index: int in _ui_scale.item_count:
		if is_equal_approx(float(_ui_scale.get_item_metadata(index)), _settings.ui_scale):
			_ui_scale.select(index)
			return
	_ui_scale.select(0)


func _on_ui_scale_selected(index: int) -> void:
	_settings.set_ui_scale(float(_ui_scale.get_item_metadata(index)))
	_apply_and_save()


func _on_volume_changed(value: float) -> void:
	_settings.set_master_volume(value)
	_update_volume_label()
	_apply_and_save()


func _on_fullscreen_toggled(pressed: bool) -> void:
	_settings.fullscreen = pressed
	_apply_and_save()


func _update_volume_label() -> void:
	_volume_value.text = "%d%%" % roundi(_settings.master_volume * 100.0)


func _apply_and_save() -> void:
	_settings.apply(get_window())
	var err: Error = _settings.save_to()
	if err != OK:
		push_error("Настройки не сохранились: ошибка %d" % err)
	EventBus.settings_changed.emit()


func _on_back() -> void:
	if in_game:
		closed.emit()
		return
	get_tree().change_scene_to_file(Screens.MAIN_MENU)
