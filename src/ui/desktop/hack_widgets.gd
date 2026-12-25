class_name HackWidgets
extends RefCounted
## Виджеты взлома рядом с консолью (концепция `tech/desktop-layout.md`; шаг 7, часть 6):
## `connect` открывает карту сети справа от консоли (только на хакерской ОС, 24.12.2026; на обычной
## её место — у окна «Удалённый сеанс»), `probe` — виджет «Защита узла» под ней.
## Оба живут как обычные окна стола: их можно закрыть и подвинуть; следующий `connect` или
## `probe` снова поставит их рядом. Свежесть — на каждом итоге консоли (`refresh`).
##
## Правил здесь нет: стол открывает окна, сети и терминалу всё равно, видит ли их игрок.

const DEFENSE_APP: String = "defense"
const GAP: float = 8.0

var _desktop: Desktop
var _terminal: Terminal
## Узел, к которому были подключены на прошлом итоге: новый — значит, был `connect`.
var _last_target: String = ""


func _init(desktop: Desktop, terminal: Terminal) -> void:
	_desktop = desktop
	_terminal = terminal
	_last_target = terminal.session.target_id()


## Итог команды: подключились к новому узлу — карта рядом; окна перечитывают состояние.
func sync() -> void:
	var target: String = _terminal.session.target_id()
	if not target.is_empty() and target != _last_target:
		open_map()
		# Узел спросил пароль — экран входа над картой, иначе она его закрывает.
		var remote: DesktopWindow = _desktop.window_of(RemoteWindows.APP_ID)
		if remote != null and _terminal.login_pending():
			_desktop.focus(remote)
	_last_target = target
	var defense: DesktopWindow = _desktop.window_of(DEFENSE_APP)
	if defense != null:
		(defense.body.get_child(0) as DefenseView).refresh()


## Карта сети справа от консоли; null — на этой ОС карты нет.
func open_map() -> DesktopWindow:
	var map: DesktopWindow = _desktop.window_of("map")
	if map == null:
		map = _desktop.open_app("map")
	if map == null:
		return null
	arrange()
	return map


## `probe`: виджет «Защита узла» под картой, рядом с консолью.
func open_defense(node: String) -> DesktopWindow:
	var window: DesktopWindow = _desktop.window_of(DEFENSE_APP)
	if window == null:
		window = DesktopWindow.new()
		window.app_id = DEFENSE_APP
		window.set_minimum(Vector2(280, 150))
		var view := DefenseView.new()
		view.setup(_terminal, node)
		window.body.add_child(view)
		_desktop.attach_window(window, Vector2(420, 210))
	else:
		(window.body.get_child(0) as DefenseView).show_node(node)
	window.title = Loc.t("Защита узла - %s") % str(Network.for_game().definition(node).get("address", node))
	arrange()
	_desktop.focus(window)
	return window


## Новое окно трансляции — у правого края. На обычной ОС карты нет: консоль отъезжает влево и сужается,
## чтобы окна друг друга не закрывали. На хакерской трансляция ложится поверх карты.
func place_remote() -> void:
	var remote: DesktopWindow = _desktop.window_of(RemoteWindows.APP_ID)
	var want: Vector2 = remote.size
	if not _has_map():
		arrange(want.x)
	var area: Vector2 = _desktop.windows_area()
	# `arrange` мог урезать высоту под место ниже верха консоли: трансляции важнее высота.
	remote.size.y = minf(want.y, area.y - GAP * 2.0)
	remote.position = Vector2(maxf(remote.position.x, area.x - remote.size.x - GAP), clampf(remote.position.y, GAP, maxf(area.y - remote.size.y - GAP, GAP)))
	remote.position = _desktop.beside_goal(remote.position, remote.size)


func _has_map() -> bool:
	return Desktop.is_available(Desktop.app_definition("map"))


## Консоль слева, справа от неё колонка: карта (на обычной ОС — трансляция) сверху, «Защита узла» под ней.
## `least` — ширина, которую трансляции уступает консоль; 0 — не уже минимума окна.
func arrange(least: float = 0.0) -> void:
	var console: DesktopWindow = _desktop.window_of("terminal")
	var top: DesktopWindow = _desktop.window_of("map" if _has_map() else RemoteWindows.APP_ID)
	var defense: DesktopWindow = _desktop.window_of(DEFENSE_APP)
	if console == null or (top == null and defense == null):
		return
	# Область окон стола; до раскладки (стол только собран) она бывает меньше самой консоли —
	# тогда берём экран.
	var area: Vector2 = console.get_parent_area_size()
	if area.x < console.size.x or area.y < console.size.y:
		area = console.get_viewport_rect().size
	var column: Array[DesktopWindow] = []
	var sizes: Array[Rect2] = []
	for window: DesktopWindow in [top, defense]:
		if window != null:
			column.append(window)
			sizes.append(Rect2(Vector2.ZERO, window.size).merge(Rect2(Vector2.ZERO, window.get_combined_minimum_size())))
	# Трансляция уже своего минимума не бывает — под неё консоль при нехватке места сужается.
	if top != null and not _has_map():
		least = maxf(least, top.get_combined_minimum_size().x)
	var plan: Dictionary = layout(area, Rect2(console.position, console.size), sizes, least, console.get_combined_minimum_size().x)
	console.position.x = float(plan["console_x"])
	console.size.x = float(plan["console_width"])
	for i: int in column.size():
		var rect: Rect2 = (plan["column"] as Array)[i] as Rect2
		column[i].position = rect.position
		column[i].size = rect.size


## Расчёт расстановки без окон (тестируется отдельно). `sizes` — окна колонки сверху вниз:
## size — желаемый размер, он же не меньше минимального. Не помещается справа — консоль
## отъезжает к левому краю, колонка занимает свободную ширину, по высоте окна идут подряд.
## `least` — уже этого колонка быть не может: не хватает — сужается консоль, но не уже `console_least`.
## Возвращает {console_x, console_width, column: [Rect2]}.
static func layout(
	area: Vector2, console: Rect2, sizes: Array[Rect2], least: float = 0.0, console_least: float = 0.0
) -> Dictionary:
	var want: float = 0.0
	for size: Rect2 in sizes:
		want = maxf(want, size.size.x)
	var console_x: float = console.position.x
	if console_x + console.size.x + GAP + want > area.x:
		console_x = GAP
	var console_width: float = console.size.x
	if least > 0.0:
		console_width = minf(console_width, maxf(area.x - console_x - least - GAP * 2.0, console_least))
	var x: float = console_x + console_width + GAP
	var width: float = maxf(minf(want, area.x - x - GAP), 1.0)
	# Не помещается ниже верха консоли — колонка начинается выше, а если мала вся высота, уступает верхнее окно.
	var total: float = GAP * float(maxi(sizes.size() - 1, 0))
	for size: Rect2 in sizes:
		total += size.size.y
	var spare: float = area.y - GAP * 2.0 - total
	var y: float = maxf(GAP, minf(console.position.y, GAP + spare))
	var column: Array[Rect2] = []
	for i: int in sizes.size():
		var height: float = maxf(1.0, sizes[i].size.y + (minf(spare, 0.0) if i == 0 else 0.0))
		column.append(Rect2(Vector2(x, y), Vector2(width, height)))
		y += height + GAP
	return {"console_x": console_x, "console_width": console_width, "column": column}
