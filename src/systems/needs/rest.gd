class_name Rest
extends RefCounted
## Сон и ожидание (docs/gameplay/needs.md, «Сон и будильник»; docs/gameplay/time.md, «Ждать и
## спать»): время проматывается до будильника или до события, которое будит.
##
## Чистые правила без сцен. Кровать в комнате и консоль F1 только вызывают их. Время двигает
## `Clock.advance` по минуте: так все, кто слушает ход часов (трейс, потребности), видят сон как
## обычное течение времени, а будящее событие может остановить промотку на своей минуте.

const MODE_SLEEP: String = "sleep"
const MODE_WAIT: String = "wait"

## Важное письмо или сообщение (поле `wakes` в данных): будит только днём или и среди ночи.
const WAKES_DAY: String = "day"
const WAKES_ALWAYS: String = "always"
const WAKES: PackedStringArray = [WAKES_DAY, WAKES_ALWAYS]

## Герой спит прямо сейчас: потребности (шаг 3 M2) по нему решают, тратить энергию или копить.
const VAR_ASLEEP: String = "rest.asleep"

const DEFAULT_ALARM: int = 480
## Шаг минут в будильнике.
const ALARM_STEP: int = 5


## Будильник по умолчанию в окне кровати (минуты от начала суток).
static func default_alarm() -> int:
	return int(_cfg().get("alarm_default", DEFAULT_ALARM))


## Что стоит в будильнике, когда его открыли. Обычно на час вперёд: случайное нажатие не съест сутки
## (разработчик, 25.12.2026). Вечером, ночью и без сил ложатся до утра.
static func suggested_alarm(mode: String) -> int:
	var now: int = GameState.minute
	if mode == MODE_SLEEP and (is_night() or Needs.is_energy_red()):
		return default_alarm()
	return posmod(ceili((now + 60) / float(ALARM_STEP)) * ALARM_STEP, Clock.minutes_per_day)


static func is_night() -> bool:
	var now: int = GameState.minute
	return now >= int(_cfg().get("night_from", 1260)) or now < int(_cfg().get("night_to", 360))


## Прерывает ли сон или ожидание пришедшее прямо сейчас письмо или сообщение. Без `wakes` — никогда: реклама и
## письмо об оплате подождут. Кто не спит, ночное письмо видит сразу.
static func is_woken_by(definition: Dictionary, mode: String) -> bool:
	match str(definition.get("wakes", "")):
		WAKES_ALWAYS:
			return true
		WAKES_DAY:
			return mode != MODE_SLEEP or not is_night()
	return false


## Сколько минут до ближайшего `alarm` (минуты от начала суток). Будильник на текущую минуту —
## это через сутки, как у настоящего будильника.
static func minutes_until(alarm: int) -> int:
	var per_day: int = Clock.minutes_per_day
	var target: int = posmod(alarm, per_day)
	var left: int = posmod(target - GameState.minute, per_day)
	return per_day if left == 0 else left


static func sleep_until(alarm: int) -> Dictionary:
	return _run(sleeping(alarm))


## Ждать до будильника; `sitting` — на скамейке. Дошёл до красной отметки — ожидание кончается: иначе оно само
## довело бы героя до вырубания (разработчик, 25.12.2026). Важное письмо или сообщение и разговор его прерывают.
static func wait_until(alarm: int, sitting: bool = false) -> Dictionary:
	return _run(waiting(alarm, sitting))


## Сон до будильника, ещё не начатый: экран промотки шагает по нему сам.
static func sleeping(alarm: int) -> RestSession:
	return RestSession.new(MODE_SLEEP, minutes_until(alarm))


static func waiting(alarm: int, sitting: bool = false) -> RestSession:
	var session := RestSession.new(MODE_WAIT, minutes_until(alarm))
	session.sitting = sitting
	session.careful = true
	return session


## Промотать время нельзя, пока идёт разговор, отсчёт задания или открыто подключение к чужому узлу.
static func can_wait() -> bool:
	return not DialogueManager.is_active() and not QuestTimer.any_running() \
			and not HackSession.new(Network.for_game()).has_connection()


## Вырубился: сон без будильника, пока энергия не станет полной (не дольше `rest.pass_out_max_minutes`
## на случай, если голод почти не даёт восстановиться). Будящие события прерывают и его.
static func sleep_until_rested() -> Dictionary:
	var session := RestSession.new(MODE_SLEEP, int(_cfg().get("pass_out_max_minutes", 1440)))
	session.until_rested = true
	return _run(session)


static func is_asleep() -> bool:
	return bool(GameState.get_var_or(VAR_ASLEEP, false))


static func is_sitting() -> bool:
	return is_running() and RestSession.current.sitting


## Идёт сон или ожидание: посреди него игру не сохранить.
static func is_running() -> bool:
	return RestSession.current != null


## Промотать `minutes` сна или ожидания. Возвращает {minutes, interrupted}: сколько прошло и
## что разбудило ("" — будильник). Заметность ото сна не зависит: она спадает за тихие сутки (Heat).
static func pass_time(minutes: int, mode: String) -> Dictionary:
	return _run(RestSession.new(mode, minutes))


static func _run(session: RestSession) -> Dictionary:
	session.begin()
	session.run_all()
	return session.finish()


## «08:00» → 480; не время — -1.
static func parse_clock(text: String) -> int:
	var parts: PackedStringArray = text.strip_edges().split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return -1
	var h: int = int(parts[0])
	var m: int = int(parts[1])
	if h < 0 or h > 23 or m < 0 or m > 59:
		return -1
	return h * 60 + m


static func _cfg() -> Dictionary:
	return DataLoader.balance().get("rest", {}) as Dictionary
