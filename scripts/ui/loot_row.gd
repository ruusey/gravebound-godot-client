class_name LootRow
extends Button

## One item in the loot window: its icon, its name in its rarity's colour,
## and the stack. The whole row is the button -- a thumb's width on a phone,
## a click on a desktop -- and a press takes the item. As a `cell`, a desktop's,
## it is a backpack slot's size: the icon alone, edged in the rarity's colour.

const HEIGHT := 52.0
const ICON_PX := 40.0
const FONT_SIZE := 18
const CELL_FONT_SIZE := 10
const EDGE := Color(0.35, 0.32, 0.4)

signal hovered(index: int, over: bool)

## Which of the bag's slots this row is.
var index := -1

var _icon: TextureRect
var _name: Label
var _count: Label
var _cell := false


func _init(cell := false) -> void:
	_cell = cell
	custom_minimum_size = Vector2.ONE * ItemSlot.SIZE_PX if cell else Vector2(0.0, HEIGHT)
	focus_mode = Control.FOCUS_NONE
	_edge(EDGE)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2.ONE * (float(ItemSlot.ICON_PX) if cell else ICON_PX)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_icon)
	_name = _label(HORIZONTAL_ALIGNMENT_LEFT)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A long name is cut short rather than widening the window.
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_name)
	_count = _label(HORIZONTAL_ALIGNMENT_RIGHT)
	if cell:
		# The icon has the cell to itself, the stack over its corner.
		_name.visible = false
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)
		_count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		_count.add_theme_color_override("font_outline_color", Color.BLACK)
		_count.add_theme_constant_override("outline_size", 3)
		add_child(_count)
	else:
		_count.custom_minimum_size.x = 48.0
		row.add_child(_count)
	mouse_entered.connect(func() -> void: hovered.emit(index, true))
	mouse_exited.connect(func() -> void: hovered.emit(index, false))


func show_item(slot: int, item: Dictionary, content: GameData) -> void:
	index = slot
	var id := int(item.get("itemId", -1))
	_icon.texture = ItemArt.textured(content, item) if content != null else null
	_name.text = ServerText.of(str(item.get("name", content.item_name(id) if content != null else tr("Item %d") % id)))
	var rarity := ForgeRules.rarity(item)
	_name.add_theme_color_override("font_color", ItemTooltip.RARITY_COLOURS[rarity])
	if _cell and rarity > 0:
		_edge(ItemTooltip.RARITY_COLOURS[rarity])
	var stack := int(item.get("stackCount", 1))
	_count.text = "x%d" % stack if bool(item.get("stackable", false)) and stack > 1 else ""


## A cell with nothing in it, so the items keep their places.
func show_empty(slot: int) -> void:
	index = slot
	disabled = true


func item_name() -> String:
	return _name.text


func _edge(colour: Color) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var fill := Color(0.22, 0.2, 0.26) if state in ["hover", "pressed"] else Color(0.13, 0.12, 0.16)
		add_theme_stylebox_override(state, LootWindow.box(fill, colour))


func _label(align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", CELL_FONT_SIZE if _cell else FONT_SIZE)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
