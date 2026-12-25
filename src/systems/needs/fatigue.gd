class_name Fatigue
extends RefCounted
## Герой слишком устал (docs/gameplay/needs.md, «Красная отметка»): на красной отметке энергии часть
## действий закрыта, вместо них — мысль героя. Какие действия бывают и что он при этом думает —
## `data/needs.json`, раздел `tired`; порог — `Needs.is_energy_red`.
##
## Усталость не запирает игру: пока кровать закрыта, поднять энергию нечем, и отказа нет.

## Сесть за свой ПК.
const PC: String = "pc"
## Ждать до будильника.
const WAIT: String = "wait"


## Мысль героя вместо действия; пусто — сил хватает.
static func refusal(action: String) -> String:
	if not Needs.is_energy_red():
		return ""
	if is_bed_closed():
		return ""
	# Подключён к чужому узлу: отключиться можно только за ПК, а там могут идти трейс и отсчёт задания.
	if action == PC and HackSession.new(Network.for_game()).has_connection():
		return ""
	return text_of(action)


## Сюжет не даёт лечь спать.
static func is_bed_closed() -> bool:
	return not bool(Triggers.check_attempt("attempt.sleep")["ok"])


static func text_of(action: String) -> String:
	return str((DataLoader.needs().get("tired", {}) as Dictionary).get(action, ""))
