class_name FameStorePanel
extends CanvasLayer

## The fame store: what is for sale, what it costs, and what you have, in tabs.
##
## Auras (cosmetic effects drawn round the player; not status effects) have their own tab,
## with a live preview of the one under the mouse. Cosmetics holds the badges and class skins
## for sale and the dyes. Auras, badges and skins are the Wardrobe's own list, bought through
## the same /wardrobe commands. Enchanting, Keys and Other hold the rest of `fame-store.json`, cheapest
## first, each item with its icon, name, price and a Buy button that is only live when
## the balance covers it. A tab with nothing in it is left out. The balance is whatever
## the server said last, from the store or the wardrobe; a refusal arrives as a SYSTEM
## line in the chat.

const TITLE := "FAME STORE"
const ICON_PX := 32
const LIST_HEIGHT := 320.0
const WIDTH := 380.0
const AURAS := "Auras"
const COSMETICS := "Cosmetics"
const ENCHANTING := "Enchanting"
const KEYS := "Keys"
const OTHER := "Other"
const TAB_ORDER := [AURAS, COSMETICS, ENCHANTING, KEYS, OTHER]
const OWNED := Color("7be39b")

var state: RealmState
var content: GameData
var shop: ShopActions

var _root: PanelContainer
var _balance: Label
var _tab_bar: TabBar
var _list: VBoxContainer
## The item rows of the shown tab: {item_id, cost, button}.
var _rows: Array = []
## The shown tab's Wardrobe rows (Auras, badges, skins): {cost, owned, button}.
var _cosmetic_rows: Array = []
var _tooltip: ItemTooltip
var _confirm: ConfirmPopup
var _preview: AuraPreview
var _tabs: Array = []
var _tab := ""
var _drawn := -1
var _built_wardrobe := -1
var _built := false


func setup(realm_state: RealmState, game_data: GameData, shop_actions: ShopActions) -> void:
	state = realm_state
	content = game_data
	shop = shop_actions


func _ready() -> void:
	layer = 14
	visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_root = PanelContainer.new()
	_root.custom_minimum_size = Vector2(WIDTH, 0)
	centre.add_child(_root)
	var column := InventoryLayout.column(_root)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	InventoryLayout.heading(bar, TITLE).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func() -> void: state.fame.close())
	bar.add_child(close)
	_balance = InventoryLayout.heading(column, "")
	_balance.add_theme_color_override("font_color", Color(1.0, 0.85, 0.42))
	_tab_bar = TabBar.new()
	_tab_bar.tab_changed.connect(func(index: int) -> void:
		if index >= 0 and index < _tabs.size() and _tabs[index] != _tab:
			_tab = _tabs[index]
			_build())
	column.add_child(_tab_bar)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, LIST_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	_tooltip = ItemTooltip.of(state, content)
	add_child(_tooltip)
	_confirm = ConfirmPopup.new()
	add_child(_confirm)
	TouchFrame.adopt(self)


func _process(_delta: float) -> void:
	visible = state != null and state.fame.is_open and state.local.is_present()
	if not visible:
		_tooltip.hide_card()
		return
	PanelFit.shrink(_root)
	var wardrobe := state.progress.wardrobe_version
	if wardrobe != _built_wardrobe and _built_wardrobe >= 0 and state.progress.wardrobe_fame > 0:
		# A wardrobe purchase spends the same account fame.
		state.fame.balance = state.progress.wardrobe_fame
		state.fame.version += 1
	# Content can land after the panel is built; the rows wait for it.
	if not _built or wardrobe != _built_wardrobe:
		_build()
	if state.fame.version != _drawn:
		refresh()
	if _tooltip.visible:
		_tooltip.follow(_root.get_global_mouse_position())


func refresh() -> void:
	_drawn = state.fame.version
	_balance.text = "Your fame: %s" % Mastery.thousands(state.fame.balance)
	for row in _rows:
		row["button"].disabled = not state.fame.can_afford(row["cost"])
	for row in _cosmetic_rows:
		row["button"].disabled = row["owned"] or not state.fame.can_afford(row["cost"])


func captures_mouse() -> bool:
	return visible and _root.get_global_rect().has_point(_root.get_global_mouse_position())


## Which tab a catalogue item sits in, by its category (and a key by its name).
static func tab_for(definition: Dictionary) -> String:
	var category := String(definition.get("category", "")).to_lower()
	if category in ["dye", "skin"]:
		return COSMETICS
	if category in ["crystal", "gem", "gemstone", "essence", "enchant"]:
		return ENCHANTING
	if String(definition.get("name", "")).ends_with(" Key"):
		return KEYS
	return OTHER


func _items_by_tab() -> Dictionary:
	var out := {}
	for entry in FameStore.catalogue(content):
		var tab := tab_for(content.item_definition(entry[0]))
		if not out.has(tab):
			out[tab] = []
		out[tab].append(entry)
	return out


func _for_sale(rows: Array) -> Array:
	return rows.filter(func(row: Dictionary) -> bool: return int(row.get("cost", 0)) > 0)


func _build() -> void:
	_built_wardrobe = state.progress.wardrobe_version
	var items := _items_by_tab()
	var auras := not _aura_rows().is_empty()
	var cosmetics := not (_for_sale(state.progress.badges).is_empty() and _for_sale(state.progress.skins).is_empty())
	_tabs = TAB_ORDER.filter(func(tab: String) -> bool:
		return items.has(tab) or (tab == COSMETICS and cosmetics) or (tab == AURAS and auras))
	_built = not _tabs.is_empty()
	if not _tabs.has(_tab):
		_tab = _tabs[0] if not _tabs.is_empty() else ""
	while _tab_bar.tab_count > 0:
		_tab_bar.remove_tab(0)
	for tab in _tabs:
		_tab_bar.add_tab(tab)
	if not _tabs.is_empty():
		_tab_bar.set_block_signals(true)
		_tab_bar.current_tab = _tabs.find(_tab)
		_tab_bar.set_block_signals(false)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_cosmetic_rows.clear()
	_preview = null
	if _tab == AURAS:
		_build_auras()
	elif _tab == COSMETICS:
		_build_cosmetics(items.get(COSMETICS, []))
	else:
		for entry in items.get(_tab, []):
			_item_row(entry)
	_drawn = -1


func _aura_rows() -> Array:
	return _for_sale(state.progress.auras).filter(func(row: Dictionary) -> bool:
		return not content.cosmetic_effect(int(row.get("id", 0))).is_empty())


func _build_auras() -> void:
	var auras := _aura_rows()
	if not auras.is_empty():
		_preview = AuraPreview.new()
		_preview.custom_minimum_size = Vector2(0, 110)
		_preview.setup(content, [int(auras[0].get("id", 0))])
		var class_id := state.local.class_id
		var skin_id := state.progress.worn_skin
		_preview.body_frames = func(clock: float) -> Texture2D:
			return content.classes_art.frame(class_id, "walk", "side", int(clock / 0.18), 0, skin_id)
		_list.add_child(_preview)
		for row in auras:
			var aura_id := int(row.get("id", 0))
			var effect := content.cosmetic_effect(aura_id)
			var icon := CosmeticEffects.icon_for(effect)
			var name := String(effect.get("name", "Aura %d" % aura_id))
			var line := _wardrobe_row(icon[0], icon[1], name, String(effect.get("description", "")), row,
				"buyaura %d" % aura_id, "the %s Aura" % name)
			line.mouse_entered.connect(func() -> void:
				if _preview != null and _preview.effect_ids != [aura_id]:
					_preview.effects.clear()
					_preview.effect_ids = [aura_id])


func _build_cosmetics(dyes: Array) -> void:
	var badges := _for_sale(state.progress.badges)
	if not badges.is_empty():
		_section("Badges")
		for row in badges:
			var badge_id := int(row.get("id", 0))
			var name := String(content.library.badges.get(badge_id, {}).get("name", "Badge %d" % badge_id))
			_wardrobe_row(content.badge_texture(badge_id), Color.WHITE, name, "Worn beside your name.", row,
				"buybadge %d" % badge_id, "the %s badge" % name)
	var skins := _for_sale(state.progress.skins).filter(func(row: Dictionary) -> bool:
		return not content.library.skins.get(int(row.get("id", 0)), {}).is_empty())
	if not skins.is_empty():
		_section("Skins")
		for row in skins:
			var skin_id := int(row.get("id", 0))
			var class_id := int(row.get("classId", 0))
			var name := String(content.library.skins[skin_id].get("objectName", "Skin %d" % skin_id))
			_wardrobe_row(content.classes_art.frame(class_id, "idle", "front", 0, 0, skin_id), Color.WHITE, name,
				"For the %s." % content.classes_art.display_name(class_id), row, "buyskin %d" % skin_id, name)
	if not dyes.is_empty():
		_section("Dyes")
		for entry in dyes:
			_item_row(entry)


func _section(title: String) -> void:
	var label := InventoryLayout.heading(_list, title)
	label.add_theme_color_override("font_color", PlayerHud.GOLD)


func _icon(texture: Texture2D, tint: Color) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(ICON_PX, ICON_PX)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = texture
	icon.modulate = tint
	return icon


## An Aura, badge or skin: bought through the Wardrobe's command, after a confirm.
func _wardrobe_row(texture: Texture2D, tint: Color, name: String, blurb: String, row: Dictionary,
		command: String, what: String) -> HBoxContainer:
	var cost := int(row.get("cost", 0))
	var owned := bool(row.get("owned", false))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	line.tooltip_text = blurb
	_list.add_child(line)
	line.add_child(_icon(texture, tint))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(words)
	InventoryLayout.heading(words, name).add_theme_color_override("font_color", Color.WHITE)
	var price := InventoryLayout.heading(words, "Owned" if owned else "%s Fame" % Mastery.thousands(cost))
	if owned:
		price.add_theme_color_override("font_color", OWNED)
	var button := Button.new()
	button.text = "Owned" if owned else "Buy"
	button.pressed.connect(func() -> void:
		_confirm.request("Buy %s for %s fame?" % [what, Mastery.thousands(cost)], "Buy", func() -> void:
			if shop != null and shop.client != null and shop.client.is_in_game():
				shop.client.send_server_command("/wardrobe %s" % command)))
	line.add_child(button)
	_cosmetic_rows.append({"cost": cost, "owned": owned, "button": button})
	return line


func _item_row(entry: Array) -> void:
	var item_id: int = entry[0]
	var definition := content.item_definition(item_id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_entered.connect(func() -> void:
		_tooltip.show_for(definition, _root.get_global_mouse_position()))
	row.mouse_exited.connect(_tooltip.hide_card)
	_list.add_child(row)
	row.add_child(_icon(content.item_texture(item_id), Color.WHITE))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	InventoryLayout.heading(words, str(definition.get("name", "Item %d" % item_id))) \
		.add_theme_color_override("font_color", Color.WHITE)
	InventoryLayout.heading(words, "%s Fame" % Mastery.thousands(entry[1]))
	var button := Button.new()
	button.text = "Buy"
	button.pressed.connect(func() -> void: if shop != null: shop.buy(item_id))
	row.add_child(button)
	_rows.append({"item_id": item_id, "cost": entry[1], "button": button})
