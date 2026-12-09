class_name AutoFireBadge
extends CanvasLayer

## A chip over the ability bar while auto-fire is on, naming the key that
## turns it off. Hidden whenever auto-fire is off or no one is in a realm.

const GAP := 6
const ACCENT := Color("e8743a")

var state: RealmState
## Whether auto-fire is on; wired by Main to PlayerInput.
var on: Callable = func() -> bool: return false
## The screen y the chip sits above: the ability bar's top edge.
var above: Callable = func() -> float: return get_viewport().get_visible_rect().size.y

var _chip: PanelContainer
var _label: Label


func setup(realm_state: RealmState) -> void:
	state = realm_state


func _ready() -> void:
	layer = 11
	visible = false
	_chip = PanelContainer.new()
	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.08, 0.06, 0.05, 0.85)
	box.border_color = ACCENT
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	_chip.add_theme_stylebox_override("panel", box)
	add_child(_chip)
	_label = HudWidgets.label("", HudWidgets.TEXT_SIZE, ACCENT)
	_chip.add_child(_label)


func _process(_delta: float) -> void:
	visible = state != null and state.local.is_present() and on.call()
	if not visible:
		return
	var text := tr("AUTO-FIRE  [%s]") % KeyBindings.binding_name("toggle_auto_fire")
	if _label.text != text:
		_label.text = text
		_chip.reset_size()
	var width := get_viewport().get_visible_rect().size.x
	_chip.position = Vector2((width - _chip.size.x) * 0.5, float(above.call()) - GAP - _chip.size.y).round()


func text() -> String:
	return _label.text
