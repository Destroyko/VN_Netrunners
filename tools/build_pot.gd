extends SceneTree
## Собрать шаблон перевода translations/game.pot из кода (src/) и данных (data/).
## Запуск: godot --headless -s tools/build_pot.gd
## Как устроено и что попадает в шаблон — src/core/pot_builder.gd, docs/tech/localization.md.

const OUT: String = "res://translations/game.pot"


func _initialize() -> void:
	var builder: RefCounted = (load("res://src/core/pot_builder.gd") as GDScript).new() as RefCounted
	for path: String in _files("res://src", ".gd"):
		builder.call("add_code", path, FileAccess.get_file_as_string(path))
	for path: String in _files("res://data", ".json"):
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(path)) == OK:
			builder.call("add_data", path, json.data)
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(str(builder.call("render")))
	file.close()
	print("Шаблон перевода: %s, строк: %d" % [OUT, (builder.get("entries") as Dictionary).size()])
	quit(0)


func _files(root: String, ext: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for name: String in DirAccess.get_files_at(root):
		if name.ends_with(ext):
			found.append(root.path_join(name))
	for dir: String in DirAccess.get_directories_at(root):
		found.append_array(_files(root.path_join(dir), ext))
	found.sort()
	return found
