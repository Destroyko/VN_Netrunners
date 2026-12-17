extends GutTest
## Запись JSON для файлов данных (JsonWriter): целые без «.0», порядок полей, кириллица как есть.


func test_whole_numbers_stay_integers() -> void:
	var text: String = JsonWriter.stringify(JSON.parse_string('{"minutes": 90, "rate": 2.5, "list": [1, 2]}'))
	assert_string_contains(text, '"minutes": 90,')
	assert_string_contains(text, '"rate": 2.5')
	assert_false(text.contains("90.0"))


func test_key_order_and_cyrillic_are_kept() -> void:
	var source: String = '{"id": "x", "text": "Привет, «мир»", "nodes": {"b": {}, "a": []}, "end": true, "none": null}'
	var text: String = JsonWriter.stringify(JSON.parse_string(source))
	assert_lt(text.find('"id"'), text.find('"text"'))
	assert_lt(text.find('"b"'), text.find('"a"'))
	assert_string_contains(text, "Привет, «мир»")
	assert_string_contains(text, '"none": null')
	assert_eq(JSON.parse_string(text), JSON.parse_string(source), "читается обратно тем же")


func test_indent_is_two_spaces() -> void:
	var text: String = JsonWriter.stringify({"a": {"b": 1}})
	assert_eq(text, '{\n  "a": {\n    "b": 1\n  }\n}\n')
