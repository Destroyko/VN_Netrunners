class_name SystemBlockMenu
extends CursorMenu
## Меню системного блока: питание, USB, детали (docs/gameplay/inventory.md). Клик мимо меню
## и Esc закрывают его. Питание — `PcSwitch`, гнездо USB открывает `InventoryOverlay`.

signal usb_requested

const STUB_ALPHA: float = 0.4


func _init() -> void:
	super()
	name = "SystemBlockMenu"
	mouse_filter = Control.MOUSE_FILTER_STOP


func open_at(at: Vector2, unit: float) -> void:
	_begin(unit)
	var on: bool = PcSwitch.is_running()
	_row("Power", "power", Loc.t("Выключить") if on else Loc.t("Включить"), "", unit).pressed.connect(func() -> void:
		close()
		if on:
			PcSwitch.turn_off()
		else:
			PcSwitch.turn_on())
	var plugged: Dictionary = Room.inserted()
	_row("Usb", "usb", "USB", Loc.t("пусто") if plugged.is_empty() else Inventory.label_of(plugged), unit).pressed.connect(func() -> void:
		close()
		usb_requested.emit())
	# Замена деталей — вместе с железом в магазине (docs/gameplay/inventory.md, «Детали ПК»).
	var parts: Button = _row("Parts", "chip", Loc.t("Детали"), "", unit)
	parts.disabled = true
	parts.modulate.a = STUB_ALPHA
	parts.tooltip_text = Loc.t("Пока недоступно")
	_place(at)


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed:
		accept_event()
		close()
