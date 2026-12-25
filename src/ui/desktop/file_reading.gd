class_name FileReading
extends Node
## Когда игрок дочитал открытый на экране файл: закрыл его, открыл другой, удалил, отключился от узла,
## отошёл от ПК или прошло время чтения. Говорит об этом один раз — `EventBus.file_closed`.

var _node: String = ""
var _path: String = ""
var _left: float = 0.0


func _init() -> void:
	name = "FileReading"


func _ready() -> void:
	EventBus.file_read.connect(_on_read)
	EventBus.file_deleted.connect(func(_n: String, _p: String) -> void: finish())
	EventBus.node_disconnected.connect(func(_n: String) -> void: finish())


func _on_read(node_id: String, path: String) -> void:
	finish()
	_node = node_id
	_path = path
	_left = ReadingPace.seconds_for(str(Filesystem.for_node(node_id).file_data(path).get("text", "")))


func finish() -> void:
	if _path.is_empty():
		return
	var path: String = _path
	_path = ""
	EventBus.file_closed.emit(_node, path)


func _process(delta: float) -> void:
	if _path.is_empty() or Clock.is_paused():
		return
	_left -= delta
	if _left <= 0.0:
		finish()
