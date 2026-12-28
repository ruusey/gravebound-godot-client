class_name CompanionPanel
extends CanvasLayer

## Manage your AI party: the companions that fight alongside you when you are
## not in a live player party. Opened from the top-left Party menu button.
##
## One card per owned companion: rename, summon/recall, delete (with a
## confirmation), five equipment cells you drag bag items onto (double-click to
## unequip), and a skill-point row per class ability. You may own several but only
## ONE deploys at a time, summoned on a cooldown; the HUD shows the timer. Every
## change is one CompanionActionPacket to the server, which answers with a fresh
## roster (CompanionRosterPacket) — so the panel only ever rebuilds from
## state.companions, never from local guesses.

# Master client kill switch for the AI companion UI. Defaults ON; set to false
# to hide it (the Companions menu button is never added, so the panel becomes
# unreachable).
const ENABLED := true

const TITLE_COLOUR := Color(1.0, 0.85, 0.42)
const MUTED := Color(0.6, 0.6, 0.65)
const SELECTED_TINT := Color(1.35, 1.25, 0.7)
const DEPLOYED_TINT := Color(0.7, 1.3, 0.8)
const CAPTIONS := ["Wpn", "Arm", "Gnt", "Bts", "Rng"]
const STATS := ["hp", "mp", "def", "str", "spd", "dex", "vit", "wis"]

var state: RealmState
var content: GameData
var actions: CompanionActions
var shown := false

var _root: PanelContainer
var _title: Label
var _header: HBoxContainer
var _scroll: ScrollContainer
var _body: VBoxContainer
var _new_row: HBoxContainer
var _buy_row: HBoxContainer
var _picker: OptionButton
var _class_preview: VBoxContainer
var _cards_box: VBoxContainer
var _status: Label
var _drawn := -1
var _typing := false
var _tooltip: ItemTooltip
var _confirm: ConfirmPopup


func setup(realm_state: RealmState, game_data: GameData, companion_actions: CompanionActions) -> void:
	state = realm_state
	content = game_data
	actions = companion_actions


func _ready() -> void:
	layer = 13
	visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	# A drop that misses a target inside the panel is a change of mind, not a throw.
	_root = InventoryLayout.DropSink.new()
	_root.custom_minimum_size = Vector2(340, 0)
	centre.add_child(_root)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_root.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	# Header is PINNED (outside the scroll) so Close is always reachable, however
	# many companions push the body past the screen.
	_header = HBoxContainer.new()
	column.add_child(_header)
	_title = _line(_header, "Companion", 16, TITLE_COLOUR)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Last-resort unstick: yank the deployed companion to your side.
	InventoryLayout.button(_header, "Fetch", func() -> void: if actions != null: actions.summon_all())
	InventoryLayout.button(_header, "Close", close)
	# Live summon status (cooldown / time deployed), pinned under the header.
	_status = _line(column, "", 12, MUTED)

	# Everything below the header scrolls; its height is capped to the viewport in
	# _process so the panel adapts to any size/orientation instead of overflowing.
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 8)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)

	_new_row = HBoxContainer.new()
	_new_row.add_theme_constant_override("separation", 6)
	_body.add_child(_new_row)
	_line(_new_row, "New:", 12, MUTED)
	# Filled lazily in _process once shown — the class catalog loads from the data
	# service after login, so it is empty here at build time.
	_picker = OptionButton.new()
	_picker.item_selected.connect(func(_index: int) -> void: _show_class_preview())
	_new_row.add_child(_picker)
	InventoryLayout.button(_new_row, "Create", _on_create)
	# The picked class's kit, so a player with one character can see what another does.
	_class_preview = VBoxContainer.new()
	_class_preview.add_theme_constant_override("separation", 2)
	_body.add_child(_class_preview)

	# Expand the owned/bench capacity with fame (server validates fame + the 20 cap).
	_buy_row = HBoxContainer.new()
	_buy_row.add_theme_constant_override("separation", 6)
	_body.add_child(_buy_row)
	InventoryLayout.button(_buy_row, "Buy companion slot (20,000 fame)",
		func() -> void: if actions != null: actions.buy_slot())

	_cards_box = VBoxContainer.new()
	_cards_box.add_theme_constant_override("separation", 10)
	_body.add_child(_cards_box)

	# Hover card for companion gear + backpack items (reuses the inventory tooltip).
	_tooltip = ItemTooltip.of(state, content)
	add_child(_tooltip)
	# Confirmation for the destructive delete ('X') on a companion card.
	_confirm = ConfirmPopup.new()
	add_child(_confirm)
	TouchFrame.adopt(self)


func _process(_delta: float) -> void:
	visible = state != null and content != null and shown and state.local.is_present()
	if not visible:
		if _tooltip != null:
			_tooltip.hide_card()
		return
	_fit_to_viewport()
	if state.companions.version != _drawn:
		_rebuild()
	_update_status()


## Live summon readout, refreshed every frame from the server's epoch deadlines.
func _update_status() -> void:
	var c := state.companions
	if c.is_deployed():
		if c.deploy_never_expires():
			_status.text = "Deployed in the Nexus - no time limit here"
		else:
			_status.text = tr("Deployed - %s until it returns home") % CompanionState.clock_text(c.deployed_remaining_ms())
	elif not c.summon_ready():
		_status.text = tr("Summon cooldown - ready in %s") % CompanionState.clock_text(c.summon_cooldown_remaining_ms())
	else:
		_status.text = "Summon ready (press C)"



## Keep the panel inside the screen on any size/orientation: cap the width to the
## viewport (centered), and cap the scrolling body to the room left under the
## pinned header. Short rosters size to content (no scrollbar); tall ones scroll.
func _fit_to_viewport() -> void:
	var vp := TouchScale.view_size(_root)
	var m := 12.0
	_root.custom_minimum_size.x = clampf(vp.x - 2.0 * m, 200.0, 380.0)
	# Everything around the scroll (header, status, margins) stays; the scroll gets the rest.
	var around := _root.get_combined_minimum_size().y - _scroll.custom_minimum_size.y
	var avail := maxf(vp.y - 2.0 * m - around, 120.0)
	_scroll.custom_minimum_size.y = minf(_body.get_combined_minimum_size().y, avail)


## Fill the class dropdown from the content catalog, excluding classes already on
## the team (your own class + each companion's) so no two members share a class.
## Called lazily (character-classes.json loads from the data service after login)
## and again on every roster change, since the taken-class set shifts.
func _populate_picker() -> void:
	if content == null:
		return
	var taken := {}
	taken[int(state.local.class_id)] = true
	for c in state.companions.roster:
		taken[int(c.get("characterClass", -1))] = true
	var prev := _picker.get_selected_id()
	_picker.clear()
	# Show every class; grey out (disable) the ones already on the team so the
	# player can see what's unavailable rather than wondering where it went.
	var first_available := -1
	for class_id in content.classes_art.class_ids():
		var cid := int(class_id)
		var idx := _picker.item_count
		_picker.add_item(content.classes_art.display_name(cid))
		_picker.set_item_id(idx, cid)
		if taken.has(cid):
			_picker.set_item_disabled(idx, true)
		elif first_available < 0:
			first_available = idx
	# Keep the prior pick if it's still selectable, else the first available class.
	var prev_idx := _picker.get_item_index(prev) if prev >= 0 else -1
	if prev_idx >= 0 and not _picker.is_item_disabled(prev_idx):
		_picker.select(prev_idx)
	elif first_available >= 0:
		_picker.select(first_available)
	_show_class_preview()


## The picked class's passive and three abilities, each hoverable for its full card.
func _show_class_preview() -> void:
	for child in _class_preview.get_children():
		child.queue_free()
	var class_id := _picker.get_selected_id()
	if class_id < 0 or content == null:
		return
	var passive := content.abilities.passive(class_id)
	if not passive.is_empty():
		_preview_line(tr("Passive: %s") % str(passive.get("name", "")),
			AbilityDescriber.passive_lines(content.abilities, class_id))
	for slot in AbilityCatalog.SLOTS:
		var ability_id := content.abilities.hotbar_id(class_id, slot)
		var definition := content.abilities.ability(ability_id)
		if definition.is_empty():
			continue
		_preview_line("%d: %s" % [slot + 1, str(definition.get("name", ""))],
			AbilityDescriber.ability_lines(content.abilities, ability_id, 0, {}, tr("Ability %d") % (slot + 1)))


func _preview_line(text: String, card: Array) -> void:
	var label := _line(_class_preview, text, 11, MUTED)
	_hover_card(label, card)


## Show `card` (ItemTooltip lines) while the mouse is over `control`, or on a
## tap -- a touchscreen has no hover.
func _hover_card(control: Control, card: Array) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_PASS
	var show_card := func() -> void:
		if _tooltip != null and not card.is_empty():
			_tooltip.show_lines(card, _pointer())
	control.mouse_entered.connect(show_card)
	control.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			show_card.call())
	control.mouse_exited.connect(func() -> void:
		if _tooltip != null:
			_tooltip.hide_card())


## The pointer in this layer's own (possibly scaled) points.
func _pointer() -> Vector2:
	return _root.get_global_mouse_position()


func toggle() -> void:
	shown = not shown
	# Force a rebuild on open so the picker reflects the current taken-class set
	# even if the roster version hasn't changed since last time.
	if shown:
		_drawn = -1


func close() -> void:
	shown = false


## Pick which companion the summon hotkey (C) targets; re-tint the cards.
func _select(uuid: String) -> void:
	if uuid != "" and state.companions.selected_uuid != uuid:
		state.companions.selected_uuid = uuid
		_drawn = -1


func is_typing() -> bool:
	return visible and _typing


func captures_mouse() -> bool:
	return visible and _root.get_global_rect().has_point(_root.get_global_mouse_position())


func _on_create() -> void:
	if state.companions.count() >= state.companions.owned_cap:
		return
	var cid := _picker.get_selected_id()
	# -1 when every class is taken (nothing selectable); server also rejects dupes.
	if cid < 0:
		return
	actions.create(cid)


func _rebuild() -> void:
	_drawn = state.companions.version
	var roster := state.companions.roster
	var cap := state.companions.owned_cap
	_title.text = tr("Companion  (%d/%d owned)") % [roster.size(), cap]
	# Taken-class set changes with the roster, so refresh the picker here.
	_populate_picker()
	_new_row.visible = roster.size() < cap
	_class_preview.visible = _new_row.visible
	# Offer the buy button whenever the bench can still grow.
	_buy_row.visible = cap < CompanionState.MAX_OWNED_CAP
	for child in _cards_box.get_children():
		child.queue_free()
	for companion in roster:
		_cards_box.add_child(_card(companion))


func _card(companion: Dictionary) -> Control:
	var uuid := str(companion.get("companionUuid", ""))
	var class_id := int(companion.get("characterClass", 0))
	var is_deployed := uuid == state.companions.deployed_uuid and uuid != ""
	var is_selected := uuid == state.companions.target_uuid()
	var frame := PanelContainer.new()
	# Tint the card so the deployed one (green) and the hotkey target (gold) read at a glance.
	if is_deployed:
		frame.self_modulate = DEPLOYED_TINT
	elif is_selected:
		frame.self_modulate = SELECTED_TINT
	# Clicking anywhere on the card picks it as the C-summon target.
	frame.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_select(uuid))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	frame.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 6)
	box.add_child(controls)
	var name_edit := LineEdit.new()
	name_edit.text = str(companion.get("companionName", "Companion"))
	name_edit.max_length = 16
	name_edit.custom_minimum_size.x = 120
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.focus_entered.connect(func() -> void: _typing = true)
	name_edit.focus_exited.connect(func() -> void: _typing = false)
	name_edit.text_submitted.connect(func(text: String) -> void: actions.rename(uuid, text))
	head.add_child(name_edit)
	# Summon-hotkey marker. The companion C currently deploys shows a gold [C] badge;
	# any other shows a "Set C" button that claims the hotkey WITHOUT summoning — so with
	# several banked you choose which one C sends out.
	InventoryLayout.button(head, "Rename", func() -> void: actions.rename(uuid, name_edit.text))
	_line(head, content.classes_art.display_name(class_id), 12, MUTED)
	if is_selected:
		_line(controls, "[C]", 13, TITLE_COLOUR)
	else:
		var set_hotkey := InventoryLayout.button(controls, "Set C", func() -> void: _select(uuid))
		set_hotkey.tooltip_text = "Make the C key summon this companion"
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(spacer)
	# One companion deploys at a time: this is Recall for the deployed one, Summon
	# for any other. The server enforces the swap cooldown and floats a "ready in Xs"
	# message if it's not time yet.
	var deploy_text := "Recall" if is_deployed else "Summon"
	InventoryLayout.button(controls, deploy_text,
		func() -> void:
			_select(uuid)
			if is_deployed: actions.recall(uuid)
			else: actions.deploy(uuid))
	# Delete is destructive (a companion is gear + invested skill points) — confirm first.
	var display_name := str(companion.get("companionName", "this companion"))
	InventoryLayout.button(controls, "Delete", func() -> void:
		_confirm.request(tr("Delete %s? This permanently removes the companion, its gear and skill points.") % display_name,
			"Delete", func() -> void: actions.delete(uuid)))

	_stats_row(box, companion, uuid, class_id)
	_gear_row(box, companion, uuid)
	_backpack_grid(box, companion, uuid)
	_skills(box, companion, uuid, class_id)
	return frame


## Five equipment cells. A bag item dropped on one equips it; double-click unequips.
func _gear_row(into: Container, companion: Dictionary, uuid: String) -> void:
	var by_slot := {}
	for item in companion.get("items", []):
		by_slot[int(item.get("slotIdx", -1))] = item
	var row := HBoxContainer.new()
	into.add_child(row)
	for i in 5:
		var cell := VBoxContainer.new()
		var slot := CompanionEquipSlot.new(i, true)
		var equipped: Dictionary = by_slot.get(i, {})
		slot.show_from(equipped, content)
		slot.dropped.connect(func(from_index: int, _to: int) -> void: actions.equip(uuid, from_index, i))
		slot.activated.connect(func(_index: int) -> void: actions.unequip(uuid, i))
		slot.hovered.connect(func(_index: int, over: bool) -> void: _hover_item(equipped, over))
		cell.add_child(slot)
		InventoryLayout.heading(cell, CAPTIONS[i]).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(cell)


## The companion's stats against its class caps: a maxed stat in gold, any other
## as "N/max (+left)", with a maxed count. The companion's saved stats are its base
## (no gear), which is what the caps judge -- the same rule as PlayerHud.maxed.
func _stats_row(into: Container, companion: Dictionary, uuid: String, class_id: int) -> void:
	var stats: Dictionary = companion.get("stats", {})
	var caps: Dictionary = content.library.classes.get(class_id, {}).get("maxStats", {})
	var maxed_count := 0
	for stat in STATS:
		if PlayerHud.maxed(stats, caps, stat):
			maxed_count += 1
	_line(into, tr("Stats  (%d/%d maxed)") % [maxed_count, STATS.size()], 11, MUTED)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	into.add_child(grid)
	for stat in STATS:
		var value := int(stats.get(stat, 0))
		if PlayerHud.maxed(stats, caps, stat):
			_line(grid, "%s %d" % [stat.to_upper(), value], 11, PlayerHud.GOLD)
		elif caps.has(stat):
			var cap := int(caps[stat])
			_line(grid, "%s %d/%d (+%d)" % [stat.to_upper(), value, cap, cap - value], 11, Color.WHITE)
		else:
			_line(grid, "%s %d" % [stat.to_upper(), value], 11, Color.WHITE)
	# A real, highlighted drop box below the stats -- dragging onto a line of text
	# wasn't discoverable, so give the potion an obvious target.
	var drop := CompanionStatDrop.new()
	drop.setup(func(bag_slot: int) -> void: actions.consume_potion(uuid, bag_slot), _holds_stat_potion)
	into.add_child(drop)


func _holds_stat_potion(bag_slot: int) -> bool:
	var item := state.local.inventory.item_at(bag_slot)
	return Inventory.holds(item) \
		and CompanionStatDrop.is_stat_potion(content.item_definition(int(item.get("itemId", -1))))


## Items the companion auto-looted (untiered gear + potions it couldn't use).
## Hover for details; double-click a cell to pull it back into your bag.
func _backpack_grid(into: Container, companion: Dictionary, uuid: String) -> void:
	var backpack: Array = []
	for item in companion.get("items", []):
		if int(item.get("slotIdx", -1)) >= 5:
			backpack.append(item)
	if backpack.is_empty():
		return
	# Heading + a one-shot "Clear bag" that dumps the whole backpack (keeps equipped
	# gear) — for emptying companions the old autoloot stuffed with shards/essence.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	into.add_child(head)
	InventoryLayout.heading(head, tr("Backpack %d  (double-click to take)") % backpack.size()) \
		.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	InventoryLayout.button(head, "Clear bag", func() -> void:
		_confirm.request(tr("Clear this companion's backpack? %d item(s) will be discarded (equipped gear is kept).") % backpack.size(),
			"Clear bag", func() -> void: actions.clear_backpack(uuid)))
	var grid := GridContainer.new()
	grid.columns = 5
	into.add_child(grid)
	for item in backpack:
		var sidx := int(item.get("slotIdx", -1))
		var slot := CompanionEquipSlot.new(sidx, false)
		slot.show_from(item, content)
		slot.activated.connect(func(_i: int) -> void: actions.retrieve(uuid, sidx))
		slot.hovered.connect(func(_i: int, over: bool) -> void: _hover_item(item, over))
		grid.add_child(slot)


## Show/hide the item tooltip for a companion gear/backpack cell on hover.
func _hover_item(item: Dictionary, over: bool) -> void:
	if _tooltip == null:
		return
	if over and Inventory.holds(item):
		_tooltip.show_for(item, _pointer())
	else:
		_tooltip.hide_card()


## Skill-point rows, one per class ability slot — mirrors SkillsPanel but invests
## into THIS companion (by ability id, resolved client-side from the hotbar slot).
func _skills(into: Container, companion: Dictionary, uuid: String, class_id: int) -> void:
	var stats: Dictionary = companion.get("stats", {})
	var points := int(stats.get("availableSkillPoints", 0))
	var invested: Dictionary = stats.get("abilitySkillPoints", {})
	var worn: Array = companion.get("items", []).filter(
		func(item: Dictionary) -> bool: return Inventory.is_equipment(int(item.get("slotIdx", -1))))
	var reduction := EquipmentBonus.cooldown_reduction(worn, content)
	_line(into, tr("Skill points: %d") % points, 12, Color.WHITE)
	for slot in AbilityCatalog.SLOTS:
		var ability_id := content.abilities.hotbar_id(class_id, slot)
		var definition := content.abilities.ability(ability_id)
		if definition.is_empty():
			continue
		var level := int(invested.get(str(ability_id), 0))
		var cap := content.abilities.cap(ability_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		into.add_child(row)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(18, 18)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.texture = content.abilities.icon(ability_id)
		row.add_child(icon)
		var name_label := _line(row, str(definition.get("name", "")), 12, Color.WHITE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hover_card(name_label, AbilityDescriber.ability_lines(content.abilities, ability_id, level, stats,
			tr("Ability %d") % (slot + 1), [], reduction))
		_line(row, "%d/%d" % [level, cap], 12, MUTED)
		var invest := InventoryLayout.button(row, "+", func() -> void: actions.invest(uuid, ability_id))
		invest.disabled = not (points > 0 and level < cap)


func _line(into: Container, text: String, size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	into.add_child(label)
	return label
