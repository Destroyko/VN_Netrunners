class_name ReadingPace
extends RefCounted
## Сколько реальных секунд игрок читает текст (balance.json, `reading`): до этого срока мысль героя
## письмо или файл не закрывает.


static func seconds_for(text: String) -> float:
	var cfg: Dictionary = DataLoader.balance().get("reading", {}) as Dictionary
	return maxf(float(cfg.get("least_seconds", 5.0)), by_length(text))


## Только по длине, без нижней границы: для коротких надписей.
static func by_length(text: String) -> float:
	var cfg: Dictionary = DataLoader.balance().get("reading", {}) as Dictionary
	return text.length() / maxf(1.0, float(cfg.get("chars_per_second", 16.0)))
