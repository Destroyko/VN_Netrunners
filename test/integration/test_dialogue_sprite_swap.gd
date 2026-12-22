extends GutTest
## Плавная смена спрайта (docs/tech/dialogue-format.md, «Спрайт меняется плавно»).

const RECT: Rect2 = Rect2(Vector2(800, 40), Vector2(300, 680))
var swap: DialogueSpriteSwap
var a: Texture2D
var b: Texture2D


func before_each() -> void:
	swap = DialogueSpriteSwap.new()
	add_child_autofree(swap)
	a = _texture(Color.RED)
	b = _texture(Color.BLUE)


func _texture(color: Color) -> Texture2D:
	var image: Image = Image.create(4, 8, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func test_first_appearance_slides_in_from_the_side() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	assert_true(swap.is_changing())
	assert_gt(swap.current.position.x, RECT.position.x, "начинает правее места")
	assert_almost_eq(swap.current.self_modulate.a, 0.0, 0.01)
	await wait_seconds(DialogueSpriteSwap.SLIDE_SECONDS * 2.0 + 0.2)
	assert_false(swap.is_changing())
	assert_eq(swap.current.position, RECT.position)
	assert_almost_eq(swap.current.self_modulate.a, 1.0, 0.01)


func test_pose_change_crossfades_old_frame() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	swap.finish()
	swap.change("roommate", b, Color.WHITE, RECT)
	assert_true(swap.ghost.visible, "старый кадр ещё виден")
	assert_eq(swap.ghost.texture, a)
	assert_eq(swap.current.texture, b)
	assert_eq(swap.current.position, RECT.position, "смена позы — на месте, без выезда")
	await wait_seconds(DialogueSpriteSwap.SWAP_SECONDS * 2.0 + 0.2)
	assert_false(swap.ghost.visible)
	assert_almost_eq(swap.current.self_modulate.a, 1.0, 0.01)


func test_person_stays_opaque_while_pose_changes() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	swap.finish()
	swap.change("roommate", b, Color.WHITE, RECT)
	while swap.is_changing():
		assert_true(is_equal_approx(maxf(swap.ghost.self_modulate.a, swap.current.self_modulate.a), 1.0),
			"один из кадров всегда непрозрачен")
		await get_tree().process_frame
	assert_false(swap.ghost.visible)


func test_other_person_takes_longer() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	swap.finish()
	swap.change("landlord", b, Color.WHITE, RECT)
	await wait_seconds(DialogueSpriteSwap.SWAP_SECONDS + 0.05)
	assert_true(swap.is_changing(), "другой персонаж — переход дольше")


func test_quick_click_does_not_wait() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	swap.change("roommate", b, Color.WHITE, RECT)
	assert_eq(swap.current.texture, b, "новый кадр сразу")
	assert_eq(swap.ghost.texture, a, "уходит предыдущий, а не недопроявленный")
	var c: Texture2D = _texture(Color.GREEN)
	swap.change("roommate", c, Color.WHITE, RECT)
	assert_eq(swap.ghost.texture, b)
	assert_eq(swap.current.texture, c)


func test_same_frame_only_updates_tone() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	swap.finish()
	swap.change("roommate", a, Color(0.8, 0.8, 1.0), RECT)
	assert_false(swap.is_changing())
	assert_false(swap.ghost.visible)
	assert_eq(swap.current.modulate, Color(0.8, 0.8, 1.0))


func test_hide_ends_the_transition() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	swap.hide_sprite()
	assert_false(swap.current.visible)
	assert_false(swap.ghost.visible)
	swap.change("roommate", b, Color.WHITE, RECT)
	assert_gt(swap.current.position.x, RECT.position.x, "после скрытия — снова выезд")


func test_showing_the_same_frame_again_keeps_the_slide() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	swap.change("roommate", a, Color.WHITE, RECT)
	assert_true(swap.is_changing(), "повторный показ той же реплики не обрывает выезд")
	assert_gt(swap.current.position.x, RECT.position.x)


func test_leaves_the_way_it_came() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	swap.finish()
	swap.leave()
	assert_eq(swap.current.position, RECT.position, "трогается с места, без скачка")
	var x: float = RECT.position.x
	while swap.is_changing():
		assert_true(swap.current.position.x >= x, "едет только вправо")
		x = swap.current.position.x
		await get_tree().process_frame
	assert_false(swap.current.visible)


func test_same_person_comes_back_from_halfway() -> void:
	swap.change("roommate", a, Color.WHITE, RECT)
	swap.finish()
	swap.leave()
	await wait_seconds(DialogueSpriteSwap.EXIT_SECONDS * 0.4)
	var x: float = swap.current.position.x
	var alpha: float = swap.current.self_modulate.a
	swap.change("roommate", b, Color.WHITE, RECT)
	assert_almost_eq(swap.current.position.x, x, 1.0, "без рывка")
	assert_almost_eq(swap.current.self_modulate.a, alpha, 0.05)
	assert_false(swap.ghost.visible)
	await wait_seconds(DialogueSpriteSwap.SLIDE_SECONDS + 0.3)
	assert_true(swap.current.visible)
	assert_eq(swap.current.position, RECT.position)
