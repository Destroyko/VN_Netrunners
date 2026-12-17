class_name JsonWriter
extends RefCounted
## Запись JSON для файлов данных, которые правит сама игра (режиссёр диалогов): отступ два пробела,
## порядок полей как в словаре, кириллица как есть, целые числа без «.0». Встроенный
## `JSON.stringify` пишет 90 как 90.0 — после записи файл данных менялся бы в каждом числе.


static func stringify(value: Variant, indent: String = "  ") -> String:
	return _write(value, indent, "") + "\n"


static func _write(value: Variant, indent: String, pad: String) -> String:
	match typeof(value):
		TYPE_DICTIONARY:
			var dict: Dictionary = value as Dictionary
			if dict.is_empty():
				return "{}"
			var inner: String = pad + indent
			var parts: PackedStringArray = []
			for key: Variant in dict.keys():
				parts.append("%s%s: %s" % [inner, JSON.stringify(str(key)), _write(dict[key], indent, inner)])
			return "{\n%s\n%s}" % [",\n".join(parts), pad]
		TYPE_ARRAY:
			var list: Array = value as Array
			if list.is_empty():
				return "[]"
			var inner: String = pad + indent
			var parts: PackedStringArray = []
			for item: Variant in list:
				parts.append(inner + _write(item, indent, inner))
			return "[\n%s\n%s]" % [",\n".join(parts), pad]
		TYPE_FLOAT:
			var number: float = value as float
			if is_equal_approx(number, roundf(number)) and absf(number) < 1e15:
				return str(int(roundf(number)))
			return JSON.stringify(number)
		TYPE_NIL:
			return "null"
	return JSON.stringify(value)
