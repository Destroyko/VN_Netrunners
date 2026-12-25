extends CanvasLayer
## Размытый экран своего ПК под окном диалога: герой что-то делает за компьютером, а игрок читает его
## мысли (docs/tech/dialogue-format.md, «Экран ПК под разговором»). Стол, окно и страница похожи на
## настоящие, но это картинка: ни окон, ни программ стола она не трогает, часов на панели задач нет.
##
## Что на экране — `DialogueRun.pc_view` (поле узла `pc_view`), id из `PcViewPage.VIEWS`. Картинка привязана к
## узлу, а не к словам реплики: правка текста её не трогает. Слушает шину сам, окно диалога о нём не знает: размывает то, что под ним.

## Под окном диалога (50), над сценой, телефоном и инвентарём.
const LAYER: int = 49
const BLUR_SHADER: String = "res://src/ui/dialogue/dialogue_blur.gdshader"
## Своё размытие поверх лёгкого размытия окна диалога: страница узнаётся, строки — нет. px на экране 1280×720.
const BLUR_SPREAD: float = 1.6
const DESIGN_SIZE: Vector2 = Vector2(1280, 720)
const TASKBAR_HEIGHT: float = 48.0
const WINDOW_RECT: Rect2 = Rect2(124, 22, 1120, 630)
const MAIL_RECT: Rect2 = Rect2(330, 70, 800, 500)
const TITLE_HEIGHT: float = 36.0
const BAR_HEIGHT: float = 44.0
## Сколько длится смена кадра через чёрное (`DialogueOverlay._cross_black`): погасить, подержать, прояснить.
const CROSS_SECONDS: float = DialogueBlackScreen.FADE_SECONDS * 2.0 + 0.25

## Приложения, чьи значки стоят на столе (`Desktop.ready_apps`).
var _apps: PackedStringArray = []
var _leaving: Tween
var _root: Control
var _desk: Control
var _page: PcViewPage
var _mail_page: PcViewPage
var _blur: ColorRect
var _theme_id: String = GameTheme.DEFAULT_ID
## Нарисованные картинки: рисование ссылку не держит, без неё текстура выгрузилась бы и стала белой.
var _pictures: Dictionary = {}


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	visible = false
	EventBus.dialogue_started.connect(func(_id: String) -> void: _on_started())
	EventBus.dialogue_node_changed.connect(func(_id: String, _node: String) -> void: _on_node_changed())
	EventBus.dialogue_ended.connect(func(_id: String) -> void: _leave())
	EventBus.dialogue_dropped.connect(func(_id: String) -> void: show_view(""))
	get_viewport().size_changed.connect(_fit)
	_fit()


## Показать страницу `id`; "" — убрать экран.
func show_view(id: String, instant: bool = false, wait: float = 0.0) -> void:
	_stop_leaving()
	visible = not id.is_empty()
	if id.is_empty():
		_page.view = ""
		_mail_page.view = ""
		return
	_theme_id = GameTheme.pc_theme_id()
	_apps = Desktop.ready_apps()
	_page.theme_id = _theme_id
	_mail_page.theme_id = _theme_id
	# Почта открывается вторым окном: страница с откликами остаётся под ней.
	var mail: bool = id == PcViewPage.INBOX
	_mail_page.visible = mail
	(_mail_page if mail else _page).show_view(id, instant, wait)
	_desk.queue_redraw()
	(_root.get_node("Mail") as Control).queue_redraw()


func is_settled() -> bool:
	return _page.is_settled() and (not _mail_page.visible or _mail_page.is_settled())


func apps() -> PackedStringArray:
	return _apps


func current_view() -> String:
	if not visible:
		return ""
	return _mail_page.view if _mail_page.visible else _page.view


## Разговор поднят из сейва: страница сразу в конечном виде.
func _on_started() -> void:
	var run: DialogueRun = DialogueManager.current
	if run != null and run.resumed:
		show_view(run.pc_view, true)


func _on_node_changed() -> void:
	var run: DialogueRun = DialogueManager.current
	if run != null and run.pc_view != current_view():
		# Через чёрное: герой начинает печатать, когда экран уже виден.
		show_view(run.pc_view, false, CROSS_SECONDS if bool(run.node().get("through_black", false)) else 0.0)


## Конец разговора: экран гаснет вместе с окном диалога.
func _leave() -> void:
	if not visible:
		return
	_stop_leaving()
	_leaving = create_tween().set_parallel()
	_leaving.tween_property(_root, "modulate:a", 0.0, DialogueSpriteSwap.EXIT_SECONDS)
	_leaving.tween_property(_blur.material, "shader_parameter/strength", 0.0, DialogueSpriteSwap.EXIT_SECONDS)
	_leaving.chain().tween_callback(show_view.bind(""))


func _stop_leaving() -> void:
	if _leaving != null:
		_leaving.kill()
		_leaving = null
	_root.modulate.a = 1.0
	(_blur.material as ShaderMaterial).set_shader_parameter("strength", 1.0)


func _build() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_desk = _canvas("Desk", _draw_desk)
	_page = PcViewPage.new()
	_place_page(_page, WINDOW_RECT, TITLE_HEIGHT + BAR_HEIGHT)
	var mail: Control = _canvas("Mail", func() -> void:
		if _mail_page.visible:
			_draw_window(_root.get_node("Mail") as Control, MAIL_RECT, "mail"))
	_mail_page = PcViewPage.new()
	_place_page(_mail_page, MAIL_RECT, TITLE_HEIGHT)
	_mail_page.visible = false
	mail.queue_redraw()
	_blur = ColorRect.new()
	_blur.name = "Blur"
	_blur.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blur.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blur_material := ShaderMaterial.new()
	blur_material.shader = load(BLUR_SHADER) as Shader
	blur_material.set_shader_parameter("dim", 1.0)
	_blur.material = blur_material
	add_child(_blur)


func _canvas(node_name: String, painter: Callable) -> Control:
	var control := Control.new()
	control.name = node_name
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.draw.connect(painter)
	_root.add_child(control)
	return control


func _place_page(page: PcViewPage, window: Rect2, top: float) -> void:
	page.position = window.position + Vector2(1.0, top)
	page.size = window.size - Vector2(2.0, top + 1.0)
	_root.add_child(page)


## Экран — часть картинки разговора и растёт вместе с окном диалога (tech/resolution.md).
func _fit() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var unit: float = minf(view.x / DESIGN_SIZE.x, view.y / DESIGN_SIZE.y)
	_root.scale = Vector2.ONE * unit
	_root.size = view / unit
	# Лишнее место — по краям стола, окно остаётся посередине.
	var extra: Vector2 = _root.size - DESIGN_SIZE
	_page.position = WINDOW_RECT.position + Vector2(1.0, TITLE_HEIGHT + BAR_HEIGHT) + extra * 0.5
	_mail_page.position = MAIL_RECT.position + Vector2(1.0, TITLE_HEIGHT) + extra * 0.5
	(_blur.material as ShaderMaterial).set_shader_parameter("spread", BLUR_SPREAD * unit)
	(_blur.material as ShaderMaterial).set_shader_parameter("lod", 0.6 + log(maxf(unit, 1.0)) / log(2.0))
	_desk.queue_redraw()
	(_root.get_node("Mail") as Control).queue_redraw()


func _draw_desk() -> void:
	var whole := Rect2(Vector2.ZERO, _root.size)
	var picture: Texture2D = _keep("wallpaper", GameTheme.wallpaper(_theme_id))
	if picture != null:
		var k: float = maxf(whole.size.x / picture.get_width(), whole.size.y / picture.get_height())
		_desk.draw_texture_rect(picture, Rect2((whole.size - picture.get_size() * k) * 0.5, picture.get_size() * k), false)
	else:
		_desk.draw_rect(whole, GameTheme.color("background", _theme_id))
	for i: int in _apps.size():
		var icon: Texture2D = _keep("desk_" + _apps[i], GameTheme.desk_icon(str(Desktop.APP_ICONS.get(_apps[i], "")), _theme_id))
		if icon != null:
			_desk.draw_texture_rect(icon, Rect2(38, 18 + i * 88, 44, 44), false)
		_bar(_desk, Rect2(30, 72 + i * 88, 60, 8), GameTheme.color_or("desk_text", "text", _theme_id), 4)
	_draw_window(_desk, WINDOW_RECT, "news")
	_draw_address_bar()
	_draw_taskbar(whole.size)


## Окно: шапка со значком и тремя кнопками, лист под ней.
func _draw_window(on: Control, rect: Rect2, icon_id: String) -> void:
	rect.position += (_root.size - DESIGN_SIZE) * 0.5
	var style := StyleBoxFlat.new()
	style.bg_color = GameTheme.color("panel", _theme_id)
	style.border_color = GameTheme.color_or("window_border_active", "accent", _theme_id)
	style.set_border_width_all(1)
	style.set_corner_radius_all(GameTheme.window_radius(_theme_id))
	style.corner_radius_bottom_left = 0
	style.corner_radius_bottom_right = 0
	style.shadow_color = Color(0, 0, 0, 0.25)
	style.shadow_size = 14
	on.draw_style_box(style, rect)
	var title := StyleBoxFlat.new()
	title.bg_color = GameTheme.color_or("titlebar", "panel_raised", _theme_id)
	title.corner_radius_top_left = style.corner_radius_top_left
	title.corner_radius_top_right = style.corner_radius_top_left
	on.draw_style_box(title, Rect2(rect.position + Vector2.ONE, Vector2(rect.size.x - 2.0, TITLE_HEIGHT)))
	var icon: Texture2D = _keep(icon_id, GameTheme.icon(icon_id, _theme_id))
	if icon != null:
		on.draw_texture_rect(icon, Rect2(rect.position + Vector2(14, 9), Vector2(20, 20)), false)
	_bar(on, Rect2(rect.position + Vector2(44, 13), Vector2(96, 11)), Color(GameTheme.color("text", _theme_id), 0.8), 4)
	for i: int in 3:
		_bar(on, Rect2(Vector2(rect.end.x - 34.0 - i * 40.0, rect.position.y + 12.0), Vector2(13, 13)), Color(GameTheme.color("text", _theme_id), 0.6), 3)


func _draw_address_bar() -> void:
	var at: Vector2 = WINDOW_RECT.position + (_root.size - DESIGN_SIZE) * 0.5 + Vector2(1.0, TITLE_HEIGHT)
	_desk.draw_rect(Rect2(at, Vector2(WINDOW_RECT.size.x - 2.0, BAR_HEIGHT)), GameTheme.color_or("chrome", "panel", _theme_id))
	for i: int in 3:
		_desk.draw_circle(at + Vector2(28.0 + i * 32.0, BAR_HEIGHT * 0.5), 8.0, Color(GameTheme.color("text_dim", _theme_id), 0.6))
	_bar(_desk, Rect2(at + Vector2(124, 8), Vector2(WINDOW_RECT.size.x - 200.0, 28)), GameTheme.color("panel", _theme_id), 14)
	_bar(_desk, Rect2(at + Vector2(146, 18), Vector2(210, 8)), Color(GameTheme.color("text_dim", _theme_id), 0.7), 4)


## Панель задач без часов: сколько прошло времени, говорят затемнения.
func _draw_taskbar(whole: Vector2) -> void:
	var y: float = whole.y - TASKBAR_HEIGHT
	_desk.draw_rect(Rect2(0, y, whole.x, TASKBAR_HEIGHT), GameTheme.color_or("chrome", "panel", _theme_id))
	var start: Texture2D = _keep("start", GameTheme.icon("start", _theme_id))
	if start != null:
		_desk.draw_texture_rect(start, Rect2(16, y + 15, 18, 18), false)
	_bar(_desk, Rect2(42, y + 19, 38, 10), Color(GameTheme.color("text", _theme_id), 0.8), 4)
	_desk.draw_rect(Rect2(110, y, 130, TASKBAR_HEIGHT), GameTheme.color("panel_raised", _theme_id))
	_desk.draw_rect(Rect2(110, y, 130, 3), GameTheme.color("accent", _theme_id))
	_bar(_desk, Rect2(130, y + 19, 86, 10), Color(GameTheme.color("text", _theme_id), 0.8), 4)


func _bar(on: Control, rect: Rect2, fill: Color, radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	on.draw_style_box(style, rect)


func _keep(id: String, texture: Texture2D) -> Texture2D:
	_pictures[id] = texture
	return texture
