class_name CityOutage
extends RefCounted
## Город без света за меню (docs/tech/city-backdrop.md). Включается погасанием в титрах, держится до новой игры или
## загрузки сейва. Лежит файлом рядом с настройками, а не в сейве: к этому времени игра уже закончена.

## Меняют только тесты, чтобы не трогать файл разработчика.
static var path: String = "user://city_outage"


static func is_on() -> bool:
	return FileAccess.file_exists(path)


static func turn(on: bool) -> void:
	if on:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			push_error("Не записать %s: %s" % [path, error_string(FileAccess.get_open_error())])
	elif is_on():
		DirAccess.remove_absolute(path)
