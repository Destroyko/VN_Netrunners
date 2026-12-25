class_name RestSession
extends RefCounted
## Один сон или одно ожидание (docs/gameplay/time.md, «Ждать и спать»): минуты идут по одной, пока не кончится
## время или что-то не прервёт. Шагать можно и частями: экран промотки (`TimeSkip`) показывает настоящие минуты,
## поэтому время и энергия на нём всегда те, что достанутся игроку. Начинают и заканчивают через `Rest`.

## Идёт прямо сейчас (null — никто не спит и не ждёт). В сейв не попадает: сохранить посреди промотки нельзя.
static var current: RestSession = null

var mode: String
var minutes: int
## Ждёт сидя, на скамейке: силы тают медленно.
var sitting: bool = false
## Ожидание игрока: кончается на красной отметке энергии и от разговора.
var careful: bool = false
## Вырубился: спит, пока энергия не станет полной, `minutes` — только предел.
var until_rested: bool = false

var _passed: int = 0
var _woke: String = ""
var _called: bool = false


func _init(rest_mode: String, most_minutes: int) -> void:
	mode = rest_mode
	minutes = most_minutes


func begin() -> void:
	if current == self:
		return
	current = self
	EventBus.wake_requested.connect(_on_wake)
	# Вырубился — уведомления не слышит: поднятый без сил, он тут же упал бы снова.
	if not until_rested:
		EventBus.mail_received.connect(_on_mail)
		EventBus.message_received.connect(_on_message)
	if careful:
		EventBus.dialogue_started.connect(_on_talk)
	if mode == Rest.MODE_SLEEP:
		GameState.set_var(Rest.VAR_ASLEEP, true)


## Дошагать до минуты `target` от начала. false — дальше не пойдёт: время вышло или прервали.
func step_to(target: int) -> bool:
	while _passed < target and can_go_on():
		Clock.advance(1)
		_passed += 1
	return can_go_on()


func run_all() -> void:
	step_to(minutes)


func can_go_on() -> bool:
	if _passed >= minutes or not _woke.is_empty() or _called:
		return false
	if until_rested and Needs.energy() >= Needs.energy_max():
		return false
	return not careful or Fatigue.refusal(Fatigue.WAIT).is_empty()


## Проснулся или дождался. Возвращает {minutes, interrupted}: сколько прошло и что разбудило ("" — будильник).
func finish() -> Dictionary:
	EventBus.wake_requested.disconnect(_on_wake)
	if not until_rested:
		EventBus.mail_received.disconnect(_on_mail)
		EventBus.message_received.disconnect(_on_message)
	if careful:
		EventBus.dialogue_started.disconnect(_on_talk)
	GameState.set_var(Rest.VAR_ASLEEP, false)
	current = null
	EventBus.rested.emit(mode, _passed, _woke)
	return {"minutes": _passed, "interrupted": _woke}


func _on_wake(reason: String) -> void:
	if _woke.is_empty():
		_woke = reason if not reason.is_empty() else "?"


func _on_mail(_uid: String, id: String) -> void:
	if Rest.is_woken_by(Mailbox.definition(id), mode):
		_on_wake(id)


func _on_message(_uid: String, id: String) -> void:
	if Rest.is_woken_by(Messenger.definition(id), mode):
		_on_wake(id)


func _on_talk(_id: String) -> void:
	_called = true
