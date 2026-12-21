class_name FameStorePanel
extends CanvasLayer

## A store from `stores.json` -- the Fame Store, the Alchemist -- titled with its name: what
## is for sale, what it costs, and what you have, in tabs.
##
## Cosmetics has a subtab per kind: class skins, dyes, Auras (cosmetic effects drawn round
## the player; not status effects) and badges, the Auras with a live preview beside the list
## of the one under the mouse. Auras, skins and badges are the Wardrobe's own list, bought
## through the same /wardrobe commands, and only a store marked `wardrobe` offers them.
## Keys and Enchanting hold the rest of the store's items, cheapest first, each item with
## its icon, name, price ("Free" at 0) and a Buy button that is only live when the balance
## covers it; Other catches an item that fits neither. A tab with nothing in it is left out.
## A store marked `transmute` or `rework` (the Alchemist) also has that tab, where bag items
## are dropped to combine or re-roll (AlchemistBenchView).
## The balance is whatever the server said last, from the store or the wardrobe; a refusal
## arrives as a SYSTEM line in the chat.

const ICON_PX := 32
const LIST_HEIGHT := 360.0
const WIDTH := 640.0
const PREVIEW_SIDE := 200.0
const PREVIEW_HINT := "Point at an Aura to preview it"
## A skin's close-up in the preview: the body this many times its world size.
const SKIN_CLOSE_UP := 2.2
## The close-up turns the skin to each side in turn: it walks, then swings once.
const SKIN_WALK_SECONDS := 1.6
const SKIN_SWING_SECONDS := 0.8
const SKIN_FACINGS := ["front", "side", "back"]
## The attack clip for each facing (a swing toward the viewer is "down").
const SKIN_SWINGS := {"front": "down", "side": "side", "back": "up"}
const COSMETICS := "Cosmetics"
const KEYS := "Keys"
const ENCHANTING := "Enchanting"
const OTHER := "Other"
const TRANSMUTE := "Transmute"
const REWORK := "Rework"
const TAB_ORDER := [COSMETICS, KEYS, ENCHANTING, OTHER, TRANSMUTE, REWORK]
const SKINS := "Skins"
const DYES := "Dyes"
const AURAS := "Auras"
const BADGES := "Badges"
const COSMETIC_ORDER := [SKINS, DYES, AURAS, BADGES]
const OWNED := Color("7be39b")

var state: RealmState
var content: GameData
var shop: ShopActions

var _root: PanelContainer
var _title: Label
var _balance: Label
var _tab_bar: TabBar
## The Cosmetics tab's own tabs, one per kind of cosmetic.
var _sub_bar: TabBar
var _list: VBoxContainer
## The item rows of the shown tab: {item_id, cost, button}.
var _rows: Array = []
## The shown tab's Wardrobe rows (Auras, badges, skins): {cost, owned, button}.
var _cosmetic_rows: Array = []
var _tooltip: ItemTooltip
var _confirm: ConfirmPopup
## The bag slots on the Transmute and Rework tabs; let go when the store closes.
var _bench := AlchemistBench.new()
## Beside the list on a tab with Auras, so it stays in view however far the list scrolls.
var _preview_pane: VBoxContainer
var _preview: AuraPreview
var _preview_name: Label
var _tabs: Array = []
var _tab := ""
var _subs: Array = []
var _sub := ""
var _drawn := -1
var _built_wardrobe := -1
var _built_store := ""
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
	_root = InventoryLayout.DropSink.new()
	_root.custom_minimum_size = Vector2(WIDTH, 0)
	centre.add_child(_root)
	var column := InventoryLayout.column(_root)
	var bar := HBoxContainer.new()
	column.add_child(bar)
	_title = InventoryLayout.heading(bar, "")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	_sub_bar = TabBar.new()
	_sub_bar.visible = false
	_sub_bar.tab_changed.connect(func(index: int) -> void:
		if index >= 0 and index < _subs.size() and _subs[index] != _sub:
			_sub = _subs[index]
			_build())
	column.add_child(_sub_bar)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	column.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, LIST_HEIGHT)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)
	_preview_pane = VBoxContainer.new()
	_preview_pane.visible = false
	body.add_child(_preview_pane)
	_preview = AuraPreview.new()
	_preview.custom_minimum_size = Vector2(PREVIEW_SIDE, PREVIEW_SIDE)
	_preview_pane.add_child(_preview)
	_preview_name = InventoryLayout.heading(_preview_pane, PREVIEW_HINT)
	_preview_name.custom_minimum_size = Vector2(PREVIEW_SIDE, 0)
	_preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip = ItemTooltip.of(state, content)
	add_child(_tooltip)
	_confirm = ConfirmPopup.new()
	add_child(_confirm)
	TouchFrame.adopt(self)


func _process(_delta: float) -> void:
	visible = state != null and state.fame.is_open and state.local.is_present()
	# The preview is kept, not rebuilt, so it idles itself whenever it can't be seen.
	_preview.set_process(visible and _preview_pane.visible)
	if not visible:
		_tooltip.hide_card()
		if not _bench.is_empty():
			_bench.clear()
		return
	PanelFit.shrink(_root)
	var wardrobe := state.progress.wardrobe_version
	if wardrobe != _built_wardrobe and _built_wardrobe >= 0 and state.progress.wardrobe_fame > 0:
		# A wardrobe purchase spends the same account fame.
		state.fame.balance = state.progress.wardrobe_fame
		state.fame.version += 1
	# Content can land after the panel is built; the rows wait for it.
	if not _built or wardrobe != _built_wardrobe or state.fame.store_id != _built_store:
		_build()
	if state.fame.version != _drawn:
		refresh()
	if _tooltip.visible:
		_tooltip.follow(_root.get_global_mouse_position())


func refresh() -> void:
	_drawn = state.fame.version
	_balance.text = tr("Your fame: %s") % Mastery.thousands(state.fame.balance)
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
	for entry in FameStore.catalogue(content, state.fame.store_id):
		var tab := tab_for(content.item_definition(entry[0]))
		if not out.has(tab):
			out[tab] = []
		out[tab].append(entry)
	return out


func _for_sale(rows: Array) -> Array:
	return rows.filter(func(row: Dictionary) -> bool: return int(row.get("cost", 0)) > 0)


func _build() -> void:
	_built_wardrobe = state.progress.wardrobe_version
	_built_store = state.fame.store_id
	var store := state.fame.store(content)
	_title.text = ServerText.of(String(store.get("name", ""))).to_upper()
	var items := _items_by_tab()
	var cosmetics := _cosmetics(items.get(COSMETICS, []), bool(store.get("wardrobe", false)))
	var tabs := TAB_ORDER.filter(func(tab: String) -> bool: return _shows(tab, items, cosmetics, store))
	_built = not tabs.is_empty()
	_tab = _kept(tabs, _tab)
	_tabs = _lay_out(_tab_bar, _tabs, tabs, _tab)
	var subs := COSMETIC_ORDER.filter(func(sub: String) -> bool: return cosmetics.has(sub))
	_sub = _kept(subs, _sub)
	_subs = _lay_out(_sub_bar, _subs, subs, _sub)
	_sub_bar.visible = _tab == COSMETICS
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	_cosmetic_rows.clear()
	_preview_pane.visible = false
	if _tab == COSMETICS:
		_build_cosmetic(_sub, cosmetics.get(_sub, []))
	elif _tab == TRANSMUTE or _tab == REWORK:
		_list.add_child(AlchemistBenchView.new(AlchemistBenchView.TRANSMUTE if _tab == TRANSMUTE
			else AlchemistBenchView.REWORK, state, content, shop, _bench, _tooltip, _confirm))
	else:
		for entry in items.get(_tab, []):
			_item_row(entry)
	_drawn = -1


## Whether the store has anything on a tab: its items, its cosmetics, or the service it offers.
static func _shows(tab: String, items: Dictionary, cosmetics: Dictionary, store: Dictionary) -> bool:
	match tab:
		COSMETICS:
			return not cosmetics.is_empty()
		TRANSMUTE:
			return AlchemistRules.offers_transmute(store)
		REWORK:
			return AlchemistRules.offers_rework(store)
	return items.has(tab)


## The shown tab while it is still there, else the first.
static func _kept(tabs: Array, shown: String) -> String:
	if tabs.has(shown):
		return shown
	return tabs[0] if not tabs.is_empty() else ""


## Puts `tabs` on the bar with `current` picked, and returns them. Only a changed set is laid
## out again, and silently: removing tabs moves the current one, and its tab_changed would
## switch the store to whichever tab slid under it.
static func _lay_out(bar: TabBar, shown: Array, tabs: Array, current: String) -> Array:
	bar.set_block_signals(true)
	if tabs != shown:
		bar.clear_tabs()
		for tab in tabs:
			bar.add_tab(tab)
	if not tabs.is_empty():
		bar.current_tab = tabs.find(current)
	bar.set_block_signals(false)
	return tabs


## Each kind of cosmetic for sale, by its subtab; a kind with none for sale is left out. Only
## a store with the wardrobe sells skins, Auras and badges.
func _cosmetics(dyes: Array, wardrobe: bool) -> Dictionary:
	var kinds := {DYES: dyes}
	if wardrobe:
		kinds[SKINS] = content.library.sorted_skins(_for_sale(state.progress.skins).filter(
			func(row: Dictionary) -> bool: return not content.library.skins.get(int(row.get("id", 0)), {}).is_empty()))
		kinds[AURAS] = _aura_rows()
		kinds[BADGES] = _for_sale(state.progress.badges)
	var out := {}
	for kind in kinds:
		if not kinds[kind].is_empty():
			out[kind] = kinds[kind]
	return out


func _aura_rows() -> Array:
	return _for_sale(state.progress.auras).filter(func(row: Dictionary) -> bool:
		return not content.cosmetic_effect(int(row.get("id", 0))).is_empty())


## The Auras for sale, and the preview beside the list showing the first until another is pointed at.
func _build_auras(auras: Array) -> void:
	_preview_pane.visible = true
	_preview.setup(content, [])
	_preview.body_scale = 1.0
	var class_id := state.local.class_id
	var skin_id := state.progress.worn_skin
	_preview.body_frames = func(clock: float) -> Texture2D:
		return content.classes_art.frame(class_id, "walk", "side", int(clock / 0.18), 0, skin_id)
	for row in auras:
		var aura_id := int(row.get("id", 0))
		var effect := content.cosmetic_effect(aura_id)
		var icon := CosmeticEffects.icon_for(effect)
		var name := String(effect.get("name", tr("Aura %d") % aura_id))
		var line := _wardrobe_row(icon[0], icon[1], name, String(effect.get("description", "")), row,
			"buyaura %d" % aura_id, tr("the %s Aura") % name)
		line.mouse_entered.connect(_show_aura.bind(aura_id, name))
	var first := int(auras[0].get("id", 0))
	_show_aura(first, String(content.cosmetic_effect(first).get("name", tr("Aura %d") % first)))


func _show_aura(aura_id: int, name: String) -> void:
	_preview_name.text = name
	if _preview.effect_ids != [aura_id]:
		_preview.effects.clear()
		_preview.effect_ids = [aura_id]


## The skins for sale, and a close-up beside the list walking the one pointed at (the first
## until another is).
func _build_skins(skins: Array) -> void:
	_preview_pane.visible = true
	_preview.setup(content, [])
	_preview.effects.clear()
	_preview.body_scale = SKIN_CLOSE_UP
	for row in skins:
		var skin_id := int(row.get("id", 0))
		var class_id := int(row.get("classId", 0))
		var name := String(content.library.skins[skin_id].get("objectName", tr("Skin %d") % skin_id))
		var line := _wardrobe_row(content.classes_art.frame(class_id, "idle", "front", 0, 0, skin_id), Color.WHITE,
			name, tr("For the %s.") % content.classes_art.display_name(class_id), row, "buyskin %d" % skin_id, name)
		line.mouse_entered.connect(_show_skin.bind(class_id, skin_id, name))
	var first: Dictionary = skins[0]
	var first_id := int(first.get("id", 0))
	_show_skin(int(first.get("classId", 0)), first_id,
		String(content.library.skins[first_id].get("objectName", tr("Skin %d") % first_id)))


func _show_skin(class_id: int, skin_id: int, name: String) -> void:
	_preview_name.text = name
	_preview.body_frames = func(clock: float) -> Texture2D:
		var turn := SKIN_WALK_SECONDS + SKIN_SWING_SECONDS
		var facing: String = SKIN_FACINGS[int(clock / turn) % SKIN_FACINGS.size()]
		var into := fmod(clock, turn) - SKIN_WALK_SECONDS
		if into < 0.0:
			return content.classes_art.frame(class_id, "walk", facing, int(clock / 0.18), 0, skin_id)
		return content.classes_art.frame(class_id, "attack", SKIN_SWINGS[facing], int(into / 0.2), 0, skin_id)


func _build_cosmetic(kind: String, rows: Array) -> void:
	match kind:
		SKINS:
			_build_skins(rows)
		DYES:
			for entry in rows:
				_item_row(entry)
		AURAS:
			_build_auras(rows)
		BADGES:
			for row in rows:
				var badge_id := int(row.get("id", 0))
				var name := String(content.library.badges.get(badge_id, {}).get("name", tr("Badge %d") % badge_id))
				_wardrobe_row(content.badge_texture(badge_id), Color.WHITE, name, "Worn beside your name.", row,
					"buybadge %d" % badge_id, tr("the %s badge") % name)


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
	var price := InventoryLayout.heading(words, "Owned" if owned else tr("%s Fame") % Mastery.thousands(cost))
	if owned:
		price.add_theme_color_override("font_color", OWNED)
	var button := Button.new()
	button.text = "Owned" if owned else "Buy"
	button.pressed.connect(func() -> void:
		_confirm.request(tr("Buy %s for %s fame?") % [what, Mastery.thousands(cost)], "Buy", func() -> void:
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
	InventoryLayout.heading(words, str(definition.get("name", tr("Item %d") % item_id))) \
		.add_theme_color_override("font_color", Color.WHITE)
	InventoryLayout.heading(words, tr("Free") if entry[1] == 0 else tr("%s Fame") % Mastery.thousands(entry[1]))
	var button := Button.new()
	button.text = "Buy"
	button.pressed.connect(func() -> void: if shop != null: shop.buy(item_id))
	row.add_child(button)
	_rows.append({"item_id": item_id, "cost": entry[1], "button": button})
