extends GutTest
## Живой фон города: ход камеры, свет кварталов, полосы дорог (src/ui/city/).


func test_pan_goes_there_and_back_without_jumps() -> void:
	var leg: float = CityPan.PASS_SECONDS + CityPan.REST_SECONDS
	assert_almost_eq(CityPan.at(0.0), 0.0, 0.0001)
	assert_almost_eq(CityPan.at(CityPan.PASS_SECONDS), 1.0, 0.0001)
	assert_almost_eq(CityPan.at(leg), 1.0, 0.0001, "постояла и поехала обратно")
	assert_almost_eq(CityPan.at(leg * 2.0), 0.0, 0.0001, "круг замкнут")
	var biggest: float = 0.0
	var before: float = CityPan.at(0.0)
	for i: int in range(1, roundi(leg * 20.0)):
		var now: float = CityPan.at(i * 0.1)
		biggest = maxf(biggest, absf(now - before))
		before = now
	assert_lt(biggest, 0.1 / CityPan.PASS_SECONDS * 1.25, "без рывков")


func test_pan_starts_and_stops_softly() -> void:
	var start: float = CityPan.ease_pass(0.01)
	var middle: float = CityPan.ease_pass(0.51) - CityPan.ease_pass(0.50)
	assert_lt(start, middle * 0.1)
	assert_almost_eq(1.0 - CityPan.ease_pass(0.99), start, 0.0001, "торможение как разгон")


func test_districts_go_dark_in_turn() -> void:
	var power := CityPower.new(["home", "center", "trade"])
	power.black_out_in_turn(["center", "home"], 3.0)
	var dark: PackedStringArray = []
	for i: int in 20:
		dark.append_array(power.advance(0.1))
	assert_eq(dark, PackedStringArray(["center"]), "погас первый")
	assert_eq(power.level("home"), 1.0, "второй ещё горит")
	for i: int in 40:
		dark.append_array(power.advance(0.1))
	assert_eq(dark, PackedStringArray(["center", "home"]))
	assert_eq(power.level("trade"), 1.0, "не в списке — горит")
	assert_false(power.is_busy())
	power.restore()
	for i: int in 20:
		power.advance(0.1)
	assert_eq(power.level("center"), 1.0)


func test_group_goes_dark_together() -> void:
	var power := CityPower.new(["bridge", "bank", "center"])
	power.black_out_in_turn([["bridge", "bank"], "center"], 3.0)
	for i: int in 15:
		power.advance(0.1)
	assert_eq(power.level("bridge"), 0.0)
	assert_eq(power.level("bank"), 0.0)
	assert_eq(power.level("center"), 1.0)


func test_number_in_the_order_makes_the_pause_longer() -> void:
	var power := CityPower.new(["bank", "center"])
	power.black_out_in_turn(["bank", 2.0, "center"], 3.0)
	for i: int in 48:
		power.advance(0.1)
	assert_eq(power.level("center"), 1.0, "ждёт 3 + 2 секунды")
	for i: int in 15:
		power.advance(0.1)
	assert_eq(power.level("center"), 0.0)


func test_city_without_power_is_dark_from_the_start() -> void:
	if not CityBackdrop.has_set(CityBackdrop.FOLDER_NIGHT):
		pass_test("ночных слоёв нет")
		return
	var city := CityBackdrop.create(CityBackdrop.FOLDER_NIGHT, true)
	add_child_autofree(city)
	for id: String in city.districts():
		assert_eq(city.district_level(id), 0.0, id)


func test_only_dusk_gets_more_contrast() -> void:
	for folder: String in [CityBackdrop.FOLDER_MENU, CityBackdrop.FOLDER_NIGHT]:
		var city := CityBackdrop.create(folder)
		add_child_autofree(city)
		var paint: ShaderMaterial = (city.get_node("Picture") as TextureRect).material
		assert_gt(float(paint.get_shader_parameter("grain")), 0.0, folder)
		assert_eq(float(paint.get_shader_parameter("contrast")) > 0.0, folder == CityBackdrop.FOLDER_MENU, folder)


func test_darkness_can_be_timed_to_the_music() -> void:
	var ids: PackedStringArray = ["a", "b", "c", "d", "e"]
	var power := CityPower.new(ids)
	power.black_out_in_turn(Array(ids), 2.0, 2.5)
	var dark: Dictionary[String, float] = {}
	for i: int in range(1, 1200):
		power.advance(0.01)
		for id: String in ids:
			if power.brightness(id) <= 0.001 and not dark.has(id):
				dark[id] = i * 0.01
	for i: int in ids.size():
		assert_almost_eq(dark[ids[i]], 2.5 + 2.0 * i, 0.04, "темно в срок: " + ids[i])


func test_districts_fail_in_different_ways() -> void:
	var ids: PackedStringArray = ["a", "b", "c", "d", "e"]
	var power := CityPower.new(ids)
	power.black_out_in_turn([Array(ids)], 0.0)
	var seen: Dictionary[String, Array] = {}
	for i: int in 45:
		power.advance(0.05)
		for id: String in ids:
			seen.get_or_add(id, []).append(snappedf(power.brightness(id), 0.01))
	var blinks: Array[int] = []
	for id: String in ids:
		var line: Array = seen[id]
		var dips: int = 0
		for i: int in range(1, line.size()):
			# Вернулся после провала — моргнул.
			if line[i] > line[i - 1] and (i < 2 or line[i - 1] <= line[i - 2]):
				dips += 1
		blinks.append(dips)
		assert_eq(line.back(), 0.0, "погас: " + id)
	assert_eq(blinks, [1, 0, 2, 0, 2] as Array[int], "где-то сразу, где-то один раз, где-то два")
	power.set_lit("a", true)
	power.advance(0.2)
	assert_almost_eq(power.brightness("a"), 0.125, 0.001, "загорается плавно")


func test_lane_pieces_of_one_road_share_the_path() -> void:
	var before: Dictionary = {"road": 3, "busy": true, "points": [[0, 0, 0, 4, 1], [100, 0, 50, 4, 1]]}
	var after: Dictionary = {"road": 3, "busy": true, "points": [[140, 0, 70, 4, -1], [150, 0, 75, 4, -1]]}
	var arrays: Array = CityLanes.build([before, after]).surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	assert_eq(uvs[6].x, 70.0, "за домом счёт метров не сбился")
	assert_eq(colors[0].b, colors[6].b, "та же дорога")
	assert_gt(colors[0].r, 0.9, "едет к нам")
	assert_lt(colors[6].r, 0.1, "едет от нас")
	assert_null(CityLanes.build([]))


func test_menu_set_builds_and_blacks_out_when_still() -> void:
	_check_set(CityBackdrop.FOLDER_MENU)


func test_night_set_builds_and_blacks_out_when_still() -> void:
	_check_set(CityBackdrop.FOLDER_NIGHT)


func _check_set(folder: String) -> void:
	if not CityBackdrop.has_set(folder):
		pending("слоёв ещё нет: " + folder)
		return
	var city: CityBackdrop = CityBackdrop.create(folder)
	city.animated = false
	add_child_autofree(city)
	assert_between(city.districts().size(), 3, CityBackdrop.MAX_LEVELS - 1)
	var first: String = city.districts()[0]
	watch_signals(city)
	city.black_out([first, "center"], 3.0)
	assert_eq(city.district_level(first), 0.0, "без анимации свет меняется сразу")
	assert_eq(city.district_level(city.districts()[2]), 1.0)
	assert_signal_emit_count(city, "district_went_dark", 2)
	city.restore_lights()
	assert_eq(city.district_level(first), 1.0)


func test_menu_stays_plain_without_pictures() -> void:
	var city: CityBackdrop = CityBackdrop.create("res://assets/backgrounds/city/no_such_set/")
	CityBackdrop.request(city.folder)
	add_child_autofree(city)
	await wait_process_frames(3)
	assert_eq(city.districts().size(), 0)
	assert_false((city.get_node("Picture") as Control).visible, "виден ровный цвет меню")
	city.black_out()
	city.restore_lights()
