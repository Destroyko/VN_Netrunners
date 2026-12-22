extends GutTest
## Общая тема интерфейса (src/ui/theme/game_theme.gd) и список загрузки (src/ui/boot/boot_screen.gd).


func test_theme_styles_the_basic_controls() -> void:
	var theme: Theme = GameTheme.build()
	assert_true(theme.has_stylebox("normal", "Button"))
	assert_true(theme.has_stylebox("panel", "PanelContainer"))
	assert_true(theme.has_stylebox("normal", "LineEdit"))
	assert_true(theme.has_stylebox("background", "ProgressBar"))
	assert_true(theme.has_stylebox("panel", "TooltipPanel"))
	assert_eq(theme.get_color("font_color", "Label"), GameTheme.color("text"))


func test_colors_come_from_data_roles() -> void:
	assert_eq(GameTheme.color("accent"), Color("#E87B2E"), "роль accent — тёплый оранжевый лампы")
	assert_eq(GameTheme.color("no_such_role"), Color.WHITE, "нет роли — белый, ошибка видна")


func test_boot_lists_backgrounds_and_masks_but_not_menu_art() -> void:
	var paths: PackedStringArray = BootScreen.assets_to_preload()
	assert_gt(paths.size(), 0, "фоны и маски комнаты есть")
	for path: String in paths:
		assert_false(path.get_file().begins_with("bg_menu"), "картинки меню не грузим заранее: " + path)
	assert_true(paths.has("res://assets/backgrounds/room/bg_room_main_day_pc_on.png"), "фоны лежат по папкам мест")
	assert_true(paths.has("res://assets/masks/room/loc_room_bed.png"), "маски тоже")


func test_pc_theme_follows_os_and_player_swap() -> void:
	GameState.reset()
	GameState.set_var("pc.os", "normal")
	assert_eq(GameTheme.pc_theme_id(), "standard", "обычная ОС — стандартная тема")
	GameState.set_var("pc.os", "hacker")
	assert_eq(GameTheme.pc_theme_id(), "hacker")
	GameState.set_var(GameTheme.VAR_PC_THEME, "standard")
	assert_eq(GameTheme.pc_theme_id(), "standard", "игрок подменил тему файлом: побеждает подмена")
	GameState.set_var(GameTheme.VAR_PC_THEME, "no_such_theme")
	assert_eq(GameTheme.pc_theme_id(), "hacker", "несуществующую тему не берём")


func test_themes_differ_and_have_icons() -> void:
	assert_ne(GameTheme.color("background", "standard"), GameTheme.color("background", "hacker"))
	assert_gt(GameTheme.color("background", "standard").get_luminance(), 0.5, "стандартная — светлая основа")
	assert_lt(GameTheme.color("background", "hacker").get_luminance(), 0.2, "хакерская — тёмная")
	for theme_id: String in ["standard", "hacker"]:
		assert_not_null(GameTheme.icon("terminal", theme_id), "значок терминала в теме " + theme_id)
	assert_not_null(GameTheme.icon("mail", "phone"), "у телефона значки на плашках")


func test_standard_theme_has_wallpaper_and_desk_icons() -> void:
	assert_true(GameTheme.has_role("chrome", "standard"))
	assert_not_null(GameTheme.desk_icon("mail", "standard"))
	assert_not_null(GameTheme.wallpaper("standard"), "обои темы на месте")


func _cut(theme: Theme, state: String, kind: String) -> bool:
	var box: StyleBoxFlat = theme.get_stylebox(state, kind) as StyleBoxFlat
	return box.corner_radius_top_left > 0 and box.corner_radius_bottom_right > 0 \
		and box.corner_radius_top_right == 0 and box.corner_radius_bottom_left == 0 and box.corner_detail == 1


func _square(theme: Theme, state: String, kind: String) -> bool:
	var box: StyleBoxFlat = theme.get_stylebox(state, kind) as StyleBoxFlat
	return box.corner_radius_top_left + box.corner_radius_top_right \
		+ box.corner_radius_bottom_left + box.corner_radius_bottom_right == 0


func test_windows_and_buttons_are_cut_inner_parts_are_square() -> void:
	for theme_id: String in ["phone", "dialogue"]:
		var theme: Theme = GameTheme.build(theme_id)
		for entry: Array in [["normal", "Button"], ["hover", "Button"], ["focus", "Button"], ["normal", "OptionButton"],
				["normal", "AccentButton"], ["hover", "FlatButton"], ["panel", "WindowPanel"], ["panel", "PopupMenu"], ["panel", "TooltipPanel"]]:
			assert_true(_cut(theme, str(entry[0]), str(entry[1])), "%s: %s срезан" % [theme_id, entry])
		for entry: Array in [["panel", "PanelContainer"], ["panel", "CardPanel"], ["normal", "LineEdit"], ["focus", "LineEdit"],
				["normal", "TextEdit"], ["panel", "ItemList"], ["selected", "ItemList"], ["background", "ProgressBar"],
				["normal", "ListRow"], ["hover", "RowButton"], ["grabber", "VScrollBar"], ["hover", "PopupMenu"]]:
			assert_true(_square(theme, str(entry[0]), str(entry[1])), "%s: %s прямой" % [theme_id, entry])


func test_os_theme_does_not_touch_game_interface() -> void:
	var game: Theme = GameTheme.build()
	for theme_id: String in ["standard", "hacker"]:
		GameState.set_var(GameTheme.VAR_PC_THEME, theme_id)
		assert_eq(GameTheme.pc_theme_id(), theme_id)
		assert_same(GameTheme.build(), game, "тема ОС сменилась, интерфейс игры прежний")
		assert_eq(GameTheme.corner_cut(theme_id), 0, "срезы — только у интерфейса игры")


func test_theme_without_cut_keeps_round_corners() -> void:
	var box: StyleBoxFlat = GameTheme.build("standard").get_stylebox("normal", "Button") as StyleBoxFlat
	assert_eq(box.corner_radius_top_right, 5)
	assert_eq(box.corner_radius_top_left, 5)


func test_optional_roles_fall_back_in_old_themes() -> void:
	for theme_id: String in ["hacker", "phone"]:
		assert_false(GameTheme.has_role("chrome", theme_id), theme_id)
		assert_eq(GameTheme.color_or("chrome", "panel", theme_id), GameTheme.color("panel", theme_id), theme_id)
		assert_null(GameTheme.wallpaper(theme_id), theme_id)
		assert_eq(GameTheme.desk_icon("mail", theme_id), GameTheme.icon("mail", theme_id), theme_id)
