extends CanvasLayer
## Окно диалогов поверх любой сцены и журнал реплик (`H`) (docs/tech/dialogue-format.md).
## Правил здесь нет: показывает `DialogueManager.current` и зовёт `advance()` / `choose()`.
##
## Текст набирается постепенно со скоростью из настроек; клик, пробел или Enter во время набора —
## вся строка сразу, после — следующая реплика. Термины `[[id]]` — ссылки, при наведении
## подсказка из глоссария.
##
## Оформление — своя тема окна (`DialogueSkin`, `data/themes/dialogue`, «тёплая ночь»): панель прижата к
## левому и нижнему краю экрана, ярлык имени — трапеция от её левого края. Имя — цветом персонажа из
## `data/characters.json`, термины — ролью `term`, без подчёркивания (не похоже на ссылку в браузере).
##
## Раскладка — макет B (art/characters-in-scenes.md, «Вид кадра диалога»): панель реплики у левого
## края, справа от неё спрайт того, кто в кадре, почти во всю высоту; под ними — размытый кадр.
## Кто в кадре, его поза и эмоция — `DialogueRun.stage` / `look()`, файл — `DialogueSprite`.

## Панель: правый край — доля ширины экрана, высота — `BOX_HEIGHT`. Талия спрайта
## (SPRITE_CENTER) — посередине между краем панели и краем экрана (разработчик, 14.12.2026).
const BOX_RIGHT: float = 0.58
## Две строки реплики и строка кнопок; размер один для всех реплик, чтобы окно не прыгало.
const BOX_HEIGHT: float = 114.0
## На столько окно поднято над нижним краем экрана (разработчик, 25.12.2026). Плашка доходит до края,
## и на этом месте — строка кнопок, отделённая от реплики линией.
const BOX_RISE: float = 31.0
const BOX_MARGIN: float = 12.0
## Варианты ответа — столбиком прямо над панелью у её правого края, снизу вверх (разработчик,
## 17.12.2026): ближе к тексту реплики, ярлык имени слева не задевают. Зазор до панели, px.
const CHOICES_GAP: float = 10.0
## Спрайт: высота — доля высоты экрана, низ уходит за край на долю высоты спрайта. Талия персонажа —
## в центре картинки (sprite_scene.center_waist), центр ставится на долю ширины экрана: во всех позах
## персонаж стоит на одном месте (разработчик, 14.12.2026).
const SPRITE_HEIGHT: float = 1.12
const SPRITE_DROP: float = 0.17
const SPRITE_CENTER: float = 0.79
## Плашка вместо спрайта, пока арта нет.
const PLAQUE_SIZE: Vector2 = Vector2(240, 320)
const CHOICES_WIDTH: float = 420.0
## Имя крупнее реплики (разработчик, 22.12.2026).
const SPEAKER_FONT_SIZE: int = 24
## Реплика: предел длины — docs/story/voice.md, «Длина реплики».
const TEXT_FONT_SIZE: int = 20
const CHOICE_FONT_SIZE: int = 18
const QUICK_FONT_SIZE: int = 15
const BASE_FONT_SIZE: int = 16
const JOURNAL_SIZE: Vector2 = Vector2(640, 420)
## Чёрный экран: кроме строк на нём ничего нет, поэтому крупнее реплики в окне (разработчик, 22.12.2026).
const BLACK_FONT_SIZE: int = 29
## Все размеры окна — для экрана такого размера; на другом они растут вместе с экраном (tech/resolution.md,
## «Окно диалога»): реплика — часть картинки, а не рабочего стола.
const DESIGN_SIZE: Vector2 = Vector2(1280, 720)
## Телефон у уха на время звонка: картинка и её место в кадре 2560×1440 (art/blender-scenes.md).
const PHONE_IMAGE: String = "res://assets/ui/phone/phone_call.png"
## Звонок начинается с гудка: окно и телефон у уха — когда герой ответил. Проходит сам, клик отвечает сразу.
const RING: String = "phone_ring"
const PHONE_LAYOUT: String = "res://assets/ui/phone/phone_call.json"
## Последним был чёрный экран: он проясняется, с.
const BLACK_EXIT_SECONDS: float = 0.5
## Смена кадра через чёрное (`through_black`): сколько держится полная темнота.
const BLACK_SECONDS: float = 0.25

var box: PanelContainer
## Панель, рамка, имя и варианты ответа вместе — чтобы уходили одним движением.
var _window: Control
## Разговор закончен, окно уходит (`_exit_begun` — уже началось); `_presence` — насколько ещё видно, 1…0.
var _exiting: bool = false
var _exit_begun: bool = false
var _presence: float = 1.0
## Спрайт с плавными переходами; `_sprite` — тот, что сейчас на экране.
var _swap: DialogueSpriteSwap
var _sprite: TextureRect
var _frame: DialogueFrame
## Черта между репликой и строкой кнопок.
var _rule: ColorRect
var _name_tab: DialogueNameTab
## Прозрачная подложка на весь экран: клик где угодно — дальше; сцена под диалогом не кликается.
var _blocker: Control
## Кадр под окном: свой фон диалога (узел `image`), размытие, плавная смена.
var _backdrop: DialogueBackdrop
## Телефон у уха при звонке — над фоном, под окном, не кликается.
var _phone: TextureRect
## Телефон звонит: таймер до ответа. null — не звонит.
var _ringing: SceneTreeTimer
var _ring_first: bool = false
var _ring_node: String = ""
## Чёрный экран со строками (узел `fade`).
var _black: DialogueBlackScreen
## Часы на чёрном (узел с `clock`): что было до промотки; пусто — часов нет.
var _clock_from: Dictionary = {}
var _clock: TimeSkip = null
## Прежний кадр, пока экран темнеет.
var _freeze: DialogueFreezeFrame
## Идёт смена кадра через чёрное; null — нет.
var _crossing: Tween
## Поле ввода (узел `input`) и строка с причиной отказа.
var _field: LineEdit
var _input_done: Button
var _input_error: Label
var _plaque: Panel
var _plaque_style: StyleBoxFlat
var _plaque_label: Label
var _name: Label
var _history: Button
var _menu: Button
var _text: RichTextLabel
var _choices: VBoxContainer
## Место вариантов ответа: столбик над правым краем панели, растёт вверх.
var _choices_area: Control
var _tooltip: DialogueHint
var _journal: PanelContainer
## Подложка под историей: клик мимо неё закрывает историю и дальше не идёт.
var _journal_shade: Control
var _journal_list: RichTextLabel
## Панель режиссёра (`direct` в консоли F1) — только в его режиме.
var _director: DirectorPanel
## Меню игры поверх окна (Esc во время разговора): сохранить, загрузить, в главное меню.
var _pause: PauseMenu
## Рот: обычный кадр и пара «говорит» (`…_talk.png`, может не быть); `_speaking` — реплика того, кто в
## кадре. Рот открыт, пока реплика печатается (разработчик, 21.12.2026).
var _rest_texture: Texture2D
var _talk_texture: Texture2D
var _speaking: bool = false
var _chars_per_second: float = AppSettings.DEFAULT_TEXT_SPEED
var _typing: float = 0.0
var _typing_sound: DialogueTypingSound
## Во сколько раз экран больше `DESIGN_SIZE`.
var _unit: float = 1.0
## Тема окна — всегда своя (`DialogueSkin.THEME_ID`).
var _theme_id: String = DialogueSkin.THEME_ID


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_apply_theme()
	_set_shown(false)
	_show_journal(false)
	EventBus.dialogue_started.connect(func(_id: String) -> void: _on_started())
	EventBus.settings_changed.connect(_read_settings)
	EventBus.dialogue_node_changed.connect(func(_id: String, _node: String) -> void: _on_node_changed())
	# Следующий разговор ждёт в очереди или уже начат двигателем сюжета (он слышит конец раньше окна) —
	# окно остаётся.
	EventBus.dialogue_ended.connect(func(id: String) -> void:
		if GameEnding.ends_with(id):
			# Мысль, ждавшая очереди, не должна открыться над главным меню.
			DialogueManager.drop()
			get_tree().change_scene_to_file(Screens.MAIN_MENU)
		if not DialogueManager.is_continuing():
			_exit())
	EventBus.dialogue_dropped.connect(func(_id: String) -> void: _close())
	_fit()
	get_viewport().size_changed.connect(_fit)
	get_viewport().size_changed.connect(_place_phone)
	get_viewport().size_changed.connect(_place_sprite)


## Конец разговора: окно, спрайт и размытие уходят плавно. Начинается со следующего кадра: диалог,
## начатый сразу следом, застаёт всё на месте. Подложка до конца ухода ловит клики.
func _exit() -> void:
	_exiting = true
	_exit_begun = false
	_typing_sound.stop()
	_close_panels()


func _begin_exit() -> void:
	_exit_begun = true
	_stop_crossing()
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus != null and _window.is_ancestor_of(focus):
		focus.release_focus()
	_speaking = false
	_update_mouth()
	if _black.visible:
		# Под чёрным ничего не видно — убрать сразу, проясняется сама темнота.
		_set_box(false)
		_swap.hide_sprite()
		_plaque.visible = false
		_phone.visible = false
		_backdrop.reset()
		return
	_swap.leave()
	_backdrop.change("", false, false, DialogueSpriteSwap.EXIT_SECONDS)


## Уход и возврат с полпути (новый разговор начался, пока окно уходило).
func _animate_exit(delta: float) -> void:
	if not _exiting and _presence >= 1.0:
		return
	if _exiting and not _exit_begun:
		_begin_exit()
	var seconds: float = BLACK_EXIT_SECONDS if _exiting and _black.visible else DialogueSpriteSwap.EXIT_SECONDS
	_set_presence(move_toward(_presence, 0.0 if _exiting else 1.0, minf(delta, DialogueSpriteSwap.MAX_STEP) / seconds))
	if _exiting and _presence <= 0.0:
		_set_shown(false)


func _set_presence(value: float) -> void:
	_presence = value
	# Панель стоит у нижнего края — туда и уходит, тем же ходом, что спрайт вбок.
	var shift: float = pow(1.0 - value, 3.0) * get_viewport().get_visible_rect().size.x * DialogueSpriteSwap.SLIDE_SHIFT
	_window.offset_top = shift
	_window.offset_bottom = shift
	for part: Control in [_window, _phone, _plaque]:
		part.modulate.a = value
	if _exiting and _black.visible:
		_black.modulate.a = value


func _close() -> void:
	_set_shown(false)
	_close_panels()


func _close_panels() -> void:
	_tooltip.visible = false
	_show_journal(false)
	if _pause.is_open():
		_pause.close()


## Скорость и стук текста. Зовётся и посреди разговора: настройки открываются из паузы.
func _read_settings() -> void:
	var settings := AppSettings.new()
	settings.load_from()
	_chars_per_second = settings.text_speed
	_typing_sound.enabled = settings.text_sound


func _on_started() -> void:
	_read_settings()
	_apply_theme()
	# Консоль под окном держит фокус — пробел уходил бы в неё, а не в разговор.
	get_viewport().gui_release_focus()
	_set_shown(true)
	# Новый звонок сначала звонит; разговор из сейва и режиссёр продолжают молча.
	var run: DialogueRun = DialogueManager.current
	_ring_first = run != null and run.is_call() and not run.resumed and not run.directing
	# С чёрного экрана прежнего разговора кадр проявляется — это сделает `_on_node_changed`.
	if not _black.visible:
		_open_picture()
		show_node()


func _ring(run: DialogueRun) -> void:
	_ring_first = false
	_ring_node = run.node_id
	_set_box(false)
	_phone.visible = false
	GameSound.play(RING)
	_ringing = get_tree().create_timer(GameSound.seconds_of(RING), false)
	_ringing.timeout.connect(_answer)


func is_ringing() -> bool:
	return _ringing != null


func _answer() -> void:
	if not is_ringing():
		return
	_stop_ringing()
	show_node()


func _stop_ringing() -> void:
	if not is_ringing():
		return
	_ringing.timeout.disconnect(_answer)
	_ringing = null
	GameSound.stop(RING)


## Разговор открывается на своей картинке. Начат за дверью — картинка проявляется прямо из темноты
## перехода, ходом двери; поднят из сейва — стоит сразу. Иначе под ней на миг видна сцена.
func _open_picture() -> void:
	var run: DialogueRun = DialogueManager.current
	if run == null or run.background.is_empty() or not ResourceLoader.exists(run.background):
		return
	if run.resumed:
		_backdrop.change(run.background, run.blur, true)
	elif ScreenVeil.is_dark():
		_backdrop.change(run.background, run.blur, false, ScreenVeil.DOOR_SECONDS)
		# Запас в два шага: темнота уходит, только когда картинка уже непрозрачна.
		ScreenVeil.stay_dark(ScreenVeil.DOOR_SECONDS + ScreenVeil.MAX_STEP * 2.0)


func _on_node_changed() -> void:
	var run: DialogueRun = DialogueManager.current
	if run == null:
		show_node()
		return
	# После чёрного экрана кадр всегда проявляется, даже без `through_black`.
	var from_black: bool = _black.visible and not is_crossing() and not run.node().has("fade")
	if from_black or bool(run.node().get("through_black", false)):
		_cross_black()
	else:
		show_node()


## Сменить кадр через чёрное: прежний гаснет, под чёрным ставится новый, реплика — когда он уже виден.
func _cross_black() -> void:
	_stop_crossing()
	_set_box(false)
	_crossing = create_tween()
	if _black.visible:
		_black.leave_text(_crossing)
	else:
		_freeze.hold()
		_black.open_empty()
		_crossing.tween_property(_black, "modulate:a", 1.0, DialogueBlackScreen.FADE_SECONDS)
	_crossing.tween_callback(func() -> void:
		var run: DialogueRun = DialogueManager.current
		_backdrop.change(run.background, run.blur, true)
		_phone.visible = run.is_call()
		_place_phone()
		# Собеседник уже на месте, когда кадр проявляется.
		_show_sprite(run.stage, run.look(), not run.is_call())
		_swap.finish())
	_crossing.tween_interval(BLACK_SECONDS)
	_crossing.tween_property(_black, "modulate:a", 0.0, DialogueBlackScreen.FADE_SECONDS)
	_crossing.tween_callback(show_node)


func _stop_crossing() -> void:
	if _crossing == null:
		return
	_crossing.kill()
	_crossing = null
	_black.close()
	_freeze.release()


## Показать текущий узел: говорящий, портрет, текст (набирается заново), выборы.
func show_node() -> void:
	_stop_crossing()
	_stop_clock()
	var run: DialogueRun = DialogueManager.current
	if run == null:
		_set_shown(false)
		return
	if _ring_first:
		_ring(run)
	if is_ringing():
		if run.node_id == _ring_node:
			return
		_stop_ringing()
	var node: Dictionary = run.node()
	_director.refresh()
	_place_choices()
	_backdrop.change(run.background, run.blur)
	_phone.visible = run.is_call()
	_place_phone()
	if node.has("fade"):
		if not _black.visible:
			_freeze.hold()
		_set_box(false)
		if bool(node.get("clock", false)) and not run.directing and not run.skip_from.is_empty():
			_black.show_line([""], 0, false)
			_clock_from = run.skip_from
			return
		var group: Dictionary = run.black_group()
		var lines: PackedStringArray = []
		for line: String in group["lines"] as Array:
			lines.append(DialogueText.plain(line))
		_black.show_line(lines, int(group["index"]), bool(node.get("cut", false)))
		return
	_black.close()
	_set_box(true)
	var speaker: String = str(node.get("speaker", ""))
	var character: Dictionary = DataLoader.characters().get(speaker, {}) as Dictionary
	var thought: bool = bool(node.get("thought", false))
	_name_tab.visible = not speaker.is_empty() and not thought
	_name.text = CharacterNames.display(speaker)
	_name.add_theme_color_override("font_color", _character_color(character, "text"))
	# Прежняя реплика могла оборваться с открытым ртом: перед сменой кадра — обычный, иначе одинаковый
	# спрайт засчитался бы новым и растворился бы сам в себя.
	_speaking = false
	_update_mouth()
	# Звонок: собеседника не видно — на его месте телефон у уха.
	_show_sprite(run.stage, run.look(), not run.is_call())
	_speaking = DialogueSprite.speaks(run.stage, node, run.is_call())
	var bb: String = _themed_terms(str(node.get("text", "")))
	# Мысль героя — курсивом и приглушённо: так её не спутать со сказанным вслух.
	_text.text = "[i][color=%s]%s[/color][/i]" % [_hex("text_dim"), bb] if thought else bb
	_text.visible_characters = 0 if _chars_per_second > 0.0 else -1
	_typing = 0.0
	_typing_sound.begin(_text.get_parsed_text(), _chars_per_second, thought)
	_fill_choices(run)
	_update_mouth()


func is_typing() -> bool:
	return _text.visible_characters >= 0 and _text.visible_characters < _text.get_total_character_count()


## Клик / пробел / Enter: набор идёт — показать всю строку; нет — дальше (если нет выборов).
func proceed() -> void:
	# Открыта история — первый клик только закрывает её, листает следующий (разработчик, 22.12.2026).
	if _journal.visible:
		toggle_journal()
		return
	# Кадр меняется — клик ждёт: иначе пролистнулась бы реплика, которой ещё не видно.
	if DialogueManager.current == null or is_crossing():
		return
	if is_ringing():
		_answer()
		return
	if _black.visible:
		# Бегущие часы не пропустить, как и во сне: дальше разговор идёт сам.
		if _clock_from.is_empty() and not _black.skip():
			DialogueManager.advance()
		return
	if is_typing():
		_text.visible_characters = -1
		_typing_sound.stop()
		_choices.visible = true
		_update_mouth()
		return
	if not DialogueManager.current.has_choices() and not DialogueManager.current.has_input():
		DialogueManager.advance()


func _process(delta: float) -> void:
	_animate_exit(delta)
	_run_clock(delta)
	if _freeze.visible and (not _black.visible or _black.modulate.a >= 1.0):
		_freeze.release()
	_frame.ready_mark = box.visible and not is_typing() and DialogueManager.current != null \
		and not DialogueManager.current.has_choices() and not DialogueManager.current.has_input()
	if not box.visible or not is_typing():
		return
	# Скорость «сразу» могли выбрать посреди реплики — остаток показываем целиком.
	_typing += delta * _chars_per_second if _chars_per_second > 0.0 else float(_text.get_total_character_count())
	var before: int = _text.visible_characters
	_text.visible_characters = int(_typing)
	# Под меню игры текст допечатывается молча.
	if not _pause.is_open():
		_typing_sound.advance(before, _text.visible_characters)
	if not is_typing():
		_choices.visible = true
		_update_mouth()


## Узел с часами (`clock`): экран стал чёрным — бегут часы, добежали — следующая реплика.
func _run_clock(delta: float) -> void:
	if _clock_from.is_empty() or _pause.is_open() or _black.modulate.a < 1.0:
		return
	if _clock == null:
		_clock = TimeSkip.between(_clock_from, TimeSkip.now())
		_black.add_child(_clock)
	_clock.advance(minf(delta, ScreenVeil.MAX_STEP))
	if _clock.is_done():
		_stop_clock()
		DialogueManager.advance()


func _stop_clock() -> void:
	_clock_from = {}
	if _clock != null:
		_clock.queue_free()
		_clock = null


func _set_shown(on: bool) -> void:
	_stop_crossing()
	_stop_clock()
	_stop_ringing()
	_exiting = false
	_set_box(on)
	_blocker.visible = on
	if not on:
		_typing_sound.stop()
		_set_presence(1.0)
		_backdrop.reset()
		_swap.hide_sprite()
		_plaque.visible = false
		_phone.visible = false
		_black.close()
		_choices_area.visible = false
		_director.visible = false


## Варианты ответа — столбиком над панелью; при режиссёре — правее его панели, чтобы не перекрывались.
func _place_choices() -> void:
	var directing: bool = _director.visible
	_director.reset_size()
	_choices_area.offset_left = _director.size.x + BOX_MARGIN * 2.0 if directing else 0.0
	var room: float = get_viewport().get_visible_rect().size.x * BOX_RIGHT - _choices_area.offset_left
	_choices.offset_left = -minf(CHOICES_WIDTH * _unit, room)


## Размеры окна под экран: шрифты, высота панели, поля.
func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	_unit = maxf(1.0, minf(view.x / DESIGN_SIZE.x, view.y / DESIGN_SIZE.y))
	var height: float = (BOX_HEIGHT + BOX_RISE) * _unit
	box.offset_top = -height
	_frame.offset_top = -height
	_frame.offset_bottom = -BOX_RISE * _unit
	_name_tab.offset_bottom = -height
	_choices_area.offset_bottom = -height - CHOICES_GAP * _unit
	box.add_theme_stylebox_override("panel", DialogueSkin.panel_box(_unit))
	_rule.custom_minimum_size.y = maxf(1.0, roundf(_unit))
	_name_tab.fit(_unit)
	_frame.unit = _unit
	# История и подсказка термина — тем же масштабом: шрифт по умолчанию темы окна.
	DialogueSkin.theme().default_font_size = _font(BASE_FONT_SIZE)
	_journal.custom_minimum_size = JOURNAL_SIZE * _unit
	for role: String in ["normal_font_size", "italics_font_size", "bold_font_size"]:
		_text.add_theme_font_size_override(role, _font(TEXT_FONT_SIZE))
	_name.add_theme_font_size_override("font_size", _font(SPEAKER_FONT_SIZE))
	for quick: Button in [_history, _menu]:
		quick.add_theme_font_size_override("font_size", _font(QUICK_FONT_SIZE))
	_black.font_size = _font(BLACK_FONT_SIZE)
	_place_choices()


func _font(size: int) -> int:
	return roundi(size * _unit)


## Панель реплики вместе с рамкой, ярлыком имени и вариантами ответа.
func _set_box(on: bool) -> void:
	box.visible = on
	_frame.visible = on
	_choices_area.visible = on
	if not on:
		_name_tab.visible = false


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


## Клик мимо истории: закрыть её, реплика под ней остаётся.
func _on_journal_shade(event: InputEvent) -> void:
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	if mouse != null and mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
		_journal_shade.accept_event()
		toggle_journal()


## Открыта история — пробел, Enter и Esc только закрывают её. Здесь, раньше интерфейса: иначе Enter отправил
## бы имя из поля ввода под историей, а Esc в комнате открыл бы меню игры.
func _input(event: InputEvent) -> void:
	if not _journal.visible or _pause.is_open():
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		toggle_journal()


func _unhandled_input(event: InputEvent) -> void:
	# Пока открыто меню игры, окно не реагирует: Esc закрывает меню, остальные клавиши — меню.
	if _pause.is_open():
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_pause.back()
		return
	# Esc во время разговора — меню игры поверх окна (комната и стол Esc в разговоре пропускают).
	if DialogueManager.is_active() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_pause.open()
		return
	if (box.visible or _black.visible) and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		proceed()
		return
	# H — журнал реплик, но не пока игрок печатает (буквы в поле ввода — это текст).
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_H and not _typing_in_field():
		get_viewport().set_input_as_handled()
		toggle_journal()


func _show_journal(on: bool) -> void:
	_journal.visible = on
	_journal_shade.visible = on


func toggle_journal() -> void:
	_show_journal(not _journal.visible)
	# Поле ввода под историей не должно ловить буквы; закрыли — курсор снова в нём.
	if _journal.visible:
		get_viewport().gui_release_focus()
	elif input_field() != null and input_field().is_visible_in_tree():
		input_field().grab_focus()
	if not _journal.visible:
		return
	var lines: PackedStringArray = []
	for entry: Dictionary in DialogueRun.journal():
		var speaker: String = str(entry.get("speaker", ""))
		var text: String = DialogueText.tint_names(_escape_bb(str(entry.get("marked", entry.get("text", "")))), _hero_hex())
		if bool(entry.get("choice", false)):
			lines.append("[color=%s]→ %s[/color]" % [_hex("text_dim"), text])
			continue
		if speaker.is_empty():
			lines.append(text)
			continue
		# Подпись — какой она была на момент реплики («???» до знакомства); цвет — персонажа.
		var name: String = str(entry.get("name", CharacterNames.display(speaker)))
		var tint: Color = _character_color(DataLoader.characters().get(speaker, {}) as Dictionary, "text")
		lines.append("[color=#%s][b]%s:[/b][/color] %s" % [tint.to_html(false), _escape_bb(name), text])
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
		# Во всю ширину столбца и текстом слева: варианты читаются списком, длинный — переносится.
		var button := DialogueChoiceButton.new()
		button.name = "Choice_%d" % i
		button.theme_type_variation = "DialogueChoice"
		button.add_theme_font_size_override("font_size", _font(CHOICE_FONT_SIZE))
		button.chevron_color = DialogueSkin.color("text_dim")
		button.chevron_hover = DialogueSkin.color("accent")
		button.chevron_pressed = DialogueSkin.color("panel")
		button.text = DialogueText.plain(str((visible_choices[i] as Dictionary).get("text", "")))
		button.pressed.connect(func() -> void: DialogueManager.choose(i))
		_choices.add_child(button)
	_choices.visible = not is_typing()


## Поле ввода на месте выборов (как в Ren'Py): «Готово» доступно, когда набрано не меньше `min`.
func _add_input(run: DialogueRun) -> void:
	var spec: Dictionary = run.node().get("input", {}) as Dictionary
	var min_len: int = int(spec.get("min", DialogueInput.DEFAULT_MIN))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_field = LineEdit.new()
	_field.name = "Input"
	_field.add_theme_font_size_override("font_size", _font(CHOICE_FONT_SIZE))
	_field.max_length = int(spec.get("max", DialogueInput.DEFAULT_MAX))
	_field.placeholder_text = str(spec.get("hint", ""))
	# Введено раньше (собеседник переспросил) — стоит в поле: поправить букву, а не писать заново.
	_field.text = str(GameState.get_var_or(str(spec.get("var", "")), ""))
	_field.caret_column = _field.text.length()
	# Enter с отказом («слишком коротко») не должен отбирать у поля курсор: игрок печатает дальше.
	_field.keep_editing_on_text_submit = true
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_field)
	_input_done = Button.new()
	_input_done.name = "InputDone"
	_input_done.add_theme_font_size_override("font_size", _font(CHOICE_FONT_SIZE))
	_input_done.text = Loc.t("Готово")
	_input_done.theme_type_variation = "AccentButton"
	_input_done.disabled = _field.text.length() < min_len
	row.add_child(_input_done)
	_choices.add_child(row)
	_input_error = Label.new()
	_input_error.name = "InputError"
	_input_error.add_theme_color_override("font_color", GameTheme.color("danger", _theme_id))
	_choices.add_child(_input_error)
	_field.text_changed.connect(func(text: String) -> void:
		_input_done.disabled = text.strip_edges().length() < min_len
		_input_error.text = "")
	_field.text_submitted.connect(func(_text: String) -> void: submit_input())
	_input_done.pressed.connect(submit_input)
	_choices.visible = not is_typing()
	# Отложенно и с проверкой: к следующему кадру поле могло уйти (диалог сброшен, загрузка).
	var field: LineEdit = _field
	(func() -> void:
		if is_instance_valid(field) and field.is_inside_tree():
			field.grab_focus()).call_deferred()


## Отправить набранное: отказ — причина под полем, принято — диалог идёт дальше.
func submit_input() -> void:
	if _field == null or not is_instance_valid(_field):
		return
	var error: String = DialogueManager.submit(_field.text)
	if not error.is_empty() and is_instance_valid(_input_error):
		_input_error.text = error


## Спрайт того, кто в кадре: файл по наряду из расписания, позе и эмоции; тон времени суток
## вполсилы. Файла нет — плашка цветом персонажа с именем, позой и эмоцией.
func _show_sprite(who: String, look: Dictionary, shown: bool) -> void:
	var character: Dictionary = DataLoader.characters().get(who, {}) as Dictionary
	shown = shown and not who.is_empty()
	var pose: String = str(look.get("pose", DialogueRun.DEFAULT_POSE))
	var emotion: String = str(look.get("emotion", DialogueRun.DEFAULT_EMOTION))
	var outfit: String = str(CharacterSchedule.shown_entry(who).get("outfit", "")) if shown else ""
	# Режиссёр смотрит спрайты в выбранном наряде, а не по расписанию.
	if shown and DialogueManager.current != null and not DialogueManager.current.preview_outfit.is_empty():
		outfit = DialogueManager.current.preview_outfit
	var path: String = DialogueSprite.path(str(character.get("portrait", "")), outfit, pose, emotion,
		func(p: String) -> bool: return ResourceLoader.exists(p)) if shown else ""
	_plaque.visible = shown and path.is_empty()
	_rest_texture = null
	_talk_texture = null
	if not path.is_empty():
		var texture: Texture2D = load(path) as Texture2D
		_rest_texture = texture
		var talk: String = DialogueSprite.talk_path(path, func(p: String) -> bool: return ResourceLoader.exists(p))
		_talk_texture = load(talk) as Texture2D if not talk.is_empty() else null
		_swap.change(who, texture, DialogueSprite.tone(Clock.time_of_day(), DataLoader.balance()), _sprite_rect(texture))
		return
	# Собеседник прежнего разговора вот-вот снова заговорит — ждёт на месте, иначе уходит плавно.
	var run: DialogueRun = DialogueManager.current
	if shown or run == null or run.is_call():
		_swap.hide_sprite()
	elif _swap.who() == run.coming_on_stage():
		_swap.stay()
	else:
		_swap.leave()
	if shown:
		_plaque_style.bg_color = _character_color(character, "panel_raised").darkened(0.4)
		_plaque_label.text = "%s\n(%s, %s)" % [CharacterNames.display(who), pose, emotion]


## Рот открыт, только пока печатается реплика того, кто в кадре: конец набора, клик «вся строка», чужая
## реплика, мысль, выбор — обычный кадр. Пары нет — всегда обычный.
func _update_mouth() -> void:
	if _rest_texture == null:
		return
	var open: bool = _speaking and _talk_texture != null and box.visible and is_typing()
	_swap.set_face(_talk_texture if open else _rest_texture)


## Рот сейчас открыт (для тестов).
func mouth_open() -> bool:
	return _talk_texture != null and _sprite.texture == _talk_texture


## Спрайт справа от панели: высота от высоты экрана, ширина — по пропорциям картинки, центр картинки
## (талия) — на одном месте во всех позах.
func _place_sprite() -> void:
	if _swap == null or not _sprite.visible or _sprite.texture == null:
		return
	_swap.place(_sprite_rect(_sprite.texture))


func _sprite_rect(texture: Texture2D) -> Rect2:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var tex: Vector2 = texture.get_size()
	var height: float = view.y * SPRITE_HEIGHT
	var width: float = height * tex.x / tex.y
	return Rect2(Vector2(view.x * SPRITE_CENTER - width * 0.5, view.y + height * SPRITE_DROP - height), Vector2(width, height))


func _on_meta_hover(meta: Variant) -> void:
	var id: String = str(meta).trim_prefix(DialogueText.TERM_PREFIX)
	var hint: String = DialogueText.hint(id)
	if hint.is_empty():
		return
	# Кончик хвостика — чуть выше курсора: подсказка не закрывает само слово.
	_tooltip.show_at(DialogueText.title(id), hint, _text.get_global_mouse_position() + Vector2(0, -14))


## Цвет персонажа из данных; не задан — роль темы `fallback_role`.
func _character_color(character: Dictionary, fallback_role: String) -> Color:
	var value: String = str(character.get("color", ""))
	return Color(value) if not value.is_empty() else GameTheme.color(fallback_role, _theme_id)


func _hex(role: String) -> String:
	return "#" + GameTheme.color(role, _theme_id).to_html(false)


## Цвет имени героя: им же оно выделено внутри чужих реплик.
func _hero_hex() -> String:
	var hero: Dictionary = DataLoader.characters().get(DialogueRun.HERO, {}) as Dictionary
	return "#" + _character_color(hero, "text").to_html(false)


## Термины в окне — цвет роли `term` темы окна.
func _themed_terms(text: String) -> String:
	return DialogueText.to_bbcode(text, _hex("term"), false, _hero_hex())


## Квадратные скобки в тексте журнала — буквами, не разметкой.
func _escape_bb(text: String) -> String:
	return text.replace("[", "[lb]")


func _typing_in_field() -> bool:
	var focus: Control = get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func _build() -> void:
	_typing_sound = DialogueTypingSound.new()
	add_child(_typing_sound)
	_backdrop = DialogueBackdrop.new()
	add_child(_backdrop)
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
	# Спрайт и плашка — над фоном и телефоном, под панелью: рука у края спрайта может зайти под панель.
	_swap = DialogueSpriteSwap.new()
	add_child(_swap)
	_sprite = _swap.current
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
	_freeze = DialogueFreezeFrame.new()
	add_child(_freeze)
	# Чёрное закрывает и фон, и телефон, и собеседника.
	_black = DialogueBlackScreen.new()
	add_child(_black)

	_window = Control.new()
	_window.name = "Window"
	_window.set_anchors_preset(Control.PRESET_FULL_RECT)
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_window)
	box = PanelContainer.new()
	box.name = "DialogueBox"
	_anchor_box(box)
	box.gui_input.connect(_on_click)
	_window.add_child(box)
	_frame = DialogueFrame.new()
	_anchor_box(_frame)
	_window.add_child(_frame)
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
	# Термин — цветом, без подчёркивания: подчёркнутое читается как ссылка в браузере (разработчик).
	_text.meta_underlined = false
	_text.meta_hover_started.connect(_on_meta_hover)
	_text.meta_hover_ended.connect(func(_meta: Variant) -> void: _tooltip.visible = false)
	column.add_child(_text)
	_rule = ColorRect.new()
	_rule.name = "Rule"
	_rule.color = DialogueSkin.color("border").lerp(DialogueSkin.color("panel"), 0.35)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_rule)
	# Строка кнопок окна, как в Ren'Py: журнал реплик и меню игры — интерфейс комнаты в разговоре спрятан.
	var quick := HBoxContainer.new()
	quick.name = "QuickMenu"
	quick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quick.add_theme_constant_override("separation", 18)
	column.add_child(quick)
	_history = _quick_button(quick, "History", Loc.t("История"), toggle_journal)
	_menu = _quick_button(quick, "DialogueMenu", Loc.t("Меню"), func() -> void: _pause.open())

	# Имя говорящего — ярлыком над левым краем панели.
	# Ярлык — от левого края панели (и экрана), низом на её верхней линии.
	_name_tab = DialogueNameTab.new()
	_name_tab.anchor_top = 1.0
	_name_tab.anchor_bottom = 1.0
	_name_tab.offset_left = 0.0
	_name_tab.offset_bottom = -BOX_HEIGHT
	_name_tab.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_name_tab.visible = false
	_window.add_child(_name_tab)
	_name = Label.new()
	_name.name = "Speaker"
	# Имя — шрифтом заголовков (IBM Plex Mono SemiBold), реплика — обычным.
	_name.add_theme_font_override("font", GameTheme.font("heading"))
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_tab.add_child(_name)

	_choices_area = Control.new()
	_choices_area.name = "ChoicesArea"
	_choices_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices_area.anchor_right = BOX_RIGHT
	_choices_area.anchor_bottom = 1.0
	_choices_area.offset_bottom = -BOX_HEIGHT - CHOICES_GAP
	_choices_area.visible = false
	_window.add_child(_choices_area)
	_choices = VBoxContainer.new()
	_choices.name = "Choices"
	_choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices.add_theme_constant_override("separation", 8)
	# Низом к панели, правым краем — к её правому краю; новые варианты добавляются сверху.
	_choices.anchor_left = 1.0
	_choices.anchor_right = 1.0
	_choices.anchor_top = 1.0
	_choices.anchor_bottom = 1.0
	_choices.offset_left = -CHOICES_WIDTH
	_choices.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_choices.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_choices_area.add_child(_choices)

	_tooltip = DialogueHint.new()
	add_child(_tooltip)

	_journal_shade = Control.new()
	_journal_shade.name = "JournalShade"
	_journal_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_journal_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_journal_shade.gui_input.connect(_on_journal_shade)
	add_child(_journal_shade)
	_journal = PanelContainer.new()
	_journal.name = "Journal"
	_journal.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_journal.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_journal.grow_vertical = Control.GROW_DIRECTION_BOTH
	var journal_box := VBoxContainer.new()
	journal_box.add_theme_constant_override("separation", 8)
	_journal.add_child(journal_box)
	# Заголовок с крестиком: закрыть — крестик, снова H, Esc или клик мимо окна.
	var header := HBoxContainer.new()
	journal_box.add_child(header)
	var title := Label.new()
	title.name = "Title"
	title.text = Loc.t("История")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", GameTheme.font("heading"))
	header.add_child(title)
	var close := Button.new()
	close.name = "Close"
	close.text = "✕"
	close.tooltip_text = Loc.t("Закрыть (H)")
	close.theme_type_variation = "DialogueQuick"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(toggle_journal)
	header.add_child(close)
	journal_box.add_child(HSeparator.new())
	_journal_list = RichTextLabel.new()
	_journal_list.name = "Lines"
	_journal_list.bbcode_enabled = true
	_journal_list.add_theme_constant_override("line_separation", 8)
	# Имена в истории — полужирным того же шрифта.
	var bold := FontVariation.new()
	bold.base_font = GameTheme.font("body")
	bold.variation_embolden = 0.6
	_journal_list.add_theme_font_override("bold_font", bold)
	_journal_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_journal_list.scroll_following = true
	_journal_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_box.add_child(_journal_list)
	add_child(_journal)
	_director = DirectorPanel.new()
	_director.visible = false
	_director.position = Vector2(BOX_MARGIN, BOX_MARGIN)
	add_child(_director)
	# Меню игры — последним, поверх всего окна.
	_pause = PauseMenu.new()
	_pause.theme = GameTheme.build()
	_pause.main_menu_requested.connect(func() -> void:
		DialogueManager.drop()
		get_tree().change_scene_to_file(Screens.MAIN_MENU))
	add_child(_pause)


func _quick_button(row: Container, node_name: String, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.theme_type_variation = "DialogueQuick"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(on_press)
	row.add_child(button)
	return button


## Панель и её рамка — прижаты к левому и нижнему краю экрана, правый край — доля ширины экрана.
func _anchor_box(control: Control) -> void:
	control.anchor_left = 0.0
	control.anchor_right = BOX_RIGHT
	control.anchor_top = 1.0
	control.anchor_bottom = 1.0
	control.offset_left = 0.0
	control.offset_right = 0.0
	control.offset_top = -BOX_HEIGHT
	control.offset_bottom = 0.0


## Оформление окна — его тема (`DialogueSkin`), собирается один раз.
func _apply_theme() -> void:
	if box.has_theme_stylebox_override("panel"):
		return
	var built: Theme = DialogueSkin.theme()
	for control: Control in [box, _name_tab, _choices_area, _tooltip, _journal]:
		control.theme = built
	box.add_theme_stylebox_override("panel", DialogueSkin.panel_box())
	_name_tab.fill = DialogueSkin.color("panel")
	_name_tab.line = DialogueSkin.line()
	_frame.color = DialogueSkin.color("accent")
	_tooltip.add_theme_stylebox_override("panel", DialogueSkin.floating_box(12.0))
	_tooltip.fill = DialogueSkin.color("panel")
	_tooltip.line = DialogueSkin.line()
	_tooltip.title.add_theme_color_override("font_color", DialogueSkin.color("term"))
	_tooltip.title.add_theme_font_override("font", GameTheme.font("heading"))
	_journal.add_theme_stylebox_override("panel", DialogueSkin.floating_box(18.0))
	(_journal.find_child("Title", true, false) as Label).add_theme_color_override("font_color", DialogueSkin.color("accent"))
	_plaque_style.border_color = DialogueSkin.color("border")
	_plaque_style.set_border_width_all(1)
	_plaque_style.set_corner_radius_all(3)
	_plaque_label.add_theme_color_override("font_color", DialogueSkin.color("text"))


## Для тестов: текст реплики и подписи как их видит игрок.
func shown_text() -> String:
	return _text.get_parsed_text()


func backdrop_visible() -> bool:
	return not _backdrop.path().is_empty()


## Разговор закончен, окно ещё уходит.
func is_exiting() -> bool:
	return _exiting


func phone_visible() -> bool:
	return _phone.visible


func portrait_shown() -> bool:
	return _sprite.visible or _plaque.visible


func sprite_path() -> String:
	return _sprite.texture.resource_path if _sprite.visible and _sprite.texture != null else ""


## Собеседник в кадре для картинки сохранения: {texture, rect — доли экрана, tone}; пусто — никого.
func sprite_for_save() -> Dictionary:
	if not _sprite.visible or _rest_texture == null:
		return {}
	var view: Vector2 = get_viewport().get_visible_rect().size
	var rect: Rect2 = _sprite_rect(_rest_texture)
	return {"texture": _rest_texture, "rect": Rect2(rect.position / view, rect.size / view), "tone": _sprite.modulate}


func blur_visible() -> bool:
	return _backdrop.is_blurred()


func fade_text() -> String:
	return _black.text()


func is_crossing() -> bool:
	return _crossing != null


## Переходы закончены: следующий клик листает.
func is_settled() -> bool:
	return not is_crossing() and not _exiting and _presence >= 1.0 and _black.is_settled() and not _backdrop.is_changing()


## Насколько темно сейчас: 0 — кадр виден целиком, 1 — чёрный экран.
func darkness() -> float:
	return _black.modulate.a if _black.visible else 0.0


func backdrop_path() -> String:
	return _backdrop.path()


func input_field() -> LineEdit:
	return _field if _field != null and is_instance_valid(_field) else null


func speaker_text() -> String:
	return _name.text if _name_tab.visible else ""


func journal_text() -> String:
	return _journal_list.get_parsed_text()


func pause_menu() -> PauseMenu:
	return _pause


func journal_visible() -> bool:
	return _journal.visible


func typing_sound() -> DialogueTypingSound:
	return _typing_sound


func set_speed(chars_per_second: float) -> void:
	_chars_per_second = chars_per_second
