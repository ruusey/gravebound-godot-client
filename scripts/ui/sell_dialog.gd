class_name SellDialog
extends CanvasLayer

## Puts an item from one of our vault chests up on the Exchange from the
## Market Vault: how many of the stack, a price in fame or one to three items wanted in exchange, and how
## long the listing runs. SellOffer checks the choice before it is sent; the
## server answers with a chat line and, refused, puts the item in the vault's
## Ready row, so nothing is lost either way. The dialog shuts once the item is
## no longer in the vault the server last sent.

const WIDTH := 420
const PICKER_ROWS := 40
const PICKER_HEIGHT := 180.0
const ICON_PX := 32
const GOLD := Color(1.0, 0.85, 0.42)
const ERROR := Color(1.0, 0.55, 0.45)
const RARITY_CHOICES := ["Any rarity", "Mundane+", "Common+", "Uncommon+", "Rare+", "Epic+", "Legendary+"]

var state: RealmState
var content: GameData
var actions: MarketVaultActions

var _root: PanelContainer
var _icon: TextureRect
var _name: Label
var _quantity_row: HBoxContainer
var _quantity: SpinBox
var _quantity_of: Label
var _fame_mode: Button
var _items_mode: Button
var _fame_box: VBoxContainer
var _price: LineEdit
var _price_note: Label
var _partial: CheckBox
var _items_box: VBoxContainer
var _ask_rows: VBoxContainer
var _add_ask: Button
var _picker: VBoxContainer
var _search: LineEdit
var _results: VBoxContainer
var _duration: OptionButton
var _error: Label
var _offer := SellOffer.new()
## The wanted-item row the picker fills.
var _picking := -1
var _catalogue: Array = []


func setup(realm_state: RealmState, game_data: GameData, vault_actions: MarketVaultActions) -> void:
	state = realm_state
	content = game_data
	actions = vault_actions


func _ready() -> void:
	layer = 17
	visible = false
	set_process(false)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_root = PanelContainer.new()
	_root.custom_minimum_size.x = WIDTH
	_root.add_theme_stylebox_override("panel", LootWindow.box(ItemTooltip.BACKGROUND, ItemTooltip.EDGE))
	centre.add_child(_root)
	var column := InventoryLayout.column(_root)
	column.add_child(HudWidgets.label("Sell on the Exchange", 18, MarketVaultPanel.TITLE_COLOUR))

	var item_row := HBoxContainer.new()
	item_row.add_theme_constant_override("separation", 8)
	column.add_child(item_row)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	item_row.add_child(_icon)
	_name = HudWidgets.label("", 15, Color.WHITE)
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	item_row.add_child(_name)

	_quantity_row = HBoxContainer.new()
	column.add_child(_quantity_row)
	InventoryLayout.heading(_quantity_row, "Quantity")
	_quantity = SpinBox.new()
	_quantity.min_value = 1
	_quantity.step = 1
	_quantity.rounded = true
	_quantity.value_changed.connect(func(value: float) -> void:
		_offer.quantity = int(value)
		_refresh_price())
	_quantity_row.add_child(_quantity)
	_quantity_of = InventoryLayout.heading(_quantity_row, "")

	var mode_row := HBoxContainer.new()
	column.add_child(mode_row)
	InventoryLayout.heading(mode_row, "Price in")
	var modes := ButtonGroup.new()
	_fame_mode = _mode_button(mode_row, "Fame", modes, SellOffer.PRICE_FAME)
	_items_mode = _mode_button(mode_row, "Items", modes, SellOffer.PRICE_ITEMS)

	_fame_box = VBoxContainer.new()
	column.add_child(_fame_box)
	var price_row := HBoxContainer.new()
	_fame_box.add_child(price_row)
	_price = LineEdit.new()
	_price.placeholder_text = "Fame"
	_price.max_length = 9
	_price.custom_minimum_size.x = 140
	_price.text_changed.connect(_on_price_typed)
	_price.text_submitted.connect(func(_text: String) -> void: submit())
	price_row.add_child(_price)
	_price_note = InventoryLayout.heading(price_row, "")
	_price_note.add_theme_color_override("font_color", GOLD)
	_partial = CheckBox.new()
	_partial.text = "Allow partial buys"
	_partial.toggled.connect(func(on: bool) -> void: _offer.partial = on)
	_fame_box.add_child(_partial)

	_items_box = VBoxContainer.new()
	column.add_child(_items_box)
	_ask_rows = VBoxContainer.new()
	_items_box.add_child(_ask_rows)
	_add_ask = InventoryLayout.button(_items_box, "Add wanted item", _add_wanted)
	_picker = VBoxContainer.new()
	_picker.visible = false
	_items_box.add_child(_picker)
	_search = LineEdit.new()
	_search.placeholder_text = "Search items"
	_search.text_changed.connect(func(query: String) -> void: _fill_results(query))
	_picker.add_child(_search)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = PICKER_HEIGHT
	_picker.add_child(scroll)
	_results = VBoxContainer.new()
	_results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_results)

	var duration_row := HBoxContainer.new()
	column.add_child(duration_row)
	InventoryLayout.heading(duration_row, "Listing runs")
	_duration = OptionButton.new()
	for name in SellOffer.DURATION_NAMES:
		_duration.add_item(name)
	_duration.item_selected.connect(func(at: int) -> void: _offer.duration_hours = SellOffer.DURATIONS[at])
	duration_row.add_child(_duration)

	_error = InventoryLayout.heading(column, "")
	_error.add_theme_color_override("font_color", ERROR)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.custom_minimum_size.x = WIDTH - 24
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	InventoryLayout.gold_button(buttons, "List item", submit)
	InventoryLayout.button(buttons, "Cancel", close)
	TouchFrame.adopt(self)


func _process(_delta: float) -> void:
	if not visible:
		return
	if state == null or not state.market_vault.is_open or not state.local.is_present() \
			or state.market_vault.vault_item(_offer.uid).is_empty():
		close()
		return
	PanelFit.shrink(_root)


## Opens for the vault chest item with `uid`.
func open(uid: String) -> void:
	var item := state.market_vault.vault_item(uid)
	if item.is_empty():
		return
	_offer = SellOffer.new(uid)
	_offer.quantity = SellOffer.most(item)
	_icon.texture = ItemArt.textured(content, item) if content != null else null
	_name.text = String(item.get("name", "")) if String(item.get("name", "")) != "" \
		else (content.item_name(int(item.get("itemId", -1))) if content != null else "")
	_quantity_row.visible = SellOffer.most(item) > 1
	_quantity.max_value = SellOffer.most(item)
	_quantity.set_value_no_signal(_offer.quantity)
	_quantity_of.text = tr("of %d") % SellOffer.most(item)
	_price.text = ""
	_partial.set_pressed_no_signal(false)
	_duration.select(SellOffer.DURATIONS.find(SellOffer.DEFAULT_DURATION))
	_error.visible = false
	_picker.visible = false
	_picking = -1
	_fame_mode.set_pressed_no_signal(true)
	_set_mode(SellOffer.PRICE_FAME)
	visible = true
	set_process(true)
	_price.grab_focus()


## Hidden, the dialog does no work (RenderAudit).
func close() -> void:
	visible = false
	set_process(false)
	_picker.visible = false


## Sends the listing when SellOffer finds nothing wrong with it.
func submit() -> void:
	var item := state.market_vault.vault_item(_offer.uid)
	if item.is_empty():
		close()
		return
	var problem := _offer.problem(item)
	if problem != "":
		_show_error(problem)
		return
	if actions != null:
		actions.sell(_offer)
	close()


func offer() -> SellOffer:
	return _offer


func captures_mouse() -> bool:
	return visible and _root.get_global_rect().has_point(_root.get_global_mouse_position())


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _mode_button(into: Container, text: String, group: ButtonGroup, mode: int) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_group = group
	button.pressed.connect(func() -> void: _set_mode(mode))
	into.add_child(button)
	return button


func _set_mode(mode: int) -> void:
	_offer.mode = mode
	_fame_box.visible = mode == SellOffer.PRICE_FAME
	_items_box.visible = mode == SellOffer.PRICE_ITEMS
	if mode == SellOffer.PRICE_ITEMS and _offer.asks.is_empty():
		_add_wanted()
	_refresh_price()
	_root.reset_size()


## Digits only, so a price is always a whole number of fame.
func _on_price_typed(text: String) -> void:
	var digits := ""
	for character in text:
		if character >= "0" and character <= "9":
			digits += character
	if digits != text:
		var caret := _price.caret_column
		_price.text = digits
		_price.caret_column = mini(caret, digits.length())
	_offer.unit_price = int(digits) if digits != "" else 0
	_refresh_price()


func _refresh_price() -> void:
	var note := MarketVault.dollars(_offer.unit_price)
	if _offer.quantity > 1:
		note = tr("%s each") % note
	_price_note.text = note
	_partial.visible = _offer.allows_partial()


func _add_wanted() -> void:
	if _offer.asks.size() >= SellOffer.MAX_ASKS:
		return
	_offer.asks.append({"itemId": -1, "quantity": 1, "minRarity": MarketVault.ANY_RARITY})
	_rebuild_asks()
	_open_picker(_offer.asks.size() - 1)


func _rebuild_asks() -> void:
	for row in _ask_rows.get_children():
		_ask_rows.remove_child(row)
		row.queue_free()
	for i in _offer.asks.size():
		var ask: Dictionary = _offer.asks[i]
		var row := HBoxContainer.new()
		_ask_rows.add_child(row)
		var item_id := int(ask["itemId"])
		var pick := InventoryLayout.button(row, content.item_name(item_id) if item_id >= 0 and content != null
			else "Pick an item", _open_picker.bind(i))
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.clip_text = true
		var count := SpinBox.new()
		count.min_value = 1
		count.max_value = SellOffer.MAX_ASK_QUANTITY
		count.rounded = true
		count.set_value_no_signal(int(ask["quantity"]))
		count.value_changed.connect(func(value: float) -> void: ask["quantity"] = int(value))
		row.add_child(count)
		var rarity := OptionButton.new()
		for choice in RARITY_CHOICES:
			rarity.add_item(choice)
		rarity.select(int(ask["minRarity"]) + 1)
		rarity.item_selected.connect(func(at: int) -> void: ask["minRarity"] = at - 1)
		row.add_child(rarity)
		InventoryLayout.button(row, "X", _remove_wanted.bind(i))
	_add_ask.visible = _offer.asks.size() < SellOffer.MAX_ASKS
	_root.reset_size()


func _remove_wanted(at: int) -> void:
	_offer.asks.remove_at(at)
	_picker.visible = false
	_picking = -1
	_rebuild_asks()


func _open_picker(row: int) -> void:
	_picking = row
	_picker.visible = true
	_search.text = ""
	_fill_results("")
	_search.grab_focus()
	_root.reset_size()


## The catalogue's items whose names hold `query`, first PICKER_ROWS by name.
func _fill_results(query: String) -> void:
	for row in _results.get_children():
		_results.remove_child(row)
		row.queue_free()
	for item_id in matching(query, PICKER_ROWS):
		var button := InventoryLayout.button(_results, content.item_name(item_id), _pick.bind(item_id))
		button.icon = content.item_texture(item_id)
		button.add_theme_constant_override("icon_max_width", 20)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT


## Item ids whose names contain `query` (any case), sorted by name, at most `limit`.
func matching(query: String, limit: int) -> Array:
	if content == null:
		return []
	if _catalogue.is_empty():
		for item_id in content.items:
			if String(content.items[item_id].get("name", "")).strip_edges() != "":
				_catalogue.append(int(item_id))
		_catalogue.sort_custom(func(a: int, b: int) -> bool:
			return content.item_name(a).naturalnocasecmp_to(content.item_name(b)) < 0)
	var needle := query.strip_edges().to_lower()
	var found: Array = []
	for item_id in _catalogue:
		if needle == "" or content.item_name(item_id).to_lower().contains(needle):
			found.append(item_id)
			if found.size() >= limit:
				break
	return found


func _pick(item_id: int) -> void:
	if _picking >= 0 and _picking < _offer.asks.size():
		_offer.asks[_picking]["itemId"] = item_id
	_picking = -1
	_picker.visible = false
	_rebuild_asks()


func _show_error(text: String) -> void:
	_error.text = text
	_error.visible = true
	_root.reset_size()
