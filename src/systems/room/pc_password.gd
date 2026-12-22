class_name PcPassword
extends RefCounted
## Пароль своего ПК (docs/gameplay/hacking.md, «Пароль своего ПК»): на обычной ОС его нет, хакерская
## при первом запуске просит задать, дальше при каждой загрузке — экран входа, где пароль вводится
## сам (герой его знает). Механически пароль ни на что не влияет.
##
## Чистые правила: стол показывает экран и передаёт сюда, что набрал игрок.

const VAR_PASSWORD: String = "pc.password"
## Загрузка закончилась — при следующем входе за стол показать экран входа (один раз).
const VAR_LOGIN_PENDING: String = "pc.login_pending"
const MIN_LENGTH: int = 4
const MAX_LENGTH: int = 24


## Хакерская ОС стоит, а пароль ещё не задан — стол просит задать.
static func needs_setup() -> bool:
	return str(GameState.get_var_or(Terminal.VAR_OS, Terminal.OS_NORMAL)) == "hacker" and password().is_empty()


static func password() -> String:
	return str(GameState.get_var_or(VAR_PASSWORD, ""))


## Почему не принять ("" — можно).
static func check(text: String, repeat: String) -> String:
	if text.length() < MIN_LENGTH or text.length() > MAX_LENGTH:
		return Loc.t("пароль: от %d до %d символов") % [MIN_LENGTH, MAX_LENGTH]
	if text != repeat:
		return Loc.t("пароли не совпадают")
	return ""


## Задать пароль. "" — сохранён (событие `pc_password_set` — на нём сюжет закрывает главу 1).
static func save(text: String, repeat: String) -> String:
	var error: String = check(text, repeat)
	if not error.is_empty():
		return error
	GameState.set_var(VAR_PASSWORD, text)
	EventBus.pc_password_set.emit()
	return ""


## ПК загрузился с хакерской ОС и паролем — при входе за стол будет экран входа.
static func on_booted() -> void:
	if str(GameState.get_var_or(Terminal.VAR_OS, Terminal.OS_NORMAL)) == "hacker" and not password().is_empty():
		GameState.set_var(VAR_LOGIN_PENDING, true)


static func login_pending() -> bool:
	return bool(GameState.get_var_or(VAR_LOGIN_PENDING, false))


## Экран входа нужен сейчас — и больше не нужен, пока ПК снова не загрузится.
static func take_login() -> bool:
	if not login_pending():
		return false
	GameState.set_var(VAR_LOGIN_PENDING, false)
	return true
