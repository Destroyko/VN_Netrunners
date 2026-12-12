class_name Books
extends RefCounted
## Книги (docs/gameplay/skills.md, «Книги»): книга — предмет (`kind: book` в data/items.json) со
## своим временем чтения (`read_minutes`), серией и томом. Прогресс — прочитанные минуты в
## переменной `book.read.<id>` (в сейве). Тома серии — по порядку: следующий не начать, пока не
## прочитан предыдущий. Чистые правила; экран чтения только двигает часы и зовёт `read`.

const KIND_BOOK: String = "book"
const VAR_PREFIX: String = "book.read."
## Книгу читают из инвентаря героя или с полки в комнате (пока полка — стеллаж).
const SOURCES: PackedStringArray = [Inventory.HERO, Inventory.STORAGE]
const DEFAULT_MINUTES: int = 720


static func is_book(kind: String) -> bool:
	return Inventory.kind_of(kind) == KIND_BOOK


static func _def(kind: String) -> Dictionary:
	return Inventory.definitions().get(kind, {}) as Dictionary


## Сколько минут читать книгу целиком.
static func total_minutes(kind: String) -> int:
	return maxi(1, int(_def(kind).get("read_minutes", DEFAULT_MINUTES)))


static func read_minutes(kind: String) -> int:
	return int(GameState.get_var_or(VAR_PREFIX + kind, 0))


static func left_minutes(kind: String) -> int:
	return maxi(0, total_minutes(kind) - read_minutes(kind))


## Доля прочитанного: 0.0 … 1.0.
static func progress(kind: String) -> float:
	return clampf(float(read_minutes(kind)) / float(total_minutes(kind)), 0.0, 1.0)


static func is_read(kind: String) -> bool:
	return read_minutes(kind) >= total_minutes(kind)


## Предыдущий том серии ("" — книга первая или вне серии).
static func previous_volume(kind: String) -> String:
	var def: Dictionary = _def(kind)
	var series: String = str(def.get("series", ""))
	var volume: int = int(def.get("volume", 1))
	if series.is_empty() or volume <= 1:
		return ""
	for other: String in Inventory.definitions().keys():
		var o: Dictionary = Inventory.definitions()[other] as Dictionary
		if str(o.get("series", "")) == series and int(o.get("volume", 1)) == volume - 1:
			return other
	return ""


## Можно ли читать: книга не дочитана, предыдущий том прочитан.
static func can_read(kind: String) -> bool:
	if not is_book(kind) or is_read(kind):
		return false
	var before: String = previous_volume(kind)
	return before.is_empty() or is_read(before)


## Книги под рукой (инвентарь и полка), без повторов, в порядке «серия, том».
static func at_hand() -> PackedStringArray:
	var found: PackedStringArray = []
	for container: String in SOURCES:
		for entry: Dictionary in Inventory.list(container):
			var kind: String = str(entry.get("kind", ""))
			if is_book(kind) and not found.has(kind):
				found.append(kind)
	var sorted: Array = Array(found)
	sorted.sort_custom(func(a: String, b: String) -> bool:
		var da: Dictionary = _def(a)
		var db: Dictionary = _def(b)
		if str(da.get("series", "")) != str(db.get("series", "")):
			return str(da.get("series", "")) < str(db.get("series", ""))
		return int(da.get("volume", 1)) < int(db.get("volume", 1)))
	return PackedStringArray(sorted)


## Прочитать `minutes` книги (время двигает вызывающий). Возвращает, сколько засчитано;
## дочитал — событие `book_finished`.
static func read(kind: String, minutes: int) -> int:
	if minutes <= 0 or not can_read(kind):
		return 0
	var counted: int = mini(minutes, left_minutes(kind))
	GameState.set_var(VAR_PREFIX + kind, read_minutes(kind) + counted)
	if is_read(kind):
		EventBus.book_finished.emit(kind)
	return counted


## Статус для игрока: «не прочитано», «прочитано N %», «прочитано»; tone — bad / warn / ok.
static func status(kind: String) -> Dictionary:
	if is_read(kind):
		return {"text": Loc.t("прочитано"), "tone": "ok"}
	if read_minutes(kind) == 0:
		return {"text": Loc.t("не прочитано"), "tone": "bad"}
	return {"text": Loc.t("прочитано %d %%") % int(progress(kind) * 100.0), "tone": "warn"}
