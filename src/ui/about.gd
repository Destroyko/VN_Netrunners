extends Control
## Экран «Об игре»: версия, движок, где искать лицензии ассетов.
##
## Версия берётся из project.godot, чтобы не расходилась с настоящей.
## Реестр лицензий на звук, графику и шрифты — docs/art/audio.md, docs/art/blender-scenes.md («Лицензии»),
## docs/art/style-guide.md («Шрифты»);
## к релизу (M4) его содержимое должно попасть сюда.

@onready var _text: Label = $Rows/Text


func _ready() -> void:
	$Rows/Back.pressed.connect(_on_back)
	MenuPanel.attach(self, $Rows)
	$Rows/Back.grab_focus()
	_text.text = "\n".join([
		Loc.t("Версия: %s") % ProjectSettings.get_setting("application/config/version", "0.0.0"),
		Loc.t("Движок: Godot %s") % Engine.get_version_info().get("string", "?"),
		"",
		Loc.t("Сюжетный симулятор жизни хакера."),
		Loc.t("Все взломы, программы и команды вымышленные."),
		"",
		Loc.t("Лицензии ассетов — в титрах (появятся к релизу)."),
	])


func _on_back() -> void:
	get_tree().change_scene_to_file(Screens.MAIN_MENU)
