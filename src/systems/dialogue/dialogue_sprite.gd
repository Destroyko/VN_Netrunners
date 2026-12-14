class_name DialogueSprite
extends RefCounted
## Какой файл спрайта показать в окне диалога (docs/tech/dialogue-format.md, «Персонажи»).
## Чистая логика: проверка «есть ли файл» передаётся снаружи, чтобы тестировать без картинок.
##
## Имя — `chr_<портрет>_<наряд>_<поза>_<эмоция>.png`. Не у каждого наряда есть все позы (в уличном
## не скрестить руки), поэтому поиск отступает: своя поза → спокойная поза; своя эмоция → нейтральная.
## Ничего не нашлось — "" (окно покажет плашку).

const DIR: String = "res://assets/portraits"
const DEFAULT_OUTFIT: String = "home"


static func path(portrait: String, outfit: String, pose: String, emotion: String, exists: Callable) -> String:
	if portrait.is_empty():
		return ""
	var wear: String = outfit if not outfit.is_empty() else DEFAULT_OUTFIT
	for p: String in _unique([pose, DialogueRun.DEFAULT_POSE]):
		for e: String in _unique([emotion, DialogueRun.DEFAULT_EMOTION]):
			var candidate: String = "%s/chr_%s_%s_%s_%s.png" % [DIR, portrait, wear, p, e]
			if bool(exists.call(candidate)):
				return candidate
	return ""


## Тон времени суток на спрайте — вполсилы (art/characters-in-scenes.md): цвет фазы, смешанный
## с белым на долю `strength`. Фазы без тона — белый (спрайт как есть).
static func tone(phase: String, balance: Dictionary) -> Color:
	var cfg: Dictionary = balance.get("dialogue_sprite_tone", {}) as Dictionary
	var rgb: Array = cfg.get(phase, []) as Array
	if rgb.size() < 3:
		return Color.WHITE
	return Color.WHITE.lerp(Color(float(rgb[0]), float(rgb[1]), float(rgb[2])), float(cfg.get("strength", 0.5)))


static func _unique(list: Array) -> Array:
	var out: Array = []
	for item: Variant in list:
		if not str(item).is_empty() and not out.has(str(item)):
			out.append(str(item))
	return out
