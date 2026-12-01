class_name TerminalHelp
extends RefCounted
## Справка терминала: `help` и `help <команда>` (docs/tech/terminal-spec.md, «Служебные»).
## Тексты короткие и без технического жаргона.

## Команда → [синтаксис, что делает]. Порядок — как в `help`.
const COMMANDS: Dictionary = {
	"pwd": ["pwd", "показать текущий каталог"],
	"ls": ["ls [путь]", "список файлов: права, размер, имя"],
	"cd": ["cd <путь>", "перейти в каталог; cd .. — на уровень выше, cd / — в корень"],
	"cat": ["cat <файл>", "показать содержимое файла"],
	"cp": ["cp <файл> <куда>", "скопировать файл; на удалённом узле — с правами администратора"],
	"get": ["get <файл> [куда]", "скачать файл с удалённого узла на свой ПК (по умолчанию /home/downloads)"],
	"put": ["put <файл> [путь на узле]", "скопировать файл со своего ПК на удалённый узел"],
	"mv": ["mv <файл> <куда>", "переместить или переименовать"],
	"edit": ["edit <файл>", "открыть текстовый файл в редакторе"],
	"rm": ["rm <файл или маска>", "удалить файл; * — все файлы в каталоге"],
	"mkdir": ["mkdir <путь>", "создать каталог"],
	"scan": ["scan", "показать соседние узлы"],
	"probe": ["probe [адрес]", "просканировать узел: порты и защита"],
	"connect": ["connect <адрес>", "подключиться к узлу"],
	"dc": ["dc", "разорвать соединение"],
	"nodes": ["nodes", "список известных узлов"],
	"progs": ["progs", "установленные программы"],
	"run": ["run <программа> [порт]", "запустить программу; то же: <программа> [порт]"],
	"reboot": ["reboot", "перезагрузить устройство; фоновые задачи прерываются"],
	"decrypt": ["decrypt <файл> [ключ]", "расшифровать файл: в фоне или сразу файлом ключа"],
	"history": ["history", "история команд (последние 50)"],
	"clear": ["clear", "очистить экран"],
	"help": ["help [команда]", "список команд или подробности по одной"],
}

## Ширина столбца команд в таблице `help` (вычитка 01.12.2026: таблицей, как `progs`).
const WIDTHS: Array[int] = [10]


static func show(args: PackedStringArray, result: TermResult) -> void:
	if args.is_empty():
		# Программы в общий список не входят: их показывает `progs`, а `help <программа>` работает.
		result.add_as(TermTable.row([Loc.t("КОМАНДА"), Loc.t("ОПИСАНИЕ")], WIDTHS), "dim")
		for name: String in COMMANDS.keys():
			if name == "decrypt" and not Gates.is_open(Gates.AUTOCRACK):
				continue
			result.add(TermTable.row([name, Loc.t(str((COMMANDS[name] as Array)[1]))], WIDTHS))
		return

	var name: String = args[0].to_lower()
	if COMMANDS.has(name) and not (name == "decrypt" and not Gates.is_open(Gates.AUTOCRACK)):
		var entry: Array = COMMANDS[name] as Array
		result.add(Loc.t(str(entry[0])))
		result.add(Loc.t(str(entry[1])))
	elif Programs.is_program(name):
		result.add(Loc.t("%s [порт]") % name)
		result.add(Programs.about(name))
	else:
		result.add(Loc.t("команда не найдена: %s") % args[0])
