class_name MarketVaultPanel
extends CanvasLayer

## The Market Vault chest's window: a vault chest's look, ten slots wide and
## scrolling. Reserved goods (pay to collect) sit above the Ready row (paid
## for, take them), and below them the items in our vault chests, the only
## things that can be sold: a click on one opens the Sell dialog. Nothing is
## ever stored here, and a bag item dropped on the window only says so.
##
## A Ready item dragged to a bag slot or double-clicked is taken; a Reserved one
## asks first what it costs, and a right-click (or Decline in that question)
## gives it back to the Exchange. Every gesture is one MarketVaultActionPacket and
## the server answers with the whole vault again.

const COLUMNS := 10
const VISIBLE_ROWS := 4
const VAULT_ROWS := 3
const GAP := 4
const WIDTH := COLUMNS * (ItemSlot.SIZE_PX + GAP) + 24
const TITLE_COLOUR := Color("c8a86e")
const HINT_COLOUR := Color("b8b0a0")
const PRICE_COLOUR := Color(1.0, 0.85, 0.42)
const NOTE_COLOUR := Color("8a93a8")
## Reserved slots read warmer than Ready ones: there is still a price on them.
const RESERVED_TINT := Color(1.0, 0.8, 0.45)
const BAG_REFUSED := "Only items in your vault chests can be sold. Store it in a vault chest first."


## The window's frame: it takes a bag item's drop so it is not thrown, and refuses it.
class DropSink extends PanelContainer:
	var on_drop: Callable

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return ItemSlot.is_payload(data)

	func _drop_data(_at: Vector2, data: Variant) -> void:
		if on_drop.is_valid():
			on_drop.call(int(data["slot"]))


## A vault chest item: a click or tap sells it, and it is never dragged.
class VaultSlot extends ItemSlot:
	func _init(slot_index: int) -> void:
		super(slot_index)

	func drag_payload() -> Variant:
		return null

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			activated.emit(index)
			accept_event()


var state: RealmState
var content: GameData
var actions: MarketVaultActions
var sell_dialog: SellDialog

var _root: DropSink
var _reserved_grid: GridContainer
var _reserved_slots: Array = []
var _reserved_note: Label
var _ready_grid: GridContainer
var _ready_slots: Array = []
var _count: Label
var _take_all: Button
var _scroll: ScrollContainer
var _vault_grid: GridContainer
var _vault_slots: Array = []
var _vault_note: Label
var _vault_scroll: ScrollContainer
var _tooltip: ItemTooltip
var _confirm: ConfirmPopup
var _drawn := -1


func setup(realm_state: RealmState, game_data: GameData, vault_actions: MarketVaultActions) -> void:
	state = realm_state
	content = game_data
	actions = vault_actions


func _ready() -> void:
	layer = 14
	visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_root = DropSink.new()
	_root.on_drop = refuse_drop
	_root.custom_minimum_size.x = WIDTH
	_root.add_theme_stylebox_override("panel", LootWindow.box(ItemTooltip.BACKGROUND, ItemTooltip.EDGE))
	centre.add_child(_root)
	var column := InventoryLayout.column(_root)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	var title := HudWidgets.label("Market Vault", 20, TITLE_COLOUR)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	InventoryLayout.button(bar, "Close", func() -> void: state.market_vault.close())

	InventoryLayout.heading(column, "Reserved - pay to collect")
	_reserved_grid = _grid(column)
	_reserved_note = InventoryLayout.heading(column, "Nothing reserved. Reserve items on the Exchange website.")
	_reserved_note.add_theme_color_override("font_color", NOTE_COLOUR)

	var ready_bar := HBoxContainer.new()
	ready_bar.add_theme_constant_override("separation", 8)
	column.add_child(ready_bar)
	InventoryLayout.heading(ready_bar, "Ready for pickup").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count = InventoryLayout.heading(ready_bar, "0/100")
	_take_all = InventoryLayout.button(ready_bar, "Take all", func() -> void: actions.take_all())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	_scroll.custom_minimum_size.y = VISIBLE_ROWS * (ItemSlot.SIZE_PX + GAP) - GAP
	column.add_child(_scroll)
	_ready_grid = _grid(_scroll)
	_grow_ready(MarketVault.DEFAULT_CAPACITY)

	InventoryLayout.heading(column, "Sell from your vault")
	var caption := HudWidgets.label("Items in your vault chests. Click one to sell it on the Exchange.", 14,
		HINT_COLOUR)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size.x = WIDTH - 24
	column.add_child(caption)
	_vault_note = InventoryLayout.heading(column, "Your vault chests are empty.")
	_vault_note.add_theme_color_override("font_color", NOTE_COLOUR)
	_vault_scroll = ScrollContainer.new()
	_vault_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_vault_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	column.add_child(_vault_scroll)
	_vault_grid = _grid(_vault_scroll)

	_tooltip = ItemTooltip.of(state, content)
	add_child(_tooltip)
	_confirm = ConfirmPopup.new()
	add_child(_confirm)
	sell_dialog = SellDialog.new()
	sell_dialog.setup(state, content, actions)
	add_child(sell_dialog)
	TouchFrame.adopt(self)


func _process(delta: float) -> void:
	visible = state != null and state.market_vault.is_open and state.local.is_present()
	if not visible:
		_tooltip.hide_card()
		if _confirm.is_showing():
			_confirm.dismiss()
		sell_dialog.close()
		return
	PanelFit.shrink(_root)
	if get_viewport().gui_is_dragging():
		_scroll.scroll_vertical += roundi(ItemStorePanel.edge_scroll(_scroll.get_global_rect(),
				_scroll.get_global_mouse_position(), delta))
	if state.market_vault.version != _drawn:
		refresh()
	if _tooltip.visible:
		_tooltip.follow(_root.get_global_mouse_position())


func refresh() -> void:
	var vault := state.market_vault
	_drawn = vault.version
	for slot in _reserved_slots:
		_reserved_grid.remove_child(slot)
		slot.queue_free()
	_reserved_slots = []
	for i in vault.reservations.size():
		_reserved_slots.append(_reserved_slot(i, vault.reservations[i]))
	_reserved_grid.visible = not _reserved_slots.is_empty()
	_reserved_note.visible = _reserved_slots.is_empty()
	var shown := maxi(vault.capacity, vault.ready.size())
	_grow_ready(shown)
	for i in _ready_slots.size():
		_ready_slots[i].visible = i < shown
		_ready_slots[i].show_from(vault.ready_at(MarketVault.READY_BASE + i), content)
	_count.text = "%d/%d" % [vault.ready.size(), vault.capacity]
	_take_all.disabled = vault.ready.is_empty()
	for slot in _vault_slots:
		_vault_grid.remove_child(slot)
		slot.queue_free()
	_vault_slots = []
	for i in vault.vault.size():
		var slot := VaultSlot.new(MarketVault.VAULT_BASE + i)
		_wire(slot)
		_vault_grid.add_child(slot)
		slot.show_from(vault.vault[i], content)
		_vault_slots.append(slot)
	var rows := mini(ceili(vault.vault.size() / float(COLUMNS)), VAULT_ROWS)
	_vault_scroll.custom_minimum_size.y = rows * (ItemSlot.SIZE_PX + GAP) - GAP if rows > 0 else 0
	_vault_scroll.visible = not _vault_slots.is_empty()
	_vault_note.visible = _vault_slots.is_empty()
	_root.reset_size()


## A drag out of the window onto bag slot `to` (InventoryActions.market_vault_drop).
func take_to(from: int, to: int) -> bool:
	if not visible or not (Inventory.is_backpack(to) or Inventory.is_equipment(to)):
		return false
	return collect(from, to)


## A Ready item straight into the bag; a Reserved one asks first; a vault one is offered for sale.
func collect(index: int, target := MarketVault.ANY_SLOT) -> bool:
	if MarketVault.is_vault_slot(index):
		return sell(index)
	if MarketVault.is_ready_slot(index):
		return actions.take(index, target)
	var reservation := state.market_vault.reservation_at(index)
	if reservation.is_empty():
		return false
	var id := String(reservation.get("reservationId", ""))
	_confirm.request(MarketVault.accept_message(reservation, content), "Accept",
		func() -> void: actions.accept(id, target), "Decline", func() -> void: ask_decline(index))
	return true


## Asks before giving a reservation back to the Exchange.
func ask_decline(index: int) -> void:
	var reservation := state.market_vault.reservation_at(index)
	if reservation.is_empty():
		return
	var id := String(reservation.get("reservationId", ""))
	var name := String(state.market_vault.item_in(index).get("name", ""))
	_confirm.request(tr("Decline the reservation? %s goes back on sale.") % name, "Decline",
		func() -> void: actions.decline(id))


## The Sell dialog for the vault chest item at `index`.
func sell(index: int) -> bool:
	var item := state.market_vault.vault_at(index)
	if not Inventory.holds(item):
		return false
	sell_dialog.open(String(item.get("uid", "")))
	return sell_dialog.visible


## A bag item dropped on the window is neither stored nor sold: only vault chest items sell.
func refuse_drop(from: int) -> void:
	if MarketVault.is_slot(from) or not Inventory.holds(state.local.inventory.item_at(from)):
		return
	state.chat.apply_text({"from": ChatLog.SYSTEM, "to": state.local.name, "message": tr(BAG_REFUSED)})


func captures_mouse() -> bool:
	return visible and (_root.get_global_rect().has_point(_root.get_global_mouse_position())
		or _confirm.captures_mouse() or sell_dialog.captures_mouse())


## Keystrokes are text while the Sell dialog is up.
func is_typing() -> bool:
	return visible and sell_dialog.visible


func reserved_slot(index: int) -> ItemSlot:
	return _reserved_slots[index]


func ready_slot(index: int) -> ItemSlot:
	return _ready_slots[index]


func vault_slot(index: int) -> ItemSlot:
	return _vault_slots[index]


# Scrolls the Ready row or the vault's items from anywhere over them, slots included.
func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_WHEEL_UP and event.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return
	for scroll: ScrollContainer in [_scroll, _vault_scroll]:
		if scroll.is_visible_in_tree() and scroll.get_global_rect().has_point(scroll.get_global_mouse_position()):
			var step := ItemStorePanel.WHEEL_STEP
			scroll.scroll_vertical += -step if event.button_index == MOUSE_BUTTON_WHEEL_UP else step
			get_viewport().set_input_as_handled()
			return


func _grid(into: Container) -> GridContainer:
	var cells := GridContainer.new()
	cells.columns = COLUMNS
	cells.add_theme_constant_override("h_separation", GAP)
	cells.add_theme_constant_override("v_separation", GAP)
	into.add_child(cells)
	return cells


func _grow_ready(count: int) -> void:
	while _ready_slots.size() < count:
		var slot := ItemSlot.new(MarketVault.READY_BASE + _ready_slots.size())
		_wire(slot)
		slot.secondary.connect(func(index: int, _split: bool) -> void: collect(index))
		_ready_grid.add_child(slot)
		_ready_slots.append(slot)


func _reserved_slot(at: int, reservation: Dictionary) -> ItemSlot:
	var slot := ItemSlot.new(MarketVault.RESERVED_BASE + at)
	slot.self_modulate = RESERVED_TINT
	var fame := int(reservation.get("fame", 0))
	var badge := Label.new()
	badge.text = MarketVault.short_fame(fame) if fame > 0 else "Trade"
	badge.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	badge.add_theme_font_size_override("font_size", 9)
	badge.add_theme_color_override("font_color", PRICE_COLOUR)
	badge.add_theme_color_override("font_outline_color", Color.BLACK)
	badge.add_theme_constant_override("outline_size", 3)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(badge)
	_wire(slot)
	slot.secondary.connect(func(index: int, _split: bool) -> void: ask_decline(index))
	_reserved_grid.add_child(slot)
	slot.show_from(state.market_vault.item_in(slot.index), content)
	return slot


func _wire(slot: ItemSlot) -> void:
	slot.hovered.connect(_on_hover)
	slot.activated.connect(func(index: int) -> void: collect(index))
	slot.dropped.connect(func(from: int, _to: int) -> void: refuse_drop(from))


func _on_hover(index: int, over: bool) -> void:
	var item := state.market_vault.item_in(index) if over else {}
	if not Inventory.holds(item):
		_tooltip.hide_card()
		return
	if not MarketVault.is_reserved_slot(index):
		_tooltip.show_for(item, _root.get_global_mouse_position())
		return
	_tooltip.show_lines(ItemTooltip.describe(item, content, _tooltip.viewer())
		+ reservation_lines(state.market_vault.reservation_at(index), content,
			int(Time.get_unix_time_from_system() * 1000.0)), _root.get_global_mouse_position())


## The card's extra lines for a reservation: who, what it costs, how long it holds.
static func reservation_lines(reservation: Dictionary, game_data: GameData, now_ms: int) -> Array:
	var lines: Array = []
	lines.append([TranslationServer.translate("Seller: %s") % String(reservation.get("sellerName", "?")), PRICE_COLOUR])
	var fame := int(reservation.get("fame", 0))
	if fame > 0:
		lines.append([TranslationServer.translate("Price: %s") % MarketVault.fame_with_dollars(fame), PRICE_COLOUR])
	for ask in reservation.get("asks", []):
		if ask is Dictionary:
			lines.append([TranslationServer.translate("Wants: %s") % MarketVault.ask_text(ask, game_data),
				PRICE_COLOUR])
	var goods: Array = reservation.get("items", [])
	if goods.size() > 1:
		lines.append([TranslationServer.translate("+%d more items") % (goods.size() - 1), NOTE_COLOUR])
	lines.append([TranslationServer.translate("Time left: %s") % MarketVault.time_left(
		int(reservation.get("expiresAt", 0)), now_ms), NOTE_COLOUR])
	lines.append(["Double-click or drag to your bag to pay. Right-click to decline.", NOTE_COLOUR])
	return lines
