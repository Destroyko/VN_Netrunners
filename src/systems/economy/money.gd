class_name Money
extends RefCounted
## Как игра пишет деньги. Одно место на все окна: сменить валюту — поменять знак здесь
## (docs/gameplay/economy.md, «Валюта»). В состоянии и данных — просто числа.

const SIGN: String = "$"


## Сумма: «$150», долг — «-$20».
static func text(amount: int) -> String:
	return ("-" if amount < 0 else "") + SIGN + str(absi(amount))


## Изменение суммы для истории операций: «+$60», «-$200».
static func delta(amount: int) -> String:
	return ("+" if amount >= 0 else "") + text(amount)
