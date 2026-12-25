extends Node
## Слушатель потребностей: ход часов → правила `Needs`, их события → шина. Логики здесь нет,
## кроме одного: вырубание (docs/gameplay/needs.md, «Вырубание»).
##
## Вырубание откладывается на следующий кадр (`call_deferred`): энергия кончается посреди хода
## часов, а сон сам двигает часы — двигать их изнутри их же сигнала нельзя. Если в этот момент шло
## ожидание у кровати, оно прерывается, и вместо него начинается сон.

## Потребности считаются, только пока идёт игра (`Clock.running`): тесты и отладочные запуски
## сцен двигают часы сами, и там герой не должен вырубаться посреди проверки трейса. Тесты
## потребностей включают их этим флагом.
var always_on: bool = false

var _pass_out_pending: bool = false
## Экран взял подачу вырубания на себя и сам позовёт сон, когда погаснет.
var _claimed: bool = false
## Кто взял подачу. Ушёл из дерева, не дождавшись конца занавеса (смена сцены, тест закрыл окно), —
## сон идёт без него: иначе `_pass_out_pending` висит и герой больше не вырубается (ISS-021).
var _claimer: Node = null


func _ready() -> void:
	EventBus.time_advanced.connect(_on_time_advanced)
	EventBus.game_loaded.connect(_on_game_loaded)


func _on_time_advanced(_minute: int, minutes_passed: int) -> void:
	if not Clock.running and not always_on:
		return
	for event: String in Needs.pass_minutes(minutes_passed, Rest.is_asleep(), Rest.is_sitting(), Rest.is_running()):
		if event == Needs.EVENT_PASSED_OUT:
			_schedule_pass_out()
		else:
			EventBus.need_warned.emit(event)


## Загрузили игру под занавесом: сон остался в прежнем мире.
func _on_game_loaded(_slot: String) -> void:
	_forget_claimer()
	_pass_out_pending = false


func _schedule_pass_out() -> void:
	if _pass_out_pending:
		return
	_pass_out_pending = true
	EventBus.wake_requested.emit(Loc.t("вырубился"))
	call_deferred("_begin_pass_out")


## Сначала — сигнал: экран (стол или комната) может взять подачу на себя (`claim_pass_out`) и
## позвать `sleep_after_pass_out`, когда экран погаснет, — чтобы часы не прыгнули на глазах у
## игрока. Никто не взял (тесты, сцена без подачи) — сон сразу.
func _begin_pass_out() -> void:
	_claimed = false
	EventBus.passed_out.emit()
	if not _claimed:
		sleep_after_pass_out()


func claim_pass_out(by: Node = null) -> void:
	_claimed = true
	_forget_claimer()
	if by != null:
		_claimer = by
		by.tree_exiting.connect(_on_claimer_gone)


func _on_claimer_gone() -> void:
	_forget_claimer()
	if _pass_out_pending:
		call_deferred("sleep_after_pass_out")


func _forget_claimer() -> void:
	if _claimer != null and is_instance_valid(_claimer) and _claimer.tree_exiting.is_connected(_on_claimer_gone):
		_claimer.tree_exiting.disconnect(_on_claimer_gone)
	_claimer = null


## Подача вырубания ещё идёт (экран не позвал сон).
func is_pass_out_pending() -> bool:
	return _pass_out_pending


## Сон до полного восстановления, без будильника. Подключение к узлу никто не закрывает — трейс
## идёт. Отметка — для комнаты: она открывается уже после сна и проявляет картинку из черноты.
func sleep_after_pass_out() -> void:
	if not _pass_out_pending:
		return
	_forget_claimer()
	_pass_out_pending = false
	var report: Dictionary = Rest.sleep_until_rested()
	GameState.set_var(Needs.VAR_WOKE_AFTER_PASS_OUT, true)
	EventBus.woke_after_pass_out.emit(int(report["minutes"]))
