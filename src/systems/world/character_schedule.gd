class_name CharacterSchedule
extends RefCounted
## Где персонаж сейчас (docs/gameplay/locations.md, «Персонажи в локациях: расписание»).
##
## Расписание — поле `schedule` у персонажа в `data/characters.json`: список строк
## {when, at, pose, outfit, door, locked_text, rect}; срабатывает первая подходящая сверху, поэтому сюжетные
## исключения ставятся выше распорядка. `when` — общий язык условий. `at: null` или ни одной
## подходящей строки — персонажа нет дома. Чистые правила: сцена только спрашивает.

const DOOR_LOCKED: String = "locked"
## Плашка персонажа в кадре, пока нет рендера с ним: [x, y, ширина, высота] в долях экрана.
const DEFAULT_RECT: Array = [0.42, 0.3, 0.16, 0.5]
const OBJECT_PREFIX: String = "chr_"

## Момент, на который герой увидел кадр (день, минута). Пока он в кадре, персонажи стоят так, как стояли,
## когда он вошёл: на глазах никто не меняет место и позу. Двери и вывод из комнаты живут по часам.
## Не в сейве: после загрузки герой видит кадр заново.
static var _seen_at: Vector2i = Conditions.NOW


## Герой увидел кадр: вошёл, вернулся из-за ПК, проснулся.
static func look() -> void:
	_seen_at = Vector2i(GameState.day, GameState.minute)


## Кадра больше нет — считать по часам.
static func look_away() -> void:
	_seen_at = Conditions.NOW


## Текущая строка расписания ({} — ни одна не подходит).
static func entry(character: String) -> Dictionary:
	return _entry_at(character, Conditions.NOW)


## Строка, по которой персонаж стоит в кадре на глазах у героя. Флаги действуют сразу, часы — нет.
static func shown_entry(character: String) -> Dictionary:
	return _entry_at(character, _seen_at)


static func _entry_at(character: String, moment: Vector2i) -> Dictionary:
	var def: Variant = DataLoader.characters().get(character, {})
	if not (def is Dictionary):
		return {}
	for row_variant: Variant in (def as Dictionary).get("schedule", []) as Array:
		var row: Dictionary = row_variant as Dictionary
		if row != null and Conditions.check_all_at(row.get("when", []) as Array, moment):
			return row
	return {}


## Локация персонажа сейчас; "" — его нет дома.
static func location_of(character: String) -> String:
	var at: Variant = entry(character).get("at", null)
	return "" if at == null else str(at)


static func is_home(character: String) -> bool:
	return not location_of(character).is_empty()


## Комната открыта: хозяин дома и в его строке нет `"door": "locked"`.
static func room_open(owner: String) -> bool:
	return is_home(owner) and str(entry(owner).get("door", "")) != DOOR_LOCKED


## Что скажет герой у закрытой двери (`locked_text` строки расписания); "" — решает сама дверь.
static func locked_text(owner: String) -> String:
	return str(entry(owner).get("locked_text", ""))


## Персонажи, которые сейчас стоят в локации, — объектами кадра: клик открывает темы разговора.
static func objects_in(location: String) -> Array:
	var found: Array = []
	for character: Variant in DataLoader.characters().keys():
		var id: String = str(character)
		var row: Dictionary = shown_entry(id)
		if str(row.get("at", "")) != location:
			continue
		found.append({
			"id": OBJECT_PREFIX + id, "kind": "character", "character": id,
			"title": CharacterNames.display(id),
			"pose": str(row.get("pose", "")), "outfit": str(row.get("outfit", "")),
			"rect": row.get("rect", DEFAULT_RECT),
			"mask": str(frame_in(location, id).get("mask", "")),
		})
	return found


## Кадр локации, в котором персонаж нарисован: вариант из `background.with` под его нынешнюю позу
## ({character, pose, image, empty, mask}). {} — персонажа здесь нет или кадра с ним ещё нет.
static func frame_in(location: String, character: String = "") -> Dictionary:
	for variant: Dictionary in (Locations.def_of(location).get("background", {}) as Dictionary).get("with", []) as Array:
		var who: String = str(variant.get("character", ""))
		if not character.is_empty() and who != character:
			continue
		var row: Dictionary = shown_entry(who)
		if str(row.get("at", "")) == location and str(row.get("pose", "")) == str(variant.get("pose", "")):
			return variant
	return {}


## Куда вывести героя из комнаты, которая закрылась: локация, где стоит дверь с `owner`, ведущая
## сюда. "" — выводить не надо (комната не чужая или ещё открыта).
static func evict_to(location: String) -> String:
	var all: Dictionary = Locations.all()
	for from: String in all.keys():
		for object_variant: Variant in (all[from] as Dictionary).get("objects", []) as Array:
			var door: Dictionary = object_variant as Dictionary
			if door == null or str(door.get("to", "")) != location:
				continue
			var owner: String = str(door.get("owner", ""))
			if not owner.is_empty() and not room_open(owner):
				return from
	return ""
