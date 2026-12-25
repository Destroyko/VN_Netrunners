extends Node
## Картинка к сохранению: сцена без меню, значков и окна реплики. Складывается из тех же картинок, что на
## экране (фон, экран ПК на мониторе, собеседник), поэтому ничего не мигает и годится и утром, и при выходе.
## Сама слушает `game_saved`; лежит рядом с сейвом (`SaveSystem.picture_path`). Нет её — сейв всё равно цел.

const SIZE := Vector2i(640, 360)
const QUALITY: float = 0.9
## Экран ПК шире монитора на фоне: на маленькой картинке запас нужен больше, чем в комнате (`ScreenQuad.EDGE_SHARE`).
const EDGE: float = 2.0

## Без экрана (тесты) картинки не нужны: сохранений там тысячи.
var enabled: bool = DisplayServer.get_name() != "headless"


func _ready() -> void:
	EventBus.game_saved.connect(_on_saved)


func _on_saved(slot: String) -> void:
	if not enabled:
		return
	var image: Image = take()
	image.convert(Image.FORMAT_RGB8)
	var error: int = image.save_jpg(SaveSystem.picture_path(slot), QUALITY)
	if error != OK:
		push_warning("Картинка сохранения %s не записана (%d)" % [slot, error])


## Картинка сейва; нет или битая — фон места, где он сделан.
func read(slot: String, meta: Dictionary) -> Image:
	var path: String = SaveSystem.picture_path(slot)
	if FileAccess.file_exists(path):
		var image := Image.new()
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		# Начало файла JPEG: без проверки движок пишет ошибку на каждую битую картинку.
		if bytes.size() > 3 and bytes[0] == 0xFF and bytes[1] == 0xD8 and image.load_jpg_from_buffer(bytes) == OK:
			return image
	return _cover(Locations.empty_background(str(meta.get("location", "")), int(meta.get("minute", 0))))


## Что сейчас на экране.
func take() -> Image:
	var talk: bool = DialogueManager.is_active()
	var backdrop: String = DialogueOverlay.backdrop_path() if talk else ""
	var image: Image
	if backdrop.is_empty():
		image = _place()
	else:
		image = _cover(backdrop)
	if talk:
		_add_sprite(image, DialogueOverlay.sprite_for_save())
	return image


func _place() -> Image:
	var screen: PcScreen = null
	if PcPower.is_on() and Desktop.kept() != null:
		screen = Desktop.kept().get_viewport() as PcScreen
	var quad: PackedVector2Array = _monitor_quad() if screen != null and screen.live else PackedVector2Array()
	# Включённый монитор на фоне — белое пятно под живой экран: взять экран неоткуда — берём кадр с выключенным.
	var image: Image = _cover(Locations.background_image(Locations.current(), GameState.minute, quad.size() == 4, _talking()))
	if quad.size() == 4:
		_add_monitor(image, _pixels(screen.get_texture()), quad)
	return image


func _talking() -> String:
	var run: DialogueRun = DialogueManager.current
	if run == null or run.is_call():
		return ""
	return run.stage if not run.stage.is_empty() else run.coming_on_stage()


func _monitor_quad() -> PackedVector2Array:
	var quad := PackedVector2Array()
	for object: Dictionary in Locations.objects(Locations.current()):
		if object.has("screen"):
			for corner: Array in object["screen"] as Array:
				quad.append(Vector2(float(corner[0]), float(corner[1])) * Vector2(SIZE))
			break
	return quad


## Картинка `path` на весь кадр, лишнее обрезано по краям; нет её — тёмный кадр.
func _cover(path: String) -> Image:
	var frame: Image = Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	frame.fill(DialogueSkin.color("background"))
	var art: Image = _pixels(load(path) as Texture2D) if not path.is_empty() and ResourceLoader.exists(path) else null
	if art == null:
		return frame
	var ratio: float = maxf(float(SIZE.x) / art.get_width(), float(SIZE.y) / art.get_height())
	art.resize(maxi(SIZE.x, roundi(art.get_width() * ratio)), maxi(SIZE.y, roundi(art.get_height() * ratio)), Image.INTERPOLATE_LANCZOS)
	frame.blit_rect(art, Rect2i((art.get_size() - SIZE) / 2, SIZE), Vector2i.ZERO)
	return frame


func _pixels(texture: Texture2D) -> Image:
	var image: Image = texture.get_image() if texture != null else null
	if image == null or image.is_empty():
		return null
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	return image


func _add_monitor(image: Image, screen: Image, quad: PackedVector2Array) -> void:
	if screen == null:
		return
	var grown: PackedVector2Array = ScreenQuad.over_edge(quad, SIZE.y * EDGE)
	var box := Rect2(grown[0], Vector2.ZERO)
	for corner: Vector2 in grown:
		box = box.expand(corner)
	var small := Vector2i(box.size.ceil())
	screen.resize(maxi(1, small.x), maxi(1, small.y), Image.INTERPOLATE_LANCZOS)
	var back: Basis = ScreenQuad.square_to_quad(grown).inverse()
	for y: int in range(maxi(0, floori(box.position.y)), mini(SIZE.y, ceili(box.end.y))):
		for x: int in range(maxi(0, floori(box.position.x)), mini(SIZE.x, ceili(box.end.x))):
			var uv: Vector2 = ScreenQuad.apply(back, Vector2(x + 0.5, y + 0.5))
			if uv.x >= 0.0 and uv.y >= 0.0 and uv.x < 1.0 and uv.y < 1.0:
				image.set_pixel(x, y, Color(screen.get_pixel(int(uv.x * screen.get_width()), int(uv.y * screen.get_height())), 1.0))


## `sprite`: {texture, rect — доли экрана, tone}; пусто — собеседника нет.
func _add_sprite(image: Image, sprite: Dictionary) -> void:
	var art: Image = _pixels(sprite.get("texture") as Texture2D)
	if art == null:
		return
	var rect: Rect2 = sprite["rect"] as Rect2
	var wide := Vector2i((rect.size * Vector2(SIZE)).round())
	art.resize(maxi(1, wide.x), maxi(1, wide.y), Image.INTERPOLATE_LANCZOS)
	_tint(art, sprite["tone"] as Color)
	image.blend_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), Vector2i((rect.position * Vector2(SIZE)).round()))


func _tint(art: Image, tone: Color) -> void:
	if tone == Color.WHITE:
		return
	var data: PackedByteArray = art.get_data()
	for at: int in range(0, data.size(), 4):
		data[at] = int(data[at] * tone.r)
		data[at + 1] = int(data[at + 1] * tone.g)
		data[at + 2] = int(data[at + 2] * tone.b)
	art.set_data(art.get_width(), art.get_height(), false, Image.FORMAT_RGBA8, data)
