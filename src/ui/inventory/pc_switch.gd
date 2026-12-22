class_name PcSwitch
extends RefCounted
## Кнопка питания своего ПК из комнаты: «Включить» и «Выключить» в меню системного блока.
## Правила питания — `PcPower`; здесь — что нажатие делает кроме них.


## ПК работает или уже загружается: следующее нажатие его выключит.
static func is_running() -> bool:
	return PcPower.is_on() or PcPower.is_booting()


## Загрузка идёт под полоской, экран показывает `BootOverlay`; с флешкой в гнезде — установка системы.
static func turn_on() -> void:
	# Сценарная реакция (docs/tech/story-engine.md): сюжет может попросить не включать ПК.
	var allowed: Dictionary = StoryEngine.attempt("attempt.pc_power_on")
	if not bool(allowed["ok"]):
		if not str(allowed["text"]).is_empty():
			EventBus.hero_thought.emit(str(allowed["text"]))
		return
	PcPower.power_on()


static func turn_off() -> void:
	if PcPower.is_booting():
		PcPower.abort_boot()
		return
	PcPower.shut_down()
	# Спрятанный стол с открытыми окнами закрывается вместе с ПК.
	Desktop.discard_kept()
