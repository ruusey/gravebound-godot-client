class_name ItemStorePanel
extends CanvasLayer

## The potion storage a shelf opens, the vault's or the guild hall's: one
## ten-wide grid that scrolls past four rows, beside the bag, until the Close
## button. It shows as many slots as the open store has. A drag held at the
## shelf's top or bottom edge scrolls it, so any slot can be reached mid-drag.
##
## Godot's own controls, like the bag; the slots are ItemSlots with store
## indices, so a drag between here and the bag is the same gesture as one
## inside the bag, and lands in InventoryActions.move, which knows a store
## index when it sees one. A click on a shelf item takes it into the first
## free backpack slot, as the web client's does.

const TITLES := {ItemStore.KIND_POTION: "POTION STORAGE", ItemStore.KIND_GUILD_POTION: "GUILD POTION STORAGE"}
const COLUMNS := 10
const VISIBLE_ROWS := 4
const GAP := 4
## Wheel distance per notch, about one row.
const WHEEL_STEP := ItemSlot.SIZE_PX + GAP
## How far past the shelf's edge, and how little into it, a drag scrolls it.
const EDGE_OUTSIDE := 28.0
const EDGE_INSIDE := 10.0
## Edge-scroll speed in pixels a second, about four rows.
const EDGE_SPEED := 180.0

var state: RealmState
var content: GameData
var actions: InventoryActions
var shop: ShopActions

var _root: Container
var _title: Label
var _slots: Array = []
var _scroll: ScrollContainer
var _tooltip: ItemTooltip
var _drawn := -1


func setup(realm_state: RealmState, game_data: GameData, inventory_actions: InventoryActions,
		shop_actions: ShopActions) -> void:
	state = realm_state
	content = game_data
	actions = inventory_actions
	shop = shop_actions


func _ready() -> void:
	# Over the bag and the bar, under the transition cover.
	layer = 14
	visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	# A drop on the panel's own background is a change of mind, not a throw.
	_root = InventoryLayout.DropSink.new()
	centre.add_child(_root)
	var column := InventoryLayout.column(_root)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	_title = InventoryLayout.heading(bar, title(ItemStore.KIND_POTION))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func() -> void: state.store.close())
	bar.add_child(close)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	column.add_child(_scroll)
	_slots = InventoryLayout.grid(_scroll, ItemStore.MAX_SIZE, ItemStore.SLOT_BASE, COLUMNS)
	var cells: GridContainer = _slots[0].get_parent()
	cells.add_theme_constant_override("h_separation", GAP)
	cells.add_theme_constant_override("v_separation", GAP)
	_scroll.custom_minimum_size.y = VISIBLE_ROWS * (ItemSlot.SIZE_PX + GAP) - GAP
	for slot in _slots:
		_wire(slot)
	_tooltip = ItemTooltip.of(state, content)
	add_child(_tooltip)
	TouchFrame.adopt(self)


func _process(_delta: float) -> void:
	visible = state != null and state.store.is_open and state.local.is_present()
	if not visible:
		_tooltip.hide_card()
		return
	PanelFit.shrink(_root)
	if get_viewport().gui_is_dragging():
		_scroll.scroll_vertical += roundi(edge_scroll(_scroll.get_global_rect(),
				_scroll.get_global_mouse_position(), _delta))
	if state.store.version != _drawn:
		refresh()
	if _tooltip.visible:
		_tooltip.follow(_root.get_global_mouse_position())


## The heading for a store of `kind`.
static func title(kind: int) -> String:
	return String(TITLES.get(kind, TITLES[ItemStore.KIND_POTION]))


## Pixels to scroll a shelf showing `rect` this frame for a drag at `at`:
## up in the band just above its top edge, down just below its bottom, else 0.
static func edge_scroll(rect: Rect2, at: Vector2, delta: float) -> float:
	if at.x < rect.position.x or at.x > rect.end.x:
		return 0.0
	if at.y >= rect.position.y - EDGE_OUTSIDE and at.y <= rect.position.y + EDGE_INSIDE:
		return -EDGE_SPEED * delta
	if at.y >= rect.end.y - EDGE_INSIDE and at.y <= rect.end.y + EDGE_OUTSIDE:
		return EDGE_SPEED * delta
	return 0.0


func refresh() -> void:
	_drawn = state.store.version
	_title.text = title(state.store.kind)
	for i in _slots.size():
		_slots[i].visible = i < state.store.size
		_slots[i].show_from(state.store.item_at(i), content)


# Scrolls the shelf from anywhere over it, slots included, which take the
# wheel event before the ScrollContainer would see it.
func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_WHEEL_UP and event.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return
	if not _scroll.get_global_rect().has_point(_scroll.get_global_mouse_position()):
		return
	var step := -WHEEL_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else WHEEL_STEP
	_scroll.scroll_vertical += step
	get_viewport().set_input_as_handled()


func captures_mouse() -> bool:
	return visible and _root.get_global_rect().has_point(_root.get_global_mouse_position())


func _wire(slot: ItemSlot) -> void:
	slot.hovered.connect(_on_hover)
	if actions != null:
		slot.dropped.connect(actions.move)
	if shop != null:
		slot.activated.connect(shop.take)
		slot.secondary.connect(func(index: int, _split: bool) -> void: shop.take(index))


func _on_hover(index: int, over: bool) -> void:
	var item := shop.item_in(index) if over and shop != null else {}
	if Inventory.holds(item):
		_tooltip.show_for(item, _root.get_global_mouse_position())
	else:
		_tooltip.hide_card()
