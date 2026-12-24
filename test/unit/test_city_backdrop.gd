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


func test_failing_district_blinks_and_stays_dark() -> void:
	var power := CityPower.new(["home"])
	power.set_lit("home", false)
	var seen: Array[float] = []
	for i: int in 25:
		power.advance(0.05)
		seen.append(power.brightness("home"))
	var dips: int = 0
	for i: int in range(1, seen.size() - 1):
		if seen[i] < seen[i - 1] and seen[i] < 0.5 and seen[i + 1] > seen[i]:
			dips += 1
	assert_between(dips, 1, 2, "моргнул, но не мельтешит")
	assert_eq(seen.back(), 0.0)
	power.set_lit("home", true)
	power.advance(0.2)
	assert_almost_eq(power.brightness("home"), 0.125, 0.001, "загорается плавно")


func test_lane_pieces_of_one_road_share_the_path() -> void:
	var first: Dictionary = {"points": [[0, 0], [100, 0]], "width": 4, "district": 1}
	var second: Dictionary = {"points": [[100, 0], [150, 0]], "width": 4, "district": 2}
	var other: Dictionary = {"points": [[0, 50], [10, 50]], "width": 4, "district": 2}
	var arrays: Array = CityLanes.build([first, second, other]).surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	assert_eq(uvs[6].x, 100.0, "машина переезжает в соседний квартал, а не исчезает")
	assert_eq(uvs[12].x, 0.0, "другая дорога — свой счёт")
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
