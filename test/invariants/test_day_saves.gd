extends "res://test/invariants/story_fixture.gd"
## Автосохранения по дням и готовые начала дней для консоли F1 (`day 3`): глава сама проходит себя, каждое утро
## пишется, и с любого утра она доигрывается до конца.
##
## Готовые начала лежат в `tools/day_saves/`. Сменился ход главы (этапы, флаги, предметы) — собрать заново:
##   DAY_SAVES=1 godot --headless -s addons/gut/gut_cmdln.gd -gtest=res://test/invariants/test_day_saves.gd -gexit

const END: String = "dlg_chapter1_end"
const DAYS: Array = [1, 2, 3, 4, 5]
const SEED: int = 20260404

var week: WeekWalker
## День → сохранение, каким оно было в момент записи.
var written: Dictionary = {}


func before_each() -> void:
	written = {}
	EventBus.game_saved.connect(_on_saved)
	SaveManager.always_on = true
	super()
	Rng.set_seed(SEED)
	week = WeekWalker.new(walker)


func after_each() -> void:
	SaveManager.always_on = false
	EventBus.game_saved.disconnect(_on_saved)
	for save: Dictionary in SaveSystem.list():
		SaveSystem.delete(str(save["slot"]))
	super()


func _on_saved(slot: String) -> void:
	var data: Dictionary = SaveSystem.read(slot)["data"]
	written[int((data["meta"] as Dictionary)["day"])] = {"slot": slot, "data": data}


func _finish_chapter() -> bool:
	# Первый день пишется в конце кадра: не уйти с его первой реплики раньше.
	await get_tree().process_frame
	for i: int in 900:
		if GameEnding.is_running():
			return str(GameState.get_var_or(GameEnding.VAR_ENDING, "")) == END
		if not walker.quest().is_empty():
			walker.step()
		else:
			week.step()
		await _settle()
	return false


func test_every_morning_is_saved_and_three_last_stay() -> void:
	assert_true(await _finish_chapter(), week.moment())
	assert_eq(written.keys(), DAYS)
	for day: int in DAYS.slice(1):
		var meta: Dictionary = (written[day]["data"] as Dictionary)["meta"]
		assert_between(int(meta["minute"]), 5 * 60, 12 * 60, "день %d — утро, а не полночь" % day)
	var left: Array = SaveSystem.list().map(func(s: Dictionary) -> String: return str(s["slot"]))
	left.sort()
	assert_eq(left, ["day_3", "day_4", "day_5"])
	if OS.has_environment("DAY_SAVES"):
		for day: int in DAYS:
			var file := FileAccess.open(LoadGame.DAY_FILES % day, FileAccess.WRITE)
			file.store_string(JSON.stringify(written[day]["data"], "\t"))


## Готовое начало дня: открывается, стоит на своём дне и доигрывается до конца главы.
func test_ready_day_plays_to_the_end(day: int = use_parameters(DAYS)) -> void:
	var got: Dictionary = SaveSystem.read_file(LoadGame.DAY_FILES % day)
	assert_true(bool(got["ok"]), str(got["error"]))
	SaveSystem.apply(got["data"] as Dictionary, "day")
	Clock.stop()
	_open_room()
	assert_eq(GameState.day, day)
	assert_eq(Locations.current(), "loc_room" if day > 1 else "loc_corridor_arrival")
	assert_eq(GameState.get_var_or("hero.name", ""), "Макс" if day > 1 else "")
	assert_true(await _finish_chapter(), "день %d: %s %s" % [day, walker.moment(), week.moment()])
