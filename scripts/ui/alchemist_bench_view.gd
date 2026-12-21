class_name AlchemistBenchView
extends VBoxContainer

## A store's Transmute or Rework tab: zones to drop bag items on, what it would make or cost,
## a line saying what is still wrong, and the button.
##
## The zones are ItemSlots like the forge's, so a drag from the bag lands here through the
## same gesture; the item stays in the bag and the AlchemistBench remembers its slot. Both
## ask before sending, since a transmute uses up two items and a rework spends fame.

const TRANSMUTE := "transmute"
const REWORK := "rework"
const ZONE_BASE := 3100
const ZONE_CAPTIONS := {"first": "First item", "second": "Second item", "rework": "Item"}
const TEXT_WIDTH := 420.0
const GOOD := Color(0.5, 0.9, 0.5)
const BAD := Color(1.0, 0.55, 0.45)
const WARN := Color(1.0, 0.75, 0.35)

var mode := ""
var state: RealmState
var content: GameData
var shop: ShopActions
var bench: AlchemistBench
var tooltip: ItemTooltip
var confirm: ConfirmPopup

var _zones := {}
var _outcome: Label
var _warning: Label
var _status: Label
var _button: Button
var _flash := ""
var _drawn := ""


func _init(bench_mode: String, realm_state: RealmState, game_data: GameData, shop_actions: ShopActions,
		alchemist_bench: AlchemistBench, item_tooltip: ItemTooltip, confirm_popup: ConfirmPopup) -> void:
	mode = bench_mode
	state = realm_state
	content = game_data
	shop = shop_actions
	bench = alchemist_bench
	tooltip = item_tooltip
	confirm = confirm_popup
	add_theme_constant_override("separation", 8)
	var about := _line(_about())
	about.add_theme_color_override("font_color", Color.WHITE)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	for zone in zones():
		var slot := InventoryLayout.captioned_slot(row, ZONE_BASE + AlchemistBench.ZONES.find(zone),
			ZONE_CAPTIONS[zone])
		slot.dropped.connect(_on_dropped)
		slot.secondary.connect(func(index: int, _split: bool) -> void: _clear(index))
		slot.hovered.connect(_on_hover)
		_zones[zone] = slot
	_outcome = _line("")
	_warning = _line("")
	_warning.add_theme_color_override("font_color", WARN)
	_status = _line("")
	_button = InventoryLayout.gold_button(self, "Transmute" if mode == TRANSMUTE else "Rework", _press)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER


## The zones this tab shows, in AlchemistBench's order.
func zones() -> Array:
	return ["first", "second"] if mode == TRANSMUTE else ["rework"]


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	bench.prune(state.local.inventory)
	if _key() != _drawn:
		refresh()


func _key() -> String:
	return "%d:%d:%d:%s" % [bench.version, state.local.inventory.version, state.fame.version, _flash]


func refresh() -> void:
	_drawn = _key()
	for zone in _zones:
		_zones[zone].show_from(bench.item_on(zone, state.local.inventory), content)
	var problem := _problem()
	# A rejected drop is said once, ahead of whatever else is still wrong.
	var wrong := _flash if _flash != "" else problem
	_status.text = wrong
	_status.add_theme_color_override("font_color", BAD if wrong != "" else GOOD)
	_status.visible = wrong != ""
	_outcome.text = _outcome_text()
	_warning.text = ""
	if mode == TRANSMUTE and AlchemistRules.loses_enchantments(_item("first"), _item("second")):
		_warning.text = "Crystals and gems in these items will be destroyed."
	_warning.visible = _warning.text != ""
	_button.disabled = problem != ""


func _about() -> String:
	if mode == TRANSMUTE:
		return "Combine two of the same item at the same rarity into one of the next rarity, with a new affix. Free."
	var store := state.fame.store(content)
	return TranslationServer.translate("Roll a new affix for an item. Costs %s fame plus %s per rarity above Mundane.") \
		% [Mastery.thousands(int(store.get("reworkBaseFame", 0))), Mastery.thousands(int(store.get("reworkFamePerRarity", 0)))]


func _item(zone: String) -> Dictionary:
	return bench.item_on(zone, state.local.inventory)


func _cost() -> int:
	return AlchemistRules.rework_cost(state.fame.store(content), _item("rework"))


func _problem() -> String:
	if mode == TRANSMUTE:
		return AlchemistRules.transmute_problem(_item("first"), _item("second"))
	return AlchemistRules.rework_problem(_item("rework"), _cost(), state.fame.balance)


func _outcome_text() -> String:
	if mode == TRANSMUTE:
		var first := _item("first")
		if AlchemistRules.transmute_problem(first, _item("second")) != "":
			return ""
		return TranslationServer.translate("Makes: %s with a new affix") % AlchemistRules.transmuted_name(first)
	var item := _item("rework")
	if not ForgeRules.is_equipment(item):
		return ""
	var affix := ItemCard.affix_text(item.get("attributeModifiers", []))
	return TranslationServer.translate("Affix now: %s   Cost: %s Fame") % [affix if affix != "" else tr("none"),
		Mastery.thousands(_cost())]


func _line(text: String) -> Label:
	var label := InventoryLayout.heading(self, text)
	label.custom_minimum_size.x = TEXT_WIDTH
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


static func zone_of(index: int) -> String:
	var i := index - ZONE_BASE
	return AlchemistBench.ZONES[i] if i >= 0 and i < AlchemistBench.ZONES.size() else ""


func _on_dropped(from: int, to: int) -> void:
	if shop != null:
		_flash = shop.place_on_bench(bench, zone_of(to), from)


func _clear(index: int) -> void:
	_flash = ""
	if zone_of(index) != "":
		bench.unassign(zone_of(index))


func _on_hover(index: int, over: bool) -> void:
	var item := bench.item_on(zone_of(index), state.local.inventory) if over and zone_of(index) != "" else {}
	if Inventory.holds(item):
		tooltip.show_for(item, get_global_mouse_position())
	else:
		tooltip.hide_card()


func _press() -> void:
	_flash = ""
	if shop == null or _problem() != "":
		return
	if mode == TRANSMUTE:
		var first := _item("first")
		var lose := " " + tr("Their crystals and gems are destroyed.") \
			if AlchemistRules.loses_enchantments(first, _item("second")) else ""
		confirm.request(TranslationServer.translate("Transmute two %s into one %s?") % [ServerText.of(str(first.get("name", "?"))),
			AlchemistRules.transmuted_name(first)] + lose, "Transmute",
			func() -> void: shop.transmute(bench.index_of("first"), bench.index_of("second")))
	else:
		var item := _item("rework")
		confirm.request(TranslationServer.translate("Rework %s for %s fame? Its current affix is replaced.")
			% [ServerText.of(str(item.get("name", "?"))), Mastery.thousands(_cost())], "Rework",
			func() -> void: shop.rework(bench.index_of("rework")))
