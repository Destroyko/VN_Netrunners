class_name PcViewPage
extends Control
## Содержимое окна на размытом экране ПК (`PcView`): страница рисуется силуэтами — слова полосками,
## кнопки и поля плашками. Настоящих текстов здесь нет: игрок узнаёт, что за страница открыта, но читает
## только реплику.
##
## Кадр — id из `VIEWS`. То, что герой делает на странице, проигрывается само: поле заполняется, галочка
## ставится, отклики добавляются (`_done`, 0…1).

const LIST: String = "list"
const LIST_FILTERED: String = "list_filtered"
const VACANCY: String = "vacancy"
const FORM_CONTACTS: String = "form_contacts"
const FORM_EMPTY_ROWS: String = "form_empty_rows"
const FORM_QUESTION: String = "form_question"
const FORM_SHORT_ANSWER: String = "form_short_answer"
const FORM_ANSWER: String = "form_answer"
const FORM_DONE: String = "form_done"
const SENT: String = "sent"
const SENT_MORE: String = "sent_more"
const INBOX: String = "inbox"
const VIEWS: PackedStringArray = [LIST, LIST_FILTERED, VACANCY, FORM_CONTACTS, FORM_EMPTY_ROWS, FORM_QUESTION,
	FORM_SHORT_ANSWER, FORM_ANSWER, FORM_DONE, SENT, SENT_MORE, INBOX]
## Сколько идёт действие на странице, с.
const ACTION_SECONDS: float = 1.4
const PAD: float = 24.0
## Длины «слов» по кругу: ровный ряд полосок читался бы штриховкой, а не строкой.
const WORDS: Array[float] = [46.0, 22.0, 64.0, 38.0, 12.0, 54.0, 30.0, 72.0, 18.0, 42.0]

var view: String = ""
var theme_id: String = "standard"
var _done: float = 1.0
## Сколько ещё ждать до начала действия, с.
var _wait: float = 0.0
var _text: Color
var _dim: Color
var _line: Color
var _accent: Color
var _soft: Color
var _sheet: Color
var _back: Color


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


## `instant` — страница сразу в конечном виде; `wait` — действие начнётся позже (страница ещё под чёрным).
func show_view(id: String, instant: bool = false, wait: float = 0.0) -> void:
	if id == view:
		return
	view = id
	_done = 1.0 if instant else 0.0
	_wait = wait
	queue_redraw()


func is_settled() -> bool:
	return _done >= 1.0


func _process(delta: float) -> void:
	if _done >= 1.0:
		return
	if _wait > 0.0:
		_wait -= delta
		return
	_done = minf(1.0, _done + delta / ACTION_SECONDS)
	queue_redraw()


func _draw() -> void:
	_text = Color(GameTheme.color("text", theme_id), 0.8)
	_dim = Color(GameTheme.color("text_dim", theme_id), 0.45)
	_line = GameTheme.color("track", theme_id)
	_accent = GameTheme.color("accent", theme_id)
	_soft = GameTheme.color("panel_raised", theme_id)
	_sheet = GameTheme.color("panel", theme_id)
	_back = GameTheme.color("background", theme_id)
	match view:
		LIST, LIST_FILTERED:
			_draw_list(view == LIST_FILTERED)
		VACANCY:
			_draw_vacancy()
		SENT, SENT_MORE:
			_draw_sent(view == SENT_MORE)
		INBOX:
			_draw_inbox()
		FORM_DONE:
			_draw_resume()
		_:
			_draw_form()


# --- Страницы ---------------------------------------------------------------------------

## Список вакансий: слева фильтры, справа карточки. После галочки список другой и короче.
func _draw_list(filtered: bool) -> void:
	_box(Rect2(Vector2.ZERO, size), _back, 0.0)
	var side: float = size.x * 0.22
	_box(Rect2(PAD, PAD, side, size.y), _sheet)
	for i: int in 8:
		var y: float = PAD + 24.0 + i * 38.0 + (22.0 if i > 3 else 0.0)
		var on: bool = i == 1 or (i == 5 and filtered and _done > 0.35)
		_check(Vector2(PAD + 18.0, y), on)
		_words(PAD + 46.0, y + 4.0, side - 80.0, 9.0, _text if on else _dim, i * 3, 2)
	var x: float = PAD * 2.0 + side
	var width: float = size.x - x - PAD
	_box(Rect2(x, PAD, width - 130.0, 36.0), _sheet)
	_words(x + 16.0, PAD + 14.0, 200.0, 9.0, _dim, 2)
	_box(Rect2(x + width - 118.0, PAD, 118.0, 36.0), _accent)
	# До галочки — прежний список, после — новый проявляется на его месте.
	filtered = filtered and _done > 0.4
	var fresh: float = clampf((_done - 0.45) / 0.4, 0.0, 1.0) if filtered else 1.0
	var glyphs: PackedStringArray = ["bag", "crate", "crate", "bag"] if filtered else ["person", "case", "person", "case"]
	for i: int in 4:
		var y: float = PAD + 54.0 + i * 128.0 + (1.0 - fresh) * 24.0
		_box(Rect2(x, y, width, 114.0), _sheet)
		_logo(Rect2(x + 18.0, y + 20.0, 72.0, 72.0), glyphs[i], fresh)
		_words(x + 110.0, y + 22.0, width * 0.42, 14.0, Color(_text, _text.a * fresh), i * 2 + (5 if filtered else 0))
		_words(x + 110.0, y + 54.0, width * 0.62, 8.0, Color(_dim, _dim.a * fresh), i + 3)
		_words(x + 110.0, y + 74.0, width * 0.5, 8.0, Color(_dim, _dim.a * fresh), i + 6)
		_box(Rect2(x + width - 128.0, y + 20.0, 108.0, 16.0), Color(_accent, 0.75 * fresh))


## Одна вакансия крупно: работа в чате — на значке и в шапке реплики.
func _draw_vacancy() -> void:
	_box(Rect2(Vector2.ZERO, size), _back, 0.0)
	var sheet := Rect2(size.x * 0.1, PAD, size.x * 0.8, size.y)
	_box(sheet, _sheet)
	var x: float = sheet.position.x + 36.0
	_logo(Rect2(x, 56.0, 104.0, 104.0), "chat", 1.0)
	_words(x + 132.0, 66.0, sheet.size.x * 0.5, 20.0, _text, 2)
	_words(x + 132.0, 108.0, sheet.size.x * 0.3, 10.0, _dim, 4)
	_box(Rect2(x + 132.0, 134.0, 150.0, 18.0), Color(_accent, 0.75))
	_box(Rect2(sheet.end.x - 206.0, 62.0, 170.0, 44.0), _accent)
	for i: int in 11:
		if i == 4 or i == 8:
			continue
		var last: bool = i == 3 or i == 7
		_words(x, 206.0 + i * 26.0, (sheet.size.x - 72.0) * (0.55 if last else 0.95), 9.0, _dim, i * 3)


## Анкета. Поля выше уже заполнены, дальше — то, о чём реплика.
func _draw_form() -> void:
	_box(Rect2(Vector2.ZERO, size), _back, 0.0)
	var sheet := Rect2(size.x * 0.14, PAD, size.x * 0.72, size.y)
	_box(sheet, _sheet)
	var x: float = sheet.position.x + 36.0
	var width: float = sheet.size.x - 72.0
	if view == FORM_CONTACTS:
		_words(x, 52.0, width * 0.4, 18.0, _text, 1)
		_portrait(Rect2(x + width - 116.0, 92.0, 116.0, 140.0))
		for i: int in 5:
			# Имя, телефон и почта появляются по очереди.
			var part: float = clampf(_done * 3.0 - i, 0.0, 1.0) if i < 3 else 0.0
			_field(Rect2(x, 112.0 + i * 78.0, width - 150.0 if i < 2 else width, 38.0), 190.0 + i * 40.0, part, i)
		return
	if view == FORM_EMPTY_ROWS:
		_words(x, 52.0, width * 0.3, 18.0, _text, 3)
		for i: int in 10:
			var y: float = 92.0 + i * 46.0
			_frame(Rect2(x, y, width * 0.24, 34.0), _line)
			_frame(Rect2(x + width * 0.27, y, width * 0.73, 34.0), _line)
		return
	# Вопрос и большое поле ответа.
	_words(x, 56.0, width * 0.85, 14.0, _text, 2)
	_words(x, 84.0, width * 0.5, 14.0, _text, 7)
	var answer := Rect2(x, 122.0, width, 190.0)
	_frame(answer, _accent)
	var start := Vector2(x + 20.0, answer.position.y + 24.0)
	var typed: Array[float] = []
	if view == FORM_SHORT_ANSWER:
		typed = [76.0]
	elif view == FORM_ANSWER:
		typed = [30.0, 116.0, 104.0]
	var length: float = 0.0
	for word: float in typed:
		length += word + 10.0
	# Прежний короткий ответ сначала стирается, потом набирается новый.
	var erased: float = clampf(_done / 0.3, 0.0, 1.0)
	if view == FORM_ANSWER and erased < 1.0:
		_typed(start, [76.0], 76.0 * (1.0 - erased))
	else:
		_typed(start, typed, length * (_done if view != FORM_ANSWER else (_done - 0.3) / 0.7))
	_words(x, 344.0, width * 0.4, 14.0, _text, 5)
	_frame(Rect2(x, 372.0, width, 38.0), _line)
	_words(x, 440.0, width * 0.5, 14.0, _text, 8)
	_frame(Rect2(x, 468.0, width, 38.0), _line)


## Готовое резюме листом: одна страница, крупнее всего на ней строка контактов.
func _draw_resume() -> void:
	_box(Rect2(Vector2.ZERO, size), _line, 0.0)
	var sheet := Rect2(size.x * 0.24, PAD, size.x * 0.52, size.y)
	_box(sheet, _sheet, 2.0)
	var x: float = sheet.position.x + 40.0
	var width: float = sheet.size.x - 80.0
	_portrait(Rect2(x, 60.0, 104.0, 126.0))
	_words(x + 130.0, 66.0, width * 0.5, 20.0, _text, 0)
	_words(x + 130.0, 106.0, width * 0.36, 9.0, _dim, 3)
	_box(Rect2(x + 130.0, 138.0, width * 0.46, 24.0), Color(_accent, 0.8))
	for block: int in 3:
		var y: float = 220.0 + block * 104.0
		_words(x, y, width * 0.3, 12.0, _text, block * 4 + 1)
		draw_line(Vector2(x, y + 22.0), Vector2(x + width, y + 22.0), _line, 2.0)
		_words(x, y + 38.0, width * (0.8 if block == 1 else 0.45), 8.0, _dim, block + 2)
		if block == 1:
			_words(x, y + 58.0, width * 0.6, 8.0, _dim, 6)


## Отправленные отклики: строки с отметкой, две подряд одинаковые. `more` — добавился ещё один.
func _draw_sent(more: bool) -> void:
	_box(Rect2(Vector2.ZERO, size), _back, 0.0)
	_words(PAD + 8.0, 34.0, 260.0, 18.0, _text, 4)
	var glyphs: PackedStringArray = ["chat", "bag", "crate", "crate", "bag", "case", "chat"]
	if more:
		glyphs.insert(0, "sheet")
	for i: int in glyphs.size():
		var shown: float = 1.0
		if more:
			shown = _done if i == 0 else 1.0
		else:
			shown = clampf(_done * glyphs.size() - i, 0.0, 1.0)
		if shown <= 0.0:
			continue
		# Новая строка раздвигает список сверху.
		var y: float = 76.0 + (i - (1.0 - _done if more and i > 0 else 0.0)) * 76.0
		var key: int = 2 if glyphs[i] == "crate" else i * 3 + (7 if more and i == 0 else 0)
		_box(Rect2(PAD, y, size.x - PAD * 2.0, 66.0), Color(_soft if more and i == 0 else _sheet, shown))
		_logo(Rect2(PAD + 14.0, y + 10.0, 46.0, 46.0), glyphs[i], shown)
		_words(PAD + 80.0, y + 16.0, size.x * 0.32, 12.0, Color(_text, _text.a * shown), key)
		_words(PAD + 80.0, y + 42.0, size.x * 0.22, 8.0, Color(_dim, _dim.a * shown), key + 1)
		_tick(Vector2(size.x - PAD - 60.0, y + 33.0), Color(GameTheme.color("ok", theme_id), shown))


## Почта: слева список папок, входящих нет.
func _draw_inbox() -> void:
	_box(Rect2(Vector2.ZERO, size), _sheet, 0.0)
	var side: float = size.x * 0.3
	_box(Rect2(0.0, 0.0, side, size.y), _back, 0.0)
	_box(Rect2(PAD, PAD, 130.0, 38.0), _accent)
	_box(Rect2(PAD, 84.0, side - PAD * 2.0, 40.0), _soft)
	_words(PAD + 18.0, 99.0, 110.0, 10.0, _accent, 2)
	_words(PAD + 18.0, 149.0, 130.0, 10.0, _dim, 7)
	var middle := Vector2(side + (size.x - side) * 0.5, size.y * 0.4)
	var letter := Rect2(middle - Vector2(62.0, 42.0), Vector2(124.0, 84.0))
	_frame(letter, _line, 5.0)
	draw_polyline(PackedVector2Array([letter.position, middle + Vector2(0.0, 10.0), Vector2(letter.end.x, letter.position.y)]), _line, 5.0, true)
	_words(middle.x - 95.0, middle.y + 72.0, 190.0, 10.0, _dim, 5)


# --- Из чего собраны страницы -------------------------------------------------------------

func _box(rect: Rect2, fill: Color, radius: float = 6.0) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(int(radius))
	draw_style_box(style, rect)


func _frame(rect: Rect2, line: Color, width: float = 2.0) -> void:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = line
	style.set_border_width_all(int(width))
	style.set_corner_radius_all(5)
	draw_style_box(style, rect)


## Строка «слов» шириной до `width`; `from` — с какого места ряда длин, `count` — не больше стольких слов.
func _words(x: float, y: float, width: float, height: float, tint: Color, from: int, count: int = 99) -> void:
	var at: float = 0.0
	for i: int in count:
		# Заголовок крупнее — и слова в нём длиннее.
		var word: float = WORDS[(from + i) % WORDS.size()] * maxf(1.0, height / 10.0)
		if at + word > width:
			return
		_box(Rect2(x + at, y, word, height), tint, height * 0.4)
		at += word + height * 0.9


## Набранный текст: видны первые `length` пикселей, за ними курсор.
func _typed(at: Vector2, words: Array[float], length: float) -> void:
	var x: float = 0.0
	for word: float in words:
		var part: float = clampf(length - x, 0.0, word)
		if part > 1.0:
			_box(Rect2(at.x + x, at.y, part, 16.0), _text, 5.0)
		x += word + 10.0
	draw_rect(Rect2(at.x + clampf(length, 0.0, maxf(0.0, x - 6.0)) + 3.0, at.y - 7.0, 3.0, 30.0), _accent)


func _field(rect: Rect2, filled: float, part: float, from: int) -> void:
	_words(rect.position.x, rect.position.y - 18.0, 120.0, 8.0, _dim, from + 2, 2)
	_frame(rect, _accent if part > 0.0 and part < 1.0 else _line)
	if part > 0.0:
		_words(rect.position.x + 16.0, rect.position.y + 12.0, filled * part, 14.0, _text, from * 2)


func _check(at: Vector2, on: bool) -> void:
	if not on:
		_frame(Rect2(at, Vector2(18.0, 18.0)), _dim)
		return
	_box(Rect2(at, Vector2(18.0, 18.0)), _accent, 4.0)
	draw_polyline(PackedVector2Array([at + Vector2(4, 9), at + Vector2(8, 13), at + Vector2(14, 5)]), _sheet, 2.5, true)


func _tick(at: Vector2, tint: Color) -> void:
	draw_circle(at, 15.0, tint)
	draw_polyline(PackedVector2Array([at + Vector2(-7, 0), at + Vector2(-2, 6), at + Vector2(7, -6)]), _sheet, 4.0, true)


func _portrait(rect: Rect2) -> void:
	_box(rect, _line)
	var middle: float = rect.get_center().x
	draw_circle(Vector2(middle, rect.position.y + rect.size.y * 0.38), rect.size.x * 0.2, _dim)
	_box(Rect2(middle - rect.size.x * 0.32, rect.position.y + rect.size.y * 0.66, rect.size.x * 0.64, rect.size.y * 0.34), _dim, 18.0)


## Значок вакансии: по нему сквозь размытие видно, что за работа.
func _logo(rect: Rect2, glyph: String, shown: float) -> void:
	_box(rect, Color(_soft, shown), 8.0)
	var tint := Color(_accent, 0.85 * shown)
	var c: Vector2 = rect.get_center()
	var k: float = rect.size.x / 72.0
	match glyph:
		"crate":
			_box(Rect2(c - Vector2(20, 16) * k, Vector2(40, 34) * k), tint, 3.0)
			draw_rect(Rect2(c - Vector2(4, 16) * k, Vector2(8, 14) * k), Color(_soft, shown))
		"bag":
			_box(Rect2(c - Vector2(18, 8) * k, Vector2(36, 28) * k), tint, 5.0)
			draw_arc(c - Vector2(0, 8) * k, 10.0 * k, PI, TAU, 16, tint, 4.0 * k, true)
		"chat":
			_box(Rect2(c - Vector2(22, 18) * k, Vector2(44, 28) * k), tint, 9.0 * k)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-12, 8) * k, c + Vector2(2, 8) * k, c + Vector2(-12, 22) * k]), tint)
		"person":
			draw_circle(c - Vector2(0, 10) * k, 10.0 * k, tint)
			_box(Rect2(c + Vector2(-18, 4) * k, Vector2(36, 18) * k), tint, 9.0 * k)
		"sheet":
			_box(Rect2(c - Vector2(15, 20) * k, Vector2(30, 40) * k), tint, 3.0)
		_:
			_box(Rect2(c - Vector2(21, 10) * k, Vector2(42, 28) * k), tint, 4.0)
			_frame(Rect2(c - Vector2(9, 18) * k, Vector2(18, 12) * k), tint, 4.0 * k)
