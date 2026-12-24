class_name LoadGame
extends RefCounted
## Открыть сохранение — одно место для «Продолжить», «Загрузить» и консоли F1: состояние читает
## `SaveSystem`, здесь только смена экрана. Герой оказывается в комнате, стол собирается заново.

## Начало дней 1–5 для проверки первой главы (docs/tech/testing.md, «Начать с любого дня»). В сборку для
## игрока не входит: консоль есть только в отладочной.
const DAY_FILES: String = "res://tools/day_saves/day_%d.json"


## Возвращает "" или текст ошибки; при ошибке идущая игра не тронута.
static func from_slot(tree: SceneTree, slot: String) -> String:
	return _open(tree, SaveSystem.path_of(slot))


static func from_day(tree: SceneTree, day: int) -> String:
	return _open(tree, DAY_FILES % day)


static func _open(tree: SceneTree, path: String) -> String:
	var got: Dictionary = SaveSystem.read_file(path)
	if not bool(got["ok"]):
		return str(got["error"])
	Desktop.discard_kept()
	PhoneOverlay.close()
	InventoryOverlay.close()
	SaveSystem.apply(got["data"] as Dictionary, path.get_file().get_basename())
	CityOutage.turn(false)
	CityBackdrop.release()
	Clock.start()
	tree.change_scene_to_file(Screens.ROOM)
	return ""
