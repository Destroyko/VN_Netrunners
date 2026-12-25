class_name Room
extends RefCounted
## Комната героя: что показывает монитор, что делает системный блок и как работает флешка
## (docs/gameplay/hacking.md, «Комната: взаимодействие с ПК»).
##
## Чистые правила без сцен. Сцена комнаты (src/ui/room.gd) только показывает текст и передаёт
## клики. Сюжет сюда не проникает: кто и когда дал флешку, решают рельсы (docs/tech/gates.md).


static func os_level() -> String:
	return str(GameState.get_var_or(Terminal.VAR_OS, Terminal.OS_NORMAL))


## Что на мониторе. `desktop` — рабочий стол загрузился; иначе `lines` — экран вместо него: версия
## системы и ошибки. `console` — под ошибками работает терминал (сломан свой файл — чинить можно
## самому, hacking.md). Старая ОС и недописанная система не загрузились вовсе: вводить некуда
## (разработчик, 22.12.2026, 25.12.2026).
static func monitor(home: Filesystem) -> Dictionary:
	if PcPower.is_broken():
		return {"desktop": false, "lines": PackedStringArray(DataLoader.terminal().get("broken_install_errors", []) as Array), "console": false}
	var old: bool = os_level() == Terminal.OS_OLD
	var desktop: bool = SystemFiles.has_desktop(home) and not old
	var lines: PackedStringArray = []
	if not desktop:
		lines.append("fatal error")
		if old:
			# Система не стартует, потому что устарела (разработчик, 26.11.2026) — сухие строки
			# системы, без подсказки, где взять новую. Текст — data/terminal.json.
			for line: Variant in DataLoader.terminal().get("old_os_errors", []) as Array:
				lines.append(str(line))
		else:
			lines.append_array(SystemFiles.boot_errors(home))
	return {"desktop": desktop, "lines": lines, "console": not desktop and not old}


## Экран ПК, который включён, но стол не загрузил: строки для монитора. Пусто — показывать нечего.
static func failed_screen() -> PackedStringArray:
	if not PcPower.is_on():
		return PackedStringArray()
	var report: Dictionary = monitor(Filesystem.for_node(Network.HOME_ID))
	if bool(report["desktop"]):
		return PackedStringArray()
	# Недописанная система имени и версии о себе не выводит.
	var lines: PackedStringArray = PackedStringArray() if PcPower.is_broken() else Terminal.banner_of(os_level())
	lines.append_array(report["lines"] as PackedStringArray)
	return lines


## Клик по системному блоку без предмета: что внутри. Железо пока одно, апгрейды — M2.
static func hardware() -> PackedStringArray:
	return PackedStringArray([
		Loc.t("системный блок: обычное железо, без апгрейдов"),
		Loc.t("ОС: ") + os_level(),
	])


## Вставить носитель в системный блок (перетащил из инвентаря или «Вставить»): он переезжает в
## гнездо ПК (одно на ПК). Сам ничего не делает: резервная флешка ставит систему при включении
## (`PcPower.power_on`, шаг 7.5). Гнездо занято — сначала вынуть. Возвращает {ok, lines}.
static func insert(uid: String, home: Filesystem) -> Dictionary:
	var found: Dictionary = Inventory.find(uid)
	var kind: String = str((found.get("entry", {}) as Dictionary).get("kind", ""))
	if found.is_empty():
		return {"ok": false, "lines": PackedStringArray([Loc.t("этого предмета у тебя нет")])}
	if not Inventory.accepts(Inventory.PC, kind):
		return {"ok": false, "lines": PackedStringArray([Loc.t("%s: к системному блоку это не подключить") % Inventory.name_of(kind)])}
	if not Inventory.list(Inventory.PC).is_empty() and str(found["container"]) != Inventory.PC:
		return {"ok": false, "lines": PackedStringArray([Loc.t("в системном блоке уже стоит флешка")])}
	var error: String = Inventory.move(uid, Inventory.PC)
	if not error.is_empty():
		return {"ok": false, "lines": PackedStringArray([error])}
	return {"ok": true, "lines": PackedStringArray([Loc.t("вставлено: %s") % Inventory.name_of(kind)])}


## Вынуть носитель из системного блока обратно в инвентарь. "" — вынул, иначе причина.
static func eject() -> String:
	var slot: Array = Inventory.list(Inventory.PC)
	if slot.is_empty():
		return Loc.t("в системном блоке ничего нет")
	return Inventory.move(str((slot[0] as Dictionary)["uid"]), Inventory.HERO)


static func inserted() -> Dictionary:
	var slot: Array = Inventory.list(Inventory.PC)
	return slot[0] as Dictionary if not slot.is_empty() else {}


## Установка системы с носителя (`PcPower.finish_power_on`). Возвращает {ok, lines, restored,
## os_changed}. Флешка не расходуется: она остаётся резервной копией навсегда. ОС она только
## поднимает (old → normal) и никогда не понижает: с хакерской ОС ничего не меняется.
static func use_item(item_id: String, home: Filesystem) -> Dictionary:
	var result: Dictionary = {"ok": false, "lines": PackedStringArray(), "restored": PackedStringArray(), "os_changed": false}
	var lines: PackedStringArray = result["lines"]
	if not Inventory.has(item_id):
		lines.append(Loc.t("этого предмета у тебя нет"))
		return result
	if Inventory.kind_of(item_id) != Inventory.KIND_RESTORE:
		lines.append(Loc.t("%s: к системному блоку это не подключить") % Inventory.name_of(item_id))
		return result

	result["ok"] = true
	if os_level() == Terminal.OS_OLD:
		GameState.set_var(Terminal.VAR_OS, Terminal.OS_NORMAL)
		result["os_changed"] = true
		lines.append(Loc.t("установлена обычная ОС"))
	var restored: PackedStringArray = SystemFiles.restore_system(home)
	result["restored"] = restored
	for path: String in restored:
		lines.append(Loc.t("восстановлено: %s") % path)
	if lines.is_empty():
		lines.append(Loc.t("системные файлы на месте, чинить нечего"))
	if not restored.is_empty() or bool(result["os_changed"]):
		EventBus.system_restored.emit(restored, bool(result["os_changed"]))
	return result
