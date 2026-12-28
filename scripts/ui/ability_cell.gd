class_name AbilityCell
extends PanelContainer

## One cell of the ability bar: the icon, its key, its cost, its skill
## points, and the shade that drains off it while it cools.
##
## The shade is the web client's cooldown overlay: a dark fill from the
## bottom whose height is what is left of the cooldown, so a full cell is a
## cast just made and an empty one is ready. The points are a PipColumn down
## the right edge, as both references draw them.

signal pressed(index: int)
signal secondary(index: int)
signal hovered(index: int, over: bool)

## 64 with a 48px icon: the 16px sprites at an exact 3x, crisp under the
## nearest filter, and big enough to read the pips and the cost from.
const SIZE_PX := 64
const ICON_PX := 48
const SHADE := Color(0.0, 0.0, 0.0, 0.6)
const BACKGROUND := Color(0.12, 0.10, 0.16, 0.95)
const BORDER := Color(0.45, 0.35, 0.55)
const TEXT := Color(0.91, 0.85, 0.72)
## A switched-on toggle ability: the border turns gold and the icon pulses.
const TOGGLED_BORDER := Color(1.0, 0.8, 0.3)
const FLASH_PEAK := Color(1.8, 1.5, 0.9)
const FLASH_PERIOD_MS := 600.0
## SILENCED: the icon greys out under a full shade until it wears off.
const SILENCED_TINT := Color(0.45, 0.45, 0.55)

## 0 is the passive cell; 1..3 are the hotbar slots 0..2.
var index := 0

var _icon: TextureRect
var _fallback: Label
var _key: Label
var _cost: Label
var _pips: PipColumn
var _shots: Label
var _shade: ColorRect
var _style: StyleBoxFlat


func _init(cell_index: int, key_text: String) -> void:
	index = cell_index
	custom_minimum_size = Vector2(SIZE_PX, SIZE_PX)
	_style = StyleBoxFlat.new()
	_style.set_corner_radius_all(4)
	_style.set_border_width_all(1)
	_style.border_color = BORDER
	_style.bg_color = BACKGROUND
	add_theme_stylebox_override("panel", _style)

	# A plain Control between the panel and its parts, so the parts can be
	# anchored: a container would lay them all out to fill.
	var body := Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)

	_icon = TextureRect.new()
	_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_icon)
	_fallback = _label(body, Control.PRESET_FULL_RECT, 22)
	_fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_shade = ColorRect.new()
	_shade.color = SHADE
	_shade.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(_shade)

	_key = _label(body, Control.PRESET_TOP_LEFT, 13)
	_key.text = key_text
	# Bottom-left, leaving the right edge to the pips.
	_cost = _label(body, Control.PRESET_BOTTOM_LEFT, 12)
	_cost.add_theme_color_override("font_color", Color(0.5, 0.75, 1.0))
	_pips = PipColumn.new(SIZE_PX)
	body.add_child(_pips)
	_shots = _label(body, Control.PRESET_CENTER_TOP, 14)
	_shots.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_shots.add_theme_color_override("font_color", TOGGLED_BORDER)

	mouse_entered.connect(func() -> void: hovered.emit(index, true))
	mouse_exited.connect(func() -> void: hovered.emit(index, false))


## An active ability, or a passive when `cost` is negative and `cap` zero.
func show_ability(texture: Texture2D, name: String, cost: int, level: int, cap: int) -> void:
	_icon.texture = texture
	# No icon on the sheet: the web client falls back to text in the cell.
	_fallback.text = "" if texture != null else name.left(2)
	_cost.text = str(cost) if cost > 0 else ""
	_pips.show_points(level, cap)


func show_empty() -> void:
	show_ability(null, "", 0, 0, 0)
	_fallback.text = ""


## [lit, total] pips, for anyone checking.
func pips() -> Array:
	return _pips.counts()


## `fraction` is what is left: 1 shades the whole cell, 0 none of it.
func set_cooldown(fraction: float) -> void:
	_shade.anchor_top = 1.0 - clampf(fraction, 0.0, 1.0)
	_shade.offset_top = 0.0


## The shots left in a volley of `shots`; a single shot shows none.
func set_shots(left: int, shots: int) -> void:
	_shots.text = shots_text(left, shots)


static func shots_text(left: int, shots: int) -> String:
	return "x%d" % left if shots > 1 else ""


## Pulses the icon while a toggle ability is on; `now_ms` drives the pulse.
func set_toggled(on: bool, now_ms: int) -> void:
	_icon.modulate = flash_colour(now_ms) if on else Color.WHITE
	_style.border_color = TOGGLED_BORDER if on else BORDER


## Greys the icon and shades the whole cell while the player is silenced.
func set_silenced(on: bool) -> void:
	if not on:
		return
	_icon.modulate = SILENCED_TINT
	_shade.anchor_top = 0.0
	_shade.offset_top = 0.0


## The pulse a switched-on toggle's icon is tinted with at `now_ms`.
static func flash_colour(now_ms: int) -> Color:
	var t := 0.5 + 0.5 * sin(float(now_ms) * TAU / FLASH_PERIOD_MS)
	return Color.WHITE.lerp(FLASH_PEAK, t)


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(index)
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		secondary.emit(index)


func _label(into: Control, preset: int, size: int) -> Label:
	var label := Label.new()
	label.set_anchors_preset(preset)
	# Anchored to a corner, a control grows away from it by default -- a
	# bottom label would hang below the cell. Grow back into it instead.
	if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT]:
		label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT]:
		label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", TEXT)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	into.add_child(label)
	return label
