class_name CityBackdrop
extends Control
## Живой фон с городом: планы едут вбок с разной скоростью, горят огни, кварталы можно гасить по одному.
## Наборов слоёв два: закат для меню и ночь для финала, выбирает `create()`. Картинки и числа — `scene.json` и файлы рядом с ним (docs/art/city-scene.md).
##
## Видеокарту бережём так: город рисуется в свой буфер не выше 1080 точек и не чаще 30 раз в секунду, на экран
## идёт готовая картинка. Анимация выключена — буфер рисуется один раз. Свой буфер нужен и для плавности:
## в проекте 2D прилипает к целым точкам, и медленная прокатка на экране дёргалась бы.

## Квартал погас полностью.
signal district_went_dark(id: String)

const FOLDER_MENU: String = "res://assets/backgrounds/city/dusk/"
const FOLDER_NIGHT: String = "res://assets/backgrounds/city/night/"
## Пути машин общие для обоих наборов: камера у них одна. План — ключ, внутри куски дорог.
const LANES: String = "res://assets/backgrounds/city/lanes.json"
const MAX_HEIGHT: float = 1080.0
const FRAME_SECONDS: float = 1.0 / 30.0
## Билборд: сколько висит картинка и сколько длится переход, секунды.
const AD_SECONDS: float = 14.0
const AD_FADE: float = 1.2
const MAX_LEVELS: int = 16
## Город без света: дымка под луной и сколько машин остаётся на дорогах.
const MOON_HAZE := Color(0.06, 0.075, 0.13)
const MOON_TRAFFIC: float = 0.3
## Обработка кадра (city_finish.gdshader). Закат сам по себе бледнее ночи, поэтому контраст и цвет ему подняты.
const FINISH: Dictionary = {"soft": 0.8, "grain": 0.006}
const FINISH_DUSK: Dictionary = {"black": 0.04, "contrast": 0.3, "saturation": 1.15}
const FINISH_NIGHT: Dictionary = {"black": 0.0, "contrast": 0.0, "saturation": 1.0}

## Картинки держим между экранами меню: иначе каждый «Назад» из настроек грузил бы их заново.
static var _textures: Dictionary[String, Texture2D] = {}
## Время общее для всех экранов меню: прокатка продолжается с того же места.
static var _clock: float = 0.0

var folder: String = FOLDER_MENU
var animated: bool = true:
	set(value):
		animated = value
		_since_frame = FRAME_SECONDS
		if _viewport != null:
			_render()

## Света нет с самого начала: город виден под луной. Ставится до добавления в сцену, нужен ночной набор.
var moonlit: bool = false

var _power := CityPower.new()
var _districts: PackedStringArray = []
var _size := Vector2(2560, 1080)
var _viewport: SubViewport
var _world: Node2D
var _planes: Array[Dictionary] = []
var _screens: Array[Dictionary] = []
var _materials: Array[ShaderMaterial] = []
var _finish: ShaderMaterial
var _since_frame: float = 0.0
## Цвет дымки и какая доля её света — от города: ночью дымка гаснет вместе с ним.
var _haze_color := Color(0.47, 0.33, 0.42)
var _haze_from_city: float = 0.0


## Фон с нужным набором слоёв. Набор выбирается до добавления в сцену: планы собираются один раз.
static func create(from: String = FOLDER_MENU, under_moon: bool = false) -> CityBackdrop:
	var city := CityBackdrop.new()
	city.folder = from
	city.moonlit = under_moon
	return city


## Набор лежит на месте и его можно показать.
static func has_set(from: String) -> bool:
	return FileAccess.file_exists(from.path_join("scene.json"))


## Начать грузить картинки заранее, в фоне (экран загрузки игры).
static func request(from: String = FOLDER_MENU) -> void:
	for path: String in _files(from):
		if not _textures.has(path):
			ResourceLoader.load_threaded_request(path)


## Игра началась — картинки меню больше не нужны.
static func release() -> void:
	_textures.clear()


static func _files(from: String) -> PackedStringArray:
	var found: PackedStringArray = []
	if not DirAccess.dir_exists_absolute(from):
		return found
	for file: String in ResourceLoader.list_directory(from):
		if file.ends_with(".png"):
			found.append(from.path_join(file))
	return found


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.disable_3d = true
	_viewport.snap_2d_transforms_to_pixel = false
	_viewport.snap_2d_vertices_to_pixel = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_world = Node2D.new()
	_viewport.add_child(_world)
	_build()
	var picture := TextureRect.new()
	picture.name = "Picture"
	# Картинок нет — остаётся ровный цвет меню.
	picture.visible = not _planes.is_empty()
	picture.texture = _viewport.get_texture()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_finish = ShaderMaterial.new()
	_finish.shader = load("res://src/ui/city/city_finish.gdshader") as Shader
	set_finish(FINISH)
	set_finish(FINISH_DUSK if folder == FOLDER_MENU else FINISH_NIGHT)
	picture.material = _finish
	add_child(picture)
	resized.connect(_fit)
	_fit()


func _process(delta: float) -> void:
	if not animated:
		return
	_since_frame += delta
	if _since_frame < FRAME_SECONDS:
		return
	# Долгий кадр (окно двигали, грузилась сцена) не должен перескакивать через кусок пролёта.
	var step: float = minf(_since_frame, 0.25)
	_since_frame = 0.0
	_clock += step
	_advance_power(step)
	_render()


## Поменять обработку кадра: ключи — параметры city_finish.gdshader.
func set_finish(values: Dictionary) -> void:
	for key: String in values:
		_finish.set_shader_parameter(key, values[key])


func districts() -> PackedStringArray:
	return _districts


func district_level(id: String) -> float:
	return _power.level(id)


## Погасить или зажечь один квартал.
func set_district_lit(id: String, lit: bool) -> void:
	_power.set_lit(id, lit)
	_settle_if_still()


## Погасить кварталы по одному, пока камера едет дальше. Пустой порядок — все по списку сцены. Вложенный список
## гаснет разом: `["slopes", ["bridge_left", "embankment"]]`, число — добавка к паузе. `first_dark` — см. CityPower.
func black_out(order: Array = [], pause: float = 3.0, first_dark: float = -1.0) -> void:
	_power.black_out_in_turn(Array(_districts) if order.is_empty() else order, pause, first_dark)
	_settle_if_still()


func restore_lights() -> void:
	_power.restore()
	_settle_if_still()


## Поставить пролёт на нужную секунду: съёмка и начало финала с выбранного места.
func seek(seconds: float) -> void:
	_clock = seconds
	_render()


## Без анимации ждать нечего: свет сразу приходит к итогу.
func _settle_if_still() -> void:
	if animated:
		return
	while _power.is_busy():
		_advance_power(CityPower.FADE_SECONDS)
	_render()


func _advance_power(delta: float) -> void:
	for id: String in _power.advance(delta):
		district_went_dark.emit(id)


func _build() -> void:
	# Папки может не быть: картинки черновые и в репозиторий ещё не положены.
	if not has_set(folder):
		return
	var about: Variant = DataLoader.load_json(folder.path_join("scene.json"))
	if not about is Dictionary:
		return
	var scene: Dictionary = about
	_size = Vector2(float(scene["size"][0]), float(scene["size"][1]))
	_districts = PackedStringArray(scene.get("districts", []) as Array)
	_power = CityPower.new(_districts)
	var image_scale: float = float(scene.get("scale", 1.0))
	_haze_color = Color(str(scene.get("haze_color", _haze_color.to_html(false))))
	_haze_from_city = float(scene.get("haze_from_city", 0.0))
	if moonlit:
		_haze_color = MOON_HAZE
		_haze_from_city = 0.0
		for id: String in _districts:
			_power.set_lit(id, false)
		while _power.is_busy():
			_advance_power(CityPower.FADE_SECONDS)
	var lanes: Dictionary = DataLoader.load_json(LANES) as Dictionary if FileAccess.file_exists(LANES) else {}
	for data: Dictionary in scene.get("layers", []) as Array:
		_add_plane(data, image_scale, lanes.get(str(data["id"]), []) as Array)


func _add_plane(data: Dictionary, image_scale: float, roads: Array) -> void:
	var id: String = str(data["id"])
	var base: Texture2D = _texture(id + "_base.png")
	if base == null:
		push_error("Город: нет картинки плана «%s»" % id)
		return
	var plane_size: Vector2 = base.get_size() / image_scale
	var node := Node2D.new()
	node.name = id
	node.position.y = float(data.get("y", 0.0))
	_world.add_child(node)
	var shift: Texture2D = _texture(id + "_shift.png")
	var parts: Array[ShaderMaterial] = []

	var picture := Sprite2D.new()
	picture.texture = base
	picture.centered = false
	picture.scale = Vector2.ONE / image_scale
	var paint: ShaderMaterial = _material("city_layer", shift, plane_size, parts)
	var light: Texture2D = _texture(id + "_light.png")
	var ids: Texture2D = _texture(id + "_id.png")
	paint.set_shader_parameter("has_light", light != null)
	paint.set_shader_parameter("has_id", ids != null)
	paint.set_shader_parameter("light_map", light)
	paint.set_shader_parameter("twinkle", float(data.get("twinkle", 1.0)))
	paint.set_shader_parameter("id_map", ids)
	paint.set_shader_parameter("moonlit", moonlit)
	paint.set_shader_parameter("is_sky", id == "sky")
	picture.material = paint
	node.add_child(picture)

	var lanes: ArrayMesh = CityLanes.build(roads)
	if lanes != null:
		var cars := MeshInstance2D.new()
		cars.name = "Cars"
		cars.mesh = lanes
		var lamps: ShaderMaterial = _material("city_cars", shift, plane_size, parts)
		lamps.set_shader_parameter("traffic", MOON_TRAFFIC if moonlit else 1.0)
		cars.material = lamps
		node.add_child(cars)
	for board: Dictionary in data.get("screens", []) as Array:
		_add_screen(node, board, shift, plane_size, parts)
	_planes.append({"node": node, "width": plane_size.x, "travel": float(data.get("travel", 0.0)), "parts": parts})
	var haze: float = float(data.get("haze", 0.0))
	if haze > 0.0:
		_add_haze(haze)


func _material(shader: String, shift: Texture2D, plane_size: Vector2, parts: Array[ShaderMaterial]) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = load("res://src/ui/city/%s.gdshader" % shader) as Shader
	paint.set_shader_parameter("has_shift", shift != null)
	paint.set_shader_parameter("shift_map", shift)
	paint.set_shader_parameter("layer_size", plane_size)
	parts.append(paint)
	_materials.append(paint)
	return paint


func _add_screen(node: Node2D, board: Dictionary, shift: Texture2D, plane_size: Vector2, parts: Array[ShaderMaterial]) -> void:
	var images: Array[Texture2D] = []
	for file: String in board.get("images", []) as Array:
		var image: Texture2D = _texture(file)
		if image != null:
			images.append(image)
	if images.is_empty():
		return
	var quad := Polygon2D.new()
	quad.polygon = CityLanes.to_points(board["quad"] as Array)
	var size_px: Vector2 = images[0].get_size()
	quad.uv = PackedVector2Array([Vector2.ZERO, Vector2(size_px.x, 0), size_px, Vector2(0, size_px.y)])
	quad.texture = images[0]
	quad.material = _material("city_screen", shift, plane_size, parts)
	node.add_child(quad)
	# Билборды меняют картинку вразнобой.
	_screens.append({"node": quad, "images": images, "district": int(board.get("district", 0)),
		"phase": _screens.size() * AD_SECONDS * 0.37})


func _add_haze(amount: float) -> void:
	var veil := ColorRect.new()
	veil.size = _size
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = load("res://src/ui/city/city_haze.gdshader") as Shader
	paint.set_shader_parameter("noise", _haze_noise())
	paint.set_shader_parameter("amount", amount)
	paint.set_shader_parameter("tint", _haze_color)
	paint.set_shader_parameter("from_city", _haze_from_city)
	veil.material = paint
	_materials.append(paint)
	_world.add_child(veil)


func _haze_noise() -> Texture2D:
	if not _textures.has("haze"):
		var noise := FastNoiseLite.new()
		noise.seed = 7
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		_textures["haze"] = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	return _textures["haze"]


func _texture(file: String) -> Texture2D:
	var path: String = folder.path_join(file)
	if not _textures.has(path):
		if not ResourceLoader.exists(path):
			return null
		var waiting: bool = ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		_textures[path] = (ResourceLoader.load_threaded_get(path) if waiting else load(path)) as Texture2D
	return _textures[path]


func _fit() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	var pixels: float = size.y * get_window().content_scale_factor
	var height: float = minf(pixels, MAX_HEIGHT)
	_viewport.size = Vector2i(roundi(height * size.x / size.y), roundi(height))
	_render()


## Расставить планы и огни по текущему времени и один раз перерисовать буфер.
func _render() -> void:
	# Экран шире самих картинок (32:9) — увеличиваем, лишь бы не было пустых краёв.
	var zoom: float = maxf(_viewport.size.y / _size.y, _viewport.size.x / _size.x)
	var view: Vector2 = Vector2(_viewport.size) / zoom
	_world.scale = Vector2.ONE * zoom
	_world.position.y = _viewport.size.y - _size.y * zoom
	var side: float = 0.5 - CityPan.at(_clock)
	for plane: Dictionary in _planes:
		var offset: float = side * float(plane["travel"])
		(plane["node"] as Node2D).position.x = (view.x - float(plane["width"])) * 0.5 + offset
		for paint: ShaderMaterial in plane["parts"] as Array[ShaderMaterial]:
			paint.set_shader_parameter("offset", offset)
	var levels := PackedFloat32Array()
	levels.resize(MAX_LEVELS)
	levels.fill(_rest_level())
	for i: int in mini(_districts.size(), MAX_LEVELS - 1):
		levels[i + 1] = _power.brightness(_districts[i])
	for paint: ShaderMaterial in _materials:
		paint.set_shader_parameter("clock", _clock)
		paint.set_shader_parameter("levels", levels)
	_finish.set_shader_parameter("clock", _clock)
	for board: Dictionary in _screens:
		_update_screen(board, levels)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Город вне кварталов темнеет вместе с ними: гаснет последний квартал — гаснет всё.
func _rest_level() -> float:
	if _districts.is_empty():
		return 1.0
	var total: float = 0.0
	for id: String in _districts:
		total += _power.brightness(id)
	return total / _districts.size()


func _update_screen(board: Dictionary, levels: PackedFloat32Array) -> void:
	var images: Array[Texture2D] = board["images"]
	var time: float = _clock + float(board["phase"])
	var index: int = floori(time / AD_SECONDS)
	var left: float = AD_SECONDS - fposmod(time, AD_SECONDS)
	var quad: Polygon2D = board["node"]
	var paint: ShaderMaterial = quad.material as ShaderMaterial
	quad.texture = images[index % images.size()]
	paint.set_shader_parameter("next_image", images[(index + 1) % images.size()])
	paint.set_shader_parameter("blend", clampf(1.0 - left / AD_FADE, 0.0, 1.0))
	paint.set_shader_parameter("level", levels[clampi(int(board["district"]), 0, MAX_LEVELS - 1)])
