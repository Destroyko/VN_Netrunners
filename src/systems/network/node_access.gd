class_name NodeAccess
extends RefCounted
## Состояние текущего вторжения на узлы (docs/gameplay/hacking.md): какие сервисы вскрыты, какие
## пароли добыты и введены, есть ли права администратора, идёт ли трейс узла. Всё это живёт,
## пока цель не перенастроила защиту (`puzzles.services_reset_days` или доведённый трейс).
##
## Вынесено из `Network` (технический разбор 16.11.2026): сеть — это граф, адреса и доступность,
## а здесь — что игрок успел сделать с узлом. Состояние — в том же словаре сейва, что у сети.

## Вместо id сервиса, когда узел ждёт пароль учётной записи из заказа (`set_client_login`).
const CLIENT_LOGIN: String = "client_login"
const ROOT_USER: String = "root"

var _net: Network


func _init(network: Network) -> void:
	_net = network


## Вскрытый сервис не вечен: через `puzzles.services_reset_days` цель перенастраивает защиту
## (hacking-loop.md). Считаем лениво, по возрасту записи: тикать каждый день незачем.
## Сервис, открытый заказом, — не взлом: открыт, пока заказ идёт (`grant_order`).
func is_cracked(node_id: String, service_id: String, now: int) -> bool:
	for order: Dictionary in _orders(node_id).values():
		if (order.get("open", []) as Array).has(service_id):
			return true
	var cracked: Dictionary = _net.peek_node(node_id).get("cracked", {}) as Dictionary
	if not cracked.has(service_id):
		return false
	return now - int(cracked[service_id]) < _net.reset_minutes()


func cracked_count(node_id: String, now: int) -> int:
	var count: int = 0
	for service_variant: Variant in _net.definition(node_id).get("services", []) as Array:
		if is_cracked(node_id, str((service_variant as Dictionary).get("id", "")), now):
			count += 1
	return count


func mark_cracked(node_id: String, service_id: String, now: int) -> void:
	var entry: Dictionary = _net.node_entry(node_id)
	if not entry.has("cracked"):
		entry["cracked"] = {}
	(entry["cracked"] as Dictionary)[service_id] = now


func reset_services(node_id: String) -> void:
	_net.node_entry(node_id).erase("cracked")
	_net.node_entry(node_id).erase("root_at")
	_net.node_entry(node_id).erase("trace")
	_net.node_entry(node_id).erase("passwords")


## Трейс живёт на узле, а не в сеансе (решено 16.11.2026): взлом поднял тревогу — у вторжения
## один общий отсчёт. `dc` ставит его на паузу, повторный `connect` продолжает с того же места.
## Сбрасывается вместе с вскрытой защитой (доведённый трейс, `services_reset_days`).
func has_trace(node_id: String) -> bool:
	return _net.peek_node(node_id).has("trace")


func start_trace(node_id: String, minutes: int, now: int) -> void:
	_net.node_entry(node_id)["trace"] = {"left": minutes, "total": minutes, "at": now}


func trace_left(node_id: String) -> int:
	return int((_net.peek_node(node_id).get("trace", {}) as Dictionary).get("left", 0))


func trace_total(node_id: String) -> int:
	return int((_net.peek_node(node_id).get("trace", {}) as Dictionary).get("total", 0))


func set_trace_left(node_id: String, minutes: int) -> void:
	if has_trace(node_id):
		((_net.peek_node(node_id)["trace"]) as Dictionary)["left"] = clampi(minutes, 0, trace_total(node_id))


func clear_trace(node_id: String) -> void:
	_net.node_entry(node_id).erase("trace")


## Тревога старше окна сброса защиты — цель успокоилась, отсчёта больше нет.
func drop_stale_trace(node_id: String, now: int) -> void:
	var trace: Dictionary = _net.peek_node(node_id).get("trace", {}) as Dictionary
	if not trace.is_empty() and now - int(trace.get("at", now)) >= _net.reset_minutes():
		clear_trace(node_id)


## Взломщик достал пароль сервиса (docs/gameplay/hacking.md, «Пароль после перехвата»). Игрок
## ещё должен ввести его сам — `entered` станет true. Живёт столько же, сколько вскрытый сервис:
## сервис сбросился — при следующем взломе будет новое слово.
func remember_password(node_id: String, service_id: String, word: String) -> void:
	var entry: Dictionary = _net.node_entry(node_id)
	if not entry.has("passwords"):
		entry["passwords"] = {}
	(entry["passwords"] as Dictionary)[service_id] = {"word": word, "entered": false}


func password_of(node_id: String, service_id: String) -> String:
	var passwords: Dictionary = _net.peek_node(node_id).get("passwords", {}) as Dictionary
	return str((passwords.get(service_id, {}) as Dictionary).get("word", ""))


## Чей пароль ждёт узел: сервис, пароль которого добыт, но ещё не введён, или `CLIENT_LOGIN` —
## учётная запись из заказа. Пусто — вводить нечего. Заказ без пароля («клиент дал логин») пускает сразу.
func pending_login(node_id: String, now: int) -> String:
	var passwords: Dictionary = _net.peek_node(node_id).get("passwords", {}) as Dictionary
	var inside: bool = false
	for service_id: String in passwords.keys():
		if not is_cracked(node_id, service_id, now):
			continue
		if not bool((passwords[service_id] as Dictionary).get("entered", false)):
			return service_id
		inside = true
	# Игрок уже вошёл по перехваченному паролю — второй раз, паролем из письма, не спрашиваем.
	var login: Dictionary = client_login(node_id)
	return "" if inside or login.is_empty() or bool(login.get("entered", false)) else CLIENT_LOGIN


func enter_password(node_id: String, service_id: String) -> void:
	var passwords: Dictionary = _net.peek_node(node_id).get("passwords", {}) as Dictionary
	if passwords.has(service_id):
		(passwords[service_id] as Dictionary)["entered"] = true


## Доступ по заказу: перечисленные сервисы и, если дан, логин администратора. Держится, пока заказ
## идёт, — ни неделя, ни доведённый трейс его не закрывают, иначе заказ стало бы нечем выполнить.
func grant_order(node_id: String, order_id: String, services: Array, admin: bool) -> void:
	var entry: Dictionary = _net.node_entry(node_id)
	if not entry.has("orders"):
		entry["orders"] = {}
	(entry["orders"] as Dictionary)[order_id] = {"open": services.duplicate(), "admin": admin}


## Заказ кончился любым исходом: доступ и учётная запись, которые он дал, больше не действуют.
## Открытый сеанс не рвётся — закрыта дверь, а не соединение.
func end_order(order_id: String) -> void:
	for node_id: String in _net.touched_nodes():
		_orders(node_id).erase(order_id)
		if str(client_login(node_id).get("order", "")) == order_id:
			_net.node_entry(node_id).erase("login")


func _orders(node_id: String) -> Dictionary:
	return _net.peek_node(node_id).get("orders", {}) as Dictionary


## Заказ дал учётную запись: имя и пароль игрок вводит сам. Это не взлом: сброс защиты
## её не трогает. Та же запись второй раз (повтор эффекта) введённый пароль не забывает.
func set_client_login(node_id: String, user: String, password: String, order_id: String = "") -> void:
	var known: Dictionary = client_login(node_id)
	if str(known.get("user", "")) == user and str(known.get("password", "")) == password:
		known["order"] = order_id
		return
	_net.node_entry(node_id)["login"] = {"user": user, "password": password, "entered": false, "order": order_id}


## Учётная запись из заказа {user, password, entered, order} или пустой словарь.
func client_login(node_id: String) -> Dictionary:
	return _net.peek_node(node_id).get("login", {}) as Dictionary


## Чей это стол: имя из заказа, иначе — хозяин стола из данных узла.
func login_user(node_id: String) -> String:
	var user: String = str(client_login(node_id).get("user", ""))
	if not user.is_empty():
		return user
	return str((_net.definition(node_id).get("desktop", {}) as Dictionary).get("user", "user"))


## Под кем игрок на узле: `root` — права подняты взломом, иначе тот, чьим паролем вошёл (или чей это ПК).
## Только показ: что разрешено, решают `has_admin` и `has_admin_login`.
func session_user(node_id: String, now: int) -> String:
	return ROOT_USER if has_root(node_id, now) else login_user(node_id)


## Игрок ввёл пароль. Ждали учётную запись (`CLIENT_LOGIN`) — должно совпасть и имя `user`. После
## взлома имя не спрашивают, а подходит и перехваченный пароль, и пароль из заказа: оба верные.
func try_password(node_id: String, service_id: String, text: String, user: String = "") -> bool:
	var typed: String = _plain(text)
	if typed.is_empty():
		return false
	var login: Dictionary = client_login(node_id)
	if service_id == CLIENT_LOGIN and _plain(user) != _plain(str(login.get("user", ""))):
		return false
	var by_order: bool = typed == _plain(str(login.get("password", "")))
	if not by_order and typed != _plain(password_of(node_id, service_id)):
		return false
	if by_order:
		login["entered"] = true
	enter_password(node_id, service_id)
	return true


## Регистр и «ё» не важны: имя и пароль переписывают из письма руками.
static func _plain(text: String) -> String:
	return text.strip_edges().to_lower().replace("ё", "е")


## `rootstep` поднял права на узле: они держатся и после `dc`, пока цель не перенастроила защиту
## (доведённый трейс, `services_reset_days`) — как вскрытые сервисы.
func grant_root(node_id: String, now: int) -> void:
	_net.node_entry(node_id)["root_at"] = now


func has_root(node_id: String, now: int) -> bool:
	var entry: Dictionary = _net.peek_node(node_id)
	return entry.has("root_at") and now - int(entry["root_at"]) < _net.reset_minutes()


## Заказчик дал логин администратора: на этом узле игрок сразу с правами (удалить, положить —
## работа офисного технаря). Логин не взлом — сбросы сервисов его не трогают.
func has_admin_login(node_id: String) -> bool:
	return bool(_net.peek_node(node_id).get("admin_login", false)) \
		or _orders(node_id).values().any(func(order: Dictionary) -> bool: return bool(order.get("admin", false)))
