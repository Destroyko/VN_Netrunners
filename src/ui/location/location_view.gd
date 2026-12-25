extends Control
## Сцена локации (docs/gameplay/locations.md): фон и объекты под клик из `data/locations/`.
## Правил здесь нет — только показ и передача кликов: переходы в `Locations`, ПК в `Room` и
## `PcPower`, сон в `Rest`, предметы в `Inventory`.
##
## Что делает объект, решает его `kind`:
## - `monitor` — сразу за компьютер (если включён), без лишнего шага (плейтест M2);
## - `system_block` — меню: питание, гнездо USB, детали; флешку можно и перетащить из инвентаря
##   прямо на системный блок (inventory.md);
## - `bed` — телефон с будильником: «спать» или «почитать» (docs/gameplay/time.md); открыты
##   ворота `gate.sleep_now` — герой сразу ложится;
## - `bench` — тот же телефон, но спать здесь нельзя: «подождать» или «почитать»;
## - `container` — инвентарь и рядом содержимое контейнера (холодильник, стеллаж);
## - `door` — сразу в другую локацию (или «заперто»); `turn` — то же, но это поворот к другому
##   кадру комнаты: плашка у края экрана; `back` — то же, плашка внизу по центру
##   («В коридор», «Отойти от ПК») — обе рисует `PassageButton`;
## - `look` — мысль героя в окне диалога; `dialogue` — диалог новеллы.
## - `character` — персонаж по расписанию (`CharacterSchedule`): разговор в окне диалога, темы выбирает
##   игрок (`CharacterTopics`). Есть кадр с персонажем — он нарисован в фоне и ловит клик по маске. Его комната
##   закрылась, пока герой в ней, — затемнение и герой в соседней локации.
##
## Арта пока нет: фон — цвет из данных, объект — полупрозрачная плашка с подписью. Появится
## картинка по пути из данных — встанет сама, код менять не нужно.

var _background: ColorRect
var _background_art: TextureRect
## Прежний кадр поверх нового: гаснет, когда персонаж переходит из кадра в спрайт и обратно.
var _leaving_art: TextureRect
var _art_tween: Tween
var _objects: Control
## Интерфейс поверх сцены: карточка, значки, строка цели, строка сообщений.
var _hud: RoomHud
var _card: SceneCard
var _output: Label
var _pause: PauseMenu
## Какие объекты сейчас нарисованы: перестраиваем, только если набор изменился.
var _shown_ids: PackedStringArray = []
## Какой фон показан: меняем, только когда сменилось время суток или локация.
var _shown_background: String = ""
## Минута игры, когда кадр сверяли с часами в последний раз.
var _shown_at: int = 0
## С кем шёл разговор, когда фон показали.
var _shown_talking: String = ""
## Какое время суток на показанном фоне.
var _shown_time: String = ""
## Идёт затемнение «пора к себе»: второй раз не запускать.
var _evicting: bool = false
## Сюжет перевёл героя в другое место: экран темнеет, прежний кадр ещё на месте.
var _moving: bool = false

## За сколько персонаж пропадает из кадра, пока выезжает его спрайт, с.
const TALK_FADE_SECONDS: float = 0.3
## За сколько меняется свет на границе времени суток, с.
const LIGHT_FADE_SECONDS: float = 1.0
## Прошло больше минут разом (сон, ожидание) — это не «на глазах»: свет меняется сразу, персонажи расходятся.
const ON_WATCH_MAX_STEP: int = 10
const EVICT_THOUGHT: String = "room_closed"
## То же ночью (`Locations.TIME_NIGHT`): только тогда герой вспоминает про поздний час.
const EVICT_THOUGHT_LATE: String = "room_closed_late"


func _ready() -> void:
	_build()
	_pause = PauseMenu.new()
	_pause.main_menu_requested.connect(_on_menu)
	# Свой слой: экран ПК на мониторе, подписи и телефон лежат слоями выше комнаты и закрывали бы меню.
	var over := CanvasLayer.new()
	over.name = "PauseLayer"
	over.layer = PauseMenu.LAYER
	add_child(over)
	over.add_child(_pause)
	DebugConsole.attach(self)
	PhoneOverlay.attach(self)
	# Сон и ожидание идут из будильника в телефоне; который теперь час, видно на карточке слева вверху.
	EventBus.rested.connect(_on_rested)
	EventBus.location_entered.connect(func(_id: String) -> void: _on_location_entered())
	# Условия объектов могли измениться (флаг, этап квеста, конец диалога) — перепроверить видимость.
	EventBus.flag_changed.connect(func(_flag: String, _value: bool) -> void: _refresh_scene())
	EventBus.quest_stage_changed.connect(func(_q: String, _s: String) -> void: _refresh_scene())
	EventBus.dialogue_ended.connect(func(_id: String) -> void: _refresh_scene())
	# Собеседник встаёт спрайтом — из кадра под окном он уходит.
	EventBus.dialogue_started.connect(func(_id: String) -> void: _refresh_background())
	EventBus.dialogue_node_changed.connect(func(_id: String, _node: String) -> void: _refresh_background())
	EventBus.dialogue_dropped.connect(func(_id: String) -> void: _refresh_background())
	EventBus.time_advanced.connect(func(_minute_now: int, passed: int) -> void:
		_refresh_clock()
		# Закрылась чужая комната — выйти из неё. Пока экран темнеет, комната остаётся прежней.
		_check_eviction()
		if _evicting:
			return
		if passed > ON_WATCH_MAX_STEP:
			CharacterSchedule.look()
		_refresh_background()
		_refresh_objects())
	EventBus.need_warned.connect(func(kind: String) -> void: _think(HeroThoughts.thought(kind)))
	# Герой дома — курьера слышит в любой комнате квартиры, а не только за ПК.
	EventBus.order_delivered.connect(func(_id: String) -> void: _think(HeroThoughts.thought("delivered")))
	EventBus.hero_thought.connect(_think)
	EventBus.passed_out.connect(_on_passed_out)
	EventBus.reading_requested.connect(open_reading)
	EventBus.pc_power_changed.connect(func(_on: bool) -> void: _refresh_background())
	get_viewport().size_changed.connect(func() -> void:
		_shown_ids = []
		_refresh_objects())
	_show_location()
	_refresh_clock()
	_show_wake()
	if Desktop.take_left():
		EventBus.pc_left.emit()


# --- Показ -------------------------------------------------------------------------------

## Герой в новом месте. Через дверь экран уже чёрный; перевёл сюжет («Входи» из-за двери) — затемнение
## своё, чтобы кадр не прыгал под уходящим окном разговора. В идущем диалоге кадр меняет его окно.
func _on_location_entered() -> void:
	if _moving:
		return
	if not ScreenVeil.animate or ScreenVeil.is_dark() or DialogueManager.is_active() or not is_inside_tree():
		_show_location()
		return
	_moving = ScreenVeil.cover(get_tree(), ScreenVeil.DOOR_SECONDS, func() -> void:
		_moving = false
		_show_location())
	if not _moving:
		_show_location()


## Условия могли измениться: персонаж сменил позу или ушёл — другой фон и другие объекты.
func _refresh_scene() -> void:
	_refresh_background()
	_refresh_objects()


func _show_location() -> void:
	# Кто где стоит — на этот момент и до выхода из кадра (`CharacterSchedule`).
	CharacterSchedule.look()
	_stop_fade()
	var id: String = Locations.current()
	var def: Dictionary = Locations.def_of(id)
	_hud.place.show_place(_title(def, id))
	_card.refresh_time()
	var background: Dictionary = def.get("background", {}) as Dictionary
	_background.color = Color(str(background.get("color", "#1f2433")))
	_shown_background = "-"
	_refresh_background()
	_shown_ids = []
	_refresh_objects()


## Фон по времени суток. Картинки нет — остаётся цвет из данных. Часы идут на глазах у игрока —
## на границе времени суток свет перетекает, а не щёлкает. Сколько прошло, считаем сами: в ту же минуту
## кадр мог обновить не ход часов, а флаг или разговор, и он успевает первым.
func _refresh_background() -> void:
	if _moving:
		return
	var now: int = Clock.total_minutes()
	var on_watch: bool = absi(now - _shown_at) <= ON_WATCH_MAX_STEP
	_shown_at = now
	var image: String = Locations.background_image(Locations.current(), GameState.minute, PcPower.is_on(), _talking())
	if image == _shown_background:
		return
	# Та же комната в то же время, сменился только разговор.
	var changed_by_talk: bool = _shown_background != "-" and _shown_talking != _talking()
	var time: String = Clock.time_of_day()
	var light_changed: bool = on_watch and _shown_background != "-" and _shown_time != time
	_shown_talking = _talking()
	_shown_background = image
	_shown_time = time
	var has_art: bool = not image.is_empty() and ResourceLoader.exists(image)
	if changed_by_talk and has_art and _background_art.visible:
		_fade_out(_background_art.texture, TALK_FADE_SECONDS)
	elif light_changed and has_art and _background_art.visible and not ScreenVeil.is_dark():
		_fade_out(_background_art.texture, LIGHT_FADE_SECONDS)
	_background_art.visible = has_art
	_background_art.texture = load(image) as Texture2D if has_art else null


## С кем сейчас разговор лицом к лицу: кто в кадре или вот-вот заговорит. "" — ни с кем.
func _talking() -> String:
	var run: DialogueRun = DialogueManager.current
	# Стык двух разговоров (тема после приветствия) — собеседник никуда не уходил.
	if run == null and DialogueManager.is_continuing():
		return _shown_talking
	if run == null or run.is_call():
		return ""
	return run.stage if not run.stage.is_empty() else run.coming_on_stage()


func _stop_fade() -> void:
	if _art_tween != null:
		_art_tween.kill()
	_leaving_art.texture = null


func _fade_out(texture: Texture2D, seconds: float) -> void:
	_stop_fade()
	_leaving_art.texture = texture
	_leaving_art.modulate.a = 1.0
	_art_tween = create_tween()
	_art_tween.tween_property(_leaving_art, "modulate:a", 0.0, seconds)
	_art_tween.tween_callback(func() -> void: _leaving_art.texture = null)


func background_path() -> String:
	return _shown_background


## Перерисовать объекты, если изменился набор видимых.
func _refresh_objects() -> void:
	if _moving:
		return
	var visible_objects: Array = Locations.objects(Locations.current())
	var ids: PackedStringArray = []
	# Картинка появилась или пропала (кадр есть не на каждое время суток) — силуэты меняются на плашки.
	ids.append(str(_background_art.visible))
	for object: Dictionary in visible_objects:
		# Поза — часть набора: сменилась — у персонажа другой силуэт.
		ids.append(str(object.get("id", "")) + str(object.get("pose", "")))
	if ids == _shown_ids:
		return
	_shown_ids = ids
	for child: Node in _objects.get_children():
		_objects.remove_child(child)
		child.queue_free()
	for object: Dictionary in visible_objects:
		_objects.add_child(_object_button(object))


## Подпись места или предмета: имя персонажа в ней — подстановкой, как в репликах.
func _title(def: Dictionary, id: String) -> String:
	return DialogueText.with_names(str(def.get("title", id)))


func _object_button(object: Dictionary) -> Button:
	var id: String = str(object.get("id", ""))
	if str(object.get("kind", "")) in ["turn", "back"]:
		return _passage_button(object)
	var rect: Array = object.get("rect", [0, 0, 0.1, 0.1]) as Array
	var mask: String = str(object.get("mask", ""))
	# Силуэт — только поверх картинки: без неё предмет был бы невидимым, но кликабельным.
	var masked: bool = _background_art.visible and not mask.is_empty() and ResourceLoader.exists(mask)
	var button: Button = MaskButton.new() if masked else Button.new()
	button.name = "Obj_" + id
	button.tooltip_text = _title(object, id)
	var image: String = str(object.get("image", ""))
	if not masked:
		# Доли экрана → якоря: сцена тянется под любой размер окна.
		button.anchor_left = float(rect[0])
		button.anchor_top = float(rect[1])
		button.anchor_right = float(rect[0]) + float(rect[2])
		button.anchor_bottom = float(rect[1]) + float(rect[3])
	if masked:
		# Точная форма по маске из Blender: кнопка на весь экран, клик и подсветка — по силуэту,
		# подпись — всплывающей подсказкой у курсора.
		(button as MaskButton).setup(load(mask) as Texture2D, mask)
	elif not image.is_empty() and ResourceLoader.exists(image):
		button.flat = true
		var art := TextureRect.new()
		art.texture = load(image) as Texture2D
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(art)
	elif not mask.is_empty() and _background_art.visible:
		# Предмет уже нарисован в кадре, а маски ещё нет: ловим клик прямоугольником, картинку не закрываем.
		var clear := StyleBoxEmpty.new()
		for state: String in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(state, clear)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		# Заглушка без арта: полупрозрачная плашка с подписью.
		button.text = _title(object, id)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(1, 1, 1, 0.06)
		style.border_color = Color(1, 1, 1, 0.25)
		style.set_border_width_all(1)
		button.add_theme_stylebox_override("normal", style)
		var hover := style.duplicate() as StyleBoxFlat
		hover.bg_color = Color(1, 1, 1, 0.16)
		hover.border_color = Color(1, 1, 1, 0.6)
		button.add_theme_stylebox_override("hover", hover)
	if str(object.get("kind", "")) == "system_block":
		# Флешку из инвентаря можно бросить прямо на системный блок — она вставляется.
		button.set_drag_forwarding(Callable(), _can_drop_on_pc, _drop_on_pc)
	button.pressed.connect(click.bind(id))
	return button


## Поворот или «назад»: вид и место — у `PassageButton`, `rect` говорит только, у какого края поворот.
func _passage_button(object: Dictionary) -> PassageButton:
	var id: String = str(object.get("id", ""))
	var side: PassageButton.Edge = PassageButton.Edge.DOWN
	if str(object.get("kind", "")) == "turn":
		var rect: Array = object.get("rect", [0, 0, 0.1, 0.1]) as Array
		var on_left: bool = float(rect[0]) + float(rect[2]) / 2.0 < 0.5
		side = PassageButton.Edge.LEFT if on_left else PassageButton.Edge.RIGHT
	var button := PassageButton.new()
	button.name = "Obj_" + id
	button.setup(_title(object, id), side, _unit(), _hud)
	button.pressed.connect(click.bind(id))
	return button


## Во сколько раз экран больше 1280×720. Сцена, снятая с экрана, до удаления ещё слышит шину — у неё экрана нет.
func _unit() -> float:
	return RoomHud.unit_for(get_viewport_rect().size) if is_inside_tree() else 1.0


func _can_drop_on_pc(_at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary) or not (data as Dictionary).has("inventory_uid"):
		return false
	var found: Dictionary = Inventory.find(str((data as Dictionary)["inventory_uid"]))
	return not found.is_empty() and Inventory.accepts(Inventory.PC, str((found["entry"] as Dictionary)["kind"]))


func _drop_on_pc(_at: Vector2, data: Variant) -> void:
	insert(str((data as Dictionary)["inventory_uid"]))


## Вставить носитель в системный блок (перетащил или «Вставить»).
func insert(uid: String) -> void:
	var report: Dictionary = Room.insert(uid, Filesystem.for_node(Network.HOME_ID))
	_show(report["lines"] as PackedStringArray)


# --- Клики -------------------------------------------------------------------------------

## Клик по объекту текущей локации.
func click(object_id: String) -> void:
	if ScreenVeil.is_dark():
		return
	var object: Dictionary = Locations.object(object_id)
	if object.is_empty():
		return
	var kind: String = str(object.get("kind", ""))
	# Системный блок: меню — питание, USB, детали. Второй клик — закрыть.
	if kind == "system_block":
		if InventoryOverlay.is_case_open():
			InventoryOverlay.close()
		else:
			InventoryOverlay.open(Inventory.PC)
		return
	var tired: String = Fatigue.refusal(str(object["tired"])) if object.has("tired") else ""
	if not tired.is_empty():
		_think(tired)
		return
	match kind:
		"character":
			CharacterTopics.talk(str(object.get("character", "")))
		"monitor":
			# Чёрный экран — раньше сюжета: искать работу на выключенном ПК нельзя.
			if not PcPower.is_on() and not PcPower.is_booting():
				_think(Loc.t("Компьютер выключен."))
				return
			# Сценарная реакция (docs/tech/story-engine.md): на этапе сюжета вместо стола — диалог
			# героя (поиск работы, решено 12.12.2026).
			# Недописанная система — раньше сюжета, как и чёрный экран: за ней ничего не сделать.
			var allowed: Dictionary = {"ok": true, "text": ""} if PcPower.is_broken() else StoryEngine.attempt("attempt.open_pc")
			if not bool(allowed["ok"]):
				if not str(allowed["text"]).is_empty():
					_think(str(allowed["text"]))
				return
			# После сюжета: его сцена у монитора важнее усталости.
			var too_tired: String = Fatigue.refusal(Fatigue.PC)
			if not too_tired.is_empty():
				_think(too_tired)
				return
			if PcPower.is_on():
				_on_sit()
			else:
				BootOverlay.sit_down()
		"door", "turn", "back":
			# Сценарная реакция: на этапе сюжета за дверью — разговор (стук), а не сразу комната.
			var entering: Dictionary = StoryEngine.attempt("attempt.enter_location", {"location": str(object.get("to", ""))})
			if not bool(entering["ok"]):
				if not str(entering["text"]).is_empty():
					_think(str(entering["text"]))
				return
			var result: Dictionary = Locations.check_door(object_id)
			if not bool(result["ok"]):
				_think(str(result["text"]))
				return
			var to: String = str(result["to"])
			EventBus.passage_taken.emit(to)
			ScreenVeil.cover(get_tree(), ScreenVeil.DOOR_SECONDS, func() -> void: Locations.enter(to))
		"look":
			_think(str(object.get("text", "")))
		"dialogue":
			DialogueManager.request(str(object.get("dialogue", "")))
		"bed":
			# Ворота: спать сразу, до будильника по умолчанию, без телефона.
			if Gates.is_open(Gates.SLEEP_NOW):
				TimeSkip.fall_asleep(get_tree(), Rest.default_alarm(), PhoneOverlay.close)
				return
			PhoneOverlay.open_alarm(PackedStringArray([Rest.MODE_SLEEP, AlarmApp.MODE_READ]))
		"bench":
			PhoneOverlay.open_alarm(PackedStringArray([Rest.MODE_WAIT, AlarmApp.MODE_READ]), true)
		"container":
			InventoryOverlay.open(str(object.get("container", "")))


# --- Действия ----------------------------------------------------------------------------

## Сесть за ПК: рабочий стол или аварийная консоль, если система сломана.
## Система сломана — стол сам покажет аварийную консоль на весь экран с ошибками загрузки
## (шаг 7, часть 7): у игрока остаётся терминал, чтобы разобраться.
func _on_sit() -> void:
	Desktop.enter_pc(get_tree())


func _on_rested(_mode: String, _minutes: int, _interrupted: String) -> void:
	# Проснулся или дождался: за это время все разошлись по расписанию.
	CharacterSchedule.look()
	_refresh_scene()


func _exit_tree() -> void:
	CharacterSchedule.look_away()
	PhoneOverlay.detach(self)


## Вырубился здесь: тот же занавес; просыпается герой у себя, на кровати — в какой бы комнате
## квартиры ни упал («еле добрался до кровати», docs/gameplay/needs.md).
func _on_passed_out() -> void:
	# Ждал до упора — «скоро пора отдыхать» уже не к месту и закрыло бы занавес.
	DialogueManager.hush()
	NeedsManager.claim_pass_out(self)
	var curtain := PassOutCurtain.new()
	add_child(curtain)
	curtain.finished.connect(func() -> void:
		NeedsManager.sleep_after_pass_out()
		_show_wake(curtain))
	curtain.play_falling_asleep()


## После вырубания картинка проявляется из черноты. Время пробуждения герой вслух не называет —
## его видно на часах.
func _show_wake(curtain: PassOutCurtain = null) -> void:
	if not bool(GameState.get_var_or(Needs.VAR_WOKE_AFTER_PASS_OUT, false)):
		return
	GameState.set_var(Needs.VAR_WOKE_AFTER_PASS_OUT, false)
	if Locations.current() != Locations.home():
		Locations.go_home()
	if curtain == null:
		curtain = PassOutCurtain.new()
		add_child(curtain)
	curtain.play_waking_up()


## Комната хозяина закрылась, а герой в ней: затемнение, герой — в локации с дверью,
## мысль героя. Перенос здесь, в подготовленной сцене (ISS-005).
func _check_eviction() -> void:
	if _evicting:
		return
	var to: String = CharacterSchedule.evict_to(Locations.current())
	if to.is_empty():
		return
	_evicting = true
	var accepted: bool = ScreenVeil.cover(get_tree(), ScreenVeil.EVICT_SECONDS, func() -> void:
		_evicting = false
		Locations.enter(to)
		EventBus.hero_thought.emit(HeroThoughts.thought(evict_thought(GameState.minute))))
	if not accepted:
		_evicting = false


## Какая мысль у героя, когда комната закрылась в эту минуту дня.
static func evict_thought(minute_of_day: int) -> String:
	return EVICT_THOUGHT_LATE if Locations.time_of_day(minute_of_day) == Locations.TIME_NIGHT else EVICT_THOUGHT


## Экран чтения поверх сцены (skills.md, «Экран чтения»).
func open_reading() -> ReadingOverlay:
	var existing: ReadingOverlay = get_node_or_null("ReadingOverlay") as ReadingOverlay
	if existing != null:
		return existing
	var overlay := ReadingOverlay.new()
	add_child(overlay)
	return overlay


func is_evicting() -> bool:
	return _evicting


func _refresh_clock() -> void:
	_card.refresh_time()


## Esc — меню игры.
func _unhandled_input(event: InputEvent) -> void:
	# В разговоре Esc — окну диалога: меню игры откроется поверх него.
	if not event.is_action_pressed("ui_cancel") or DialogueManager.is_active():
		return
	get_viewport().set_input_as_handled()
	_pause.toggle()


## Значок справа вверху: то же, что его горячая клавиша.
func _on_icon(id: String) -> void:
	match id:
		"journal":
			PhoneOverlay.toggle_tasks()
		"phone":
			PhoneOverlay.toggle()
		"inventory":
			InventoryOverlay.toggle()
		"menu":
			_pause.open()


func pause_menu() -> PauseMenu:
	return _pause


func _on_menu() -> void:
	get_tree().change_scene_to_file(Screens.MAIN_MENU)


## Комментарий героя — мыслью в окне диалога (разработчик, 23.12.2026). Строка внизу — для сообщений
## игры; прежнее сообщение к этому моменту устарело.
func _think(text: String) -> void:
	_output.text = ""
	DialogueManager.think(text)


func _show(lines: PackedStringArray) -> void:
	_output.text = "\n".join(lines)


# --- Сборка ------------------------------------------------------------------------------

func _build() -> void:
	_background = ColorRect.new()
	_background.name = "Background"
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_background)
	_background_art = TextureRect.new()
	_background_art.name = "BackgroundArt"
	_background_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_background_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_background_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background_art)
	_leaving_art = _background_art.duplicate() as TextureRect
	_leaving_art.name = "LeavingArt"
	add_child(_leaving_art)
	add_child(PcMonitorView.new(monitor_screen_quad, func() -> bool: return _moving))
	_objects = Control.new()
	_objects.name = "Objects"
	_objects.set_anchors_preset(Control.PRESET_FULL_RECT)
	_objects.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_objects)

	_hud = RoomHud.new()
	add_child(_hud)
	_card = _hud.card
	_output = _hud.output
	_hud.icons.pressed.connect(_on_icon)
	_hud.tracker.open_requested.connect(func() -> void: PhoneOverlay.open("tasks"))


# --- Для тестов --------------------------------------------------------------------------

func object_button(object_id: String) -> Button:
	return _objects.get_node_or_null("Obj_" + object_id) as Button


func output_text() -> String:
	return _output.text


func clock_text() -> String:
	return _card.time_text()


func title_text() -> String:
	return _hud.place.place_text()


## Углы экрана монитора на экране игрока (поле `screen` у объекта, где виден монитор, доли картинки
## фона): туда экран ПК рисуется в перспективе (стол — `PcMonitorView`, загрузка — `BootOverlay`). Нет монитора — пусто.
func monitor_screen_quad() -> PackedVector2Array:
	var quad := PackedVector2Array()
	for object: Dictionary in Locations.objects(Locations.current()):
		if not object.has("screen"):
			continue
		var art: Rect2 = _art_rect()
		for corner: Variant in object["screen"] as Array:
			var point: Array = corner as Array
			quad.append(global_position + art.position + Vector2(float(point[0]), float(point[1])) * art.size)
		break
	return quad


## Где на экране лежит картинка фона: она заполняет экран с сохранением пропорций
## (`STRETCH_KEEP_ASPECT_COVERED`), лишнее обрезается по краям.
func _art_rect() -> Rect2:
	var texture: Texture2D = _background_art.texture if _background_art != null else null
	if texture == null:
		return Rect2(Vector2.ZERO, size)
	var image: Vector2 = texture.get_size()
	var scale: float = maxf(size.x / image.x, size.y / image.y)
	var shown: Vector2 = image * scale
	return Rect2((size - shown) / 2.0, shown)


func scene_card() -> SceneCard:
	return _card


func hud() -> RoomHud:
	return _hud
