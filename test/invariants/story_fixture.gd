extends GutTest
## Общая заготовка сквозных тестов сюжета: новая игра, игрок-бот (`StoryWalker`) и сцена комнаты. Сама по
## себе не запускается: в имени нет `test_`.

const DIR: String = "user://test_saves_chaos"
const JOB: String = "side_first_job"
const DAY: int = 24 * 60

var walker: StoryWalker


func before_each() -> void:
	SaveSystem.dir = DIR
	DialogueManager.clear()
	Clock.reset_pauses()
	GameStart.begin()
	Clock.stop()
	NeedsManager.always_on = true
	# Занавес вырубания идёт в реальном времени.
	Engine.time_scale = 50.0
	walker = StoryWalker.new()
	while DialogueManager.current.id == "dlg_intro_short":
		DialogueManager.advance()
	_open_room()


func after_each() -> void:
	if walker.room != null:
		walker.room.free()
	NeedsManager.always_on = false
	Engine.time_scale = 1.0
	PhoneOverlay.close()
	InventoryOverlay.close()
	DialogueManager.clear()
	SaveSystem.delete(SaveSystem.SLOT_MANUAL)
	SaveSystem.dir = SaveSystem.DEFAULT_DIR
	GameState.reset()
	Clock.reset_pauses()


func _open_room() -> void:
	if walker.room != null:
		walker.room.free()
	walker.room = (load(Screens.ROOM) as PackedScene).instantiate()
	add_child(walker.room)


## Вырубился — дождаться, пока проснётся.
func _settle() -> void:
	await get_tree().process_frame
	for i: int in 2000:
		if not NeedsManager.is_pass_out_pending():
			return
		await get_tree().process_frame
	fail_test("герой не проснулся: " + walker.moment())


func _reached(stage: String) -> bool:
	var second: bool = walker.quest() == StoryWalker.DAY_TWO
	if stage == "sleep2":
		return second and walker.stage() == "sleep"
	if stage == "sleep":
		return not second and walker.stage() == "sleep"
	return walker.stage() == stage


## Играть по сюжету до этапа; "" — до начала подработки.
func _play_until(stage: String = "") -> bool:
	for i: int in 700:
		if stage.is_empty() and Quests.active().has(JOB):
			return true
		if not stage.is_empty() and _reached(stage) and not DialogueManager.is_active():
			return true
		walker.step()
		await _settle()
	fail_test("не дойти до «%s»: застрял на %s, играет %s, путь: %s" % [
		stage if not stage.is_empty() else JOB, walker.moment(), walker.playing(), ", ".join(walker.trail.slice(-40))])
	return false


func _check_world(where: String) -> void:
	if GameState.minute < 0 or GameState.minute >= DAY:
		fail_test("%s: минута %d" % [where, GameState.minute])
	if Needs.energy() < 0.0 or Needs.energy() > Needs.energy_max():
		fail_test("%s: энергия %f" % [where, Needs.energy()])
	if GameState.money < 0:
		fail_test("%s: денег %d" % [where, GameState.money])
	if not Locations.all().has(Locations.current()):
		fail_test("%s: локация %s" % [where, Locations.current()])
	if walker.quest().is_empty() and not Quests.active().has(JOB) and not DialogueManager.is_active():
		fail_test("%s: сюжет пропал" % where)
