class_name PassOutCurtain
extends Control
## Вырубание на экране (docs/gameplay/needs.md, «Вырубание»): экран гаснет, на чёрном — «я слишком
## устал…», под ней «ты еле добрался до кровати и уснул», потом текст гаснет и картинка проявляется уже
## в комнате. Чёрный экран — тот же, что в диалогах (`DialogueBlackScreen`): вид и размер букв один.
## Правил здесь нет: сон идёт в `Rest`, это только подача. Тексты — `data/needs.json`.
## Пока занавес идёт, часы стоят (`Clock.pause`), как в диалоге.

const PAUSE_REASON: String = "pass_out"
const LINE_SECONDS: float = 2.5
const FADE_SECONDS: float = 1.0
const CAPTION_SECONDS: float = 2.5

## Анимации выключаются в тестах: занавес проходит сразу.
static var animate: bool = true

signal finished

var _black: DialogueBlackScreen
var _lines: PackedStringArray = []


func _init() -> void:
	name = "PassOutCurtain"
	# Затемнение накрывает экран: строка цели под ним не нужна.
	add_to_group(QuestTracker.COVER_GROUP)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # пока идёт занавес, кликать по столу нельзя
	theme = DialogueSkin.theme()
	_black = DialogueBlackScreen.new()
	add_child(_black)


static func text(key: String) -> String:
	return str((DataLoader.needs().get("thoughts", {}) as Dictionary).get(key, ""))


## Экран гаснет → реплика → подпись под ней. В конце — `finished` (стол меняет сцену).
func play_falling_asleep() -> void:
	Clock.pause(PAUSE_REASON)
	_lines = [text("passing_out"), text("passed_out_caption")]
	_black.font_size = roundi(DialogueOverlay.BLACK_FONT_SIZE * RoomHud.unit_for(get_viewport_rect().size))
	if not animate:
		_black.show_line(_lines, 1, true)
		_done()
		return
	_black.show_line(_lines, 0, false)
	var tween := create_tween()
	tween.tween_interval(DialogueBlackScreen.FADE_SECONDS + DialogueBlackScreen.LINE_SECONDS + LINE_SECONDS)
	tween.tween_callback(func() -> void: _black.show_line(_lines, 1, false))
	tween.tween_interval(DialogueBlackScreen.LINE_SECONDS + CAPTION_SECONDS)
	tween.tween_callback(_done)


## Уже в комнате: текст гаснет, из черноты проявляется картинка, часы снова идут.
func play_waking_up() -> void:
	Clock.pause(PAUSE_REASON)
	if not animate:
		_wake_done()
		return
	var tween := create_tween()
	if _black.visible:
		_black.leave_text(tween)
	else:
		_black.open_empty()
		_black.modulate.a = 1.0
	tween.tween_property(_black, "modulate:a", 0.0, FADE_SECONDS)
	tween.tween_callback(_wake_done)


func caption_text() -> String:
	return _lines[1]


func line_text() -> String:
	return _lines[0]


func _done() -> void:
	finished.emit()


func _wake_done() -> void:
	Clock.resume(PAUSE_REASON)
	queue_free()


## Пауза часов живёт столько же, сколько занавес: убрали его посреди анимации (смена сцены,
## тест) — часы не остаются стоять (ISS-020, ISS-021).
func _exit_tree() -> void:
	Clock.resume(PAUSE_REASON)
