extends GutTest
## Длинное тире не возвращается в тексты для игрока (docs/story/voice.md).

var _check := DashCheck.new()


func test_data_strings_and_service_fields() -> void:
	var data: Dictionary = {"_note": "заметка — можно", "nodes": [{"text": "так — нельзя"}, {"text": "так - можно"}]}
	assert_eq(_check.in_data("x.json", data).size(), 1)
	assert_eq(_check.in_data("x.json", "1912–1961").size(), 1, "среднее тире тоже")


func test_code_literals_only() -> void:
	var source: String = "\n".join([
		"# комментарий — \"можно\"",
		"push_error(\"разработчику — можно\")",
		"var a: String = \"ok\"  # хвост — \"можно\"",
		"label.text = \"%s — %s\" % [a, b]",
	])
	var found: PackedStringArray = _check.in_code("res://src/ui/x.gd", source)
	assert_eq(found.size(), 1)
	assert_string_contains(found[0], "x.gd:4")
	assert_eq(_check.in_code("res://src/debug/x.gd", source).size(), 0, "консоль F1 игрок не видит")


func test_project_is_clean() -> void:
	assert_eq(_check.scan_project(), PackedStringArray())
