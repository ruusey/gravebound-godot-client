class_name WardrobePanel
extends CanvasLayer

## The Wardrobe: every badge, class skin and Aura, what you own, and what you wear.
##
## Opened by the server (a Wardrobe tile, or /wardrobe open) through
## WardrobeStatePacket's open flag. Three tabs, Badges, Skins and Auras (cosmetic
## effects drawn round the player; not status effects), each a list on
## the right and the picked entry on the left: a preview (the badge beside your
## name, or the skin walking round), what it takes -- requirement bars, a
## supporter tier or a fame price -- and its buttons. Every button is a
## /wardrobe command; the server checks ownership and fame and answers with a
## fresh snapshot, so nothing here decides what anyone owns.

const TITLE := "WARDROBE"
const TAB_BADGES := 0
const TAB_SKINS := 1
const TAB_AURAS := 2
const LIST_WIDTH := 300.0
const DETAIL_WIDTH := 300.0
const LIST_HEIGHT := 380.0
const ROW_ICON := 28
## Walking this far (world px) from where it opened closes the wardrobe.
const LEAVE_DISTANCE := 96.0
const GOLD := Color("f0d890")
const MUTED := Color("8a93a8")
const OWNED := Color("7be39b")
const LOCKED := Color("ff9a7a")
const ROW_FILL := Color("1b1f2a")
const ROW_PICKED := Color("2c2a1c")
const SUPPORTER_TIERS := {1: "Supporter ($5)", 2: "Gold Supporter ($15)"}
## Seconds a walk frame shows, and a facing, in the skin preview.
const WALK_FRAME := 0.18
const FACING_TIME := 1.6
const FACINGS := ["front", "side", "back"]

var state: RealmState
var content: GameData
var client: GraveBoundClient
var shown := false

var _root: PanelContainer
var _fame: Label
var _tabs: TabBar
var _list: VBoxContainer
var _detail: VBoxContainer
var _confirm: ConfirmPopup
var _skin_preview: TextureRect
var _skin_preview_id := 0
var _skin_preview_class := 0
var _tab := TAB_BADGES
var _picked_badge := 0
var _picked_skin := -1
var _picked_aura := -1
var _requests := 0
var _drawn := -1
var _opened_at := Vector2.ZERO
var _clock := 0.0


func setup(realm_state: RealmState, game_data: GameData, net_client: GraveBoundClient) -> void:
	state = realm_state
	content = game_data
	client = net_client


func _ready() -> void:
	layer = 14
	visible = false
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centre)
	_root = PanelContainer.new()
	_root.add_theme_stylebox_override("panel", _box(Color("14171f"), Color("8a6d3b"), 2, 8, 12))
	centre.add_child(_root)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_root.add_child(column)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	column.add_child(bar)
	var title := HudWidgets.label(TITLE, 16, Color("dfe4ee"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(title)
	_fame = HudWidgets.label("", 14, PlayerHud.GOLD)
	bar.add_child(_fame)
	InventoryLayout.button(bar, "Close", close)
	_tabs = TabBar.new()
	_tabs.add_tab("Badges")
	_tabs.add_tab("Skins")
	_tabs.add_tab("Auras")
	_tabs.tab_changed.connect(func(tab: int) -> void:
		_tab = tab
		_drawn = -1)
	column.add_child(_tabs)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	column.add_child(body)
	var detail_frame := PanelContainer.new()
	detail_frame.add_theme_stylebox_override("panel", _box(Color("101319"), Color("2a3040"), 1, 6, 10))
	detail_frame.custom_minimum_size = Vector2(DETAIL_WIDTH, LIST_HEIGHT)
	body.add_child(detail_frame)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 8)
	detail_frame.add_child(_detail)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(LIST_WIDTH + 14, LIST_HEIGHT)
	body.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_list.custom_minimum_size.x = LIST_WIDTH
	scroll.add_child(_list)
	_confirm = ConfirmPopup.new()
	add_child(_confirm)
	TouchFrame.adopt(self)


func _process(delta: float) -> void:
	if state == null or not state.local.is_present():
		shown = false
		visible = false
		return
	var progress := state.progress
	if progress.wardrobe_requests != _requests:
		_requests = progress.wardrobe_requests
		shown = true
		_opened_at = state.local.position
		_drawn = -1
	if shown and state.local.position.distance_to(_opened_at) > LEAVE_DISTANCE:
		close()
	visible = shown
	if not visible:
		return
	PanelFit.shrink(_root)
	if progress.wardrobe_version != _drawn:
		refresh()
	_clock += delta
	_animate_skin_preview()


func refresh() -> void:
	_drawn = state.progress.wardrobe_version
	_fame.text = tr("%s fame") % Mastery.thousands(state.progress.wardrobe_fame)
	_tabs.current_tab = _tab
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	match _tab:
		TAB_BADGES:
			_fill_badges()
		TAB_SKINS:
			_fill_skins()
		_:
			_fill_auras()


func close() -> void:
	shown = false


func captures_mouse() -> bool:
	return visible and (_root.get_global_rect().has_point(_root.get_global_mouse_position())
		or _confirm.captures_mouse())


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# --- badges ------------------------------------------------------------------


## The guild's badge first when the player is in a guild, then every badges.json badge.
func _badge_rows() -> Array:
	var guild: Dictionary = state.progress.wardrobe_guild
	if guild.is_empty():
		return state.progress.badges
	var key := String(guild.get("key", ""))
	return [{"id": GuildBadges.GUILD_BADGE_ID, "owned": key != "", "guild": true}] + state.progress.badges


func _guild_badge_texture() -> Texture2D:
	return content.guild_badges.texture(String(state.progress.wardrobe_guild.get("key", "")))


func _fill_badges() -> void:
	var rows := _badge_rows()
	if rows.is_empty():
		_list.add_child(HudWidgets.label("No badges yet.", 13, MUTED))
	if _picked_badge == 0 or not rows.any(func(row: Dictionary) -> bool: return int(row.get("id", 0)) == _picked_badge):
		_picked_badge = state.progress.worn_badge if state.progress.worn_badge != 0 \
			else (int(rows[0].get("id", 0)) if not rows.is_empty() else 0)
	for row in rows:
		var badge_id := int(row.get("id", 0))
		var guild_row := bool(row.get("guild", false))
		var definition: Dictionary = content.library.badges.get(badge_id, {})
		if definition.is_empty() and not guild_row:
			# Published after this client started: fetch it, and it shows on the next redraw.
			content.request_cosmetics_top_up("badge:%d" % badge_id)
			continue
		var status := _badge_status(row)
		var title := String(definition.get("name", "Badge"))
		if guild_row:
			title = tr("%s badge") % String(state.progress.wardrobe_guild.get("name", "Guild"))
		var icon := _guild_badge_texture() if guild_row else content.badge_texture(badge_id)
		_list.add_child(_row(icon, title,
			status[0], status[1], badge_id == _picked_badge, func() -> void:
				_picked_badge = badge_id
				_drawn = -1))
	_badge_detail(_badge_row(_picked_badge))


func _badge_row(badge_id: int) -> Dictionary:
	for row in _badge_rows():
		if int(row.get("id", 0)) == badge_id:
			return row
	return {}


## [chip text, chip colour] for a badge's row.
func _badge_status(row: Dictionary) -> Array:
	if int(row.get("id", 0)) == state.progress.worn_badge:
		return ["WORN", GOLD]
	if bool(row.get("owned", false)):
		return ["OWNED", OWNED]
	if bool(row.get("guild", false)):
		return ["NOT PAINTED", MUTED]
	if int(row.get("cost", 0)) > 0:
		return [tr("%s fame") % Mastery.thousands(int(row.get("cost", 0))), PlayerHud.GOLD]
	if row.has("earnable") and not bool(row.get("earnable", true)):
		return ["CLOSED", MUTED]
	return ["LOCKED", LOCKED]


func _badge_detail(row: Dictionary) -> void:
	_clear_detail()
	if row.is_empty():
		_detail.add_child(HudWidgets.label("Pick a badge.", 13, MUTED))
		return
	var badge_id := int(row.get("id", 0))
	if bool(row.get("guild", false)):
		_guild_badge_detail(row)
		return
	var definition: Dictionary = content.library.badges.get(badge_id, {})
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_detail.add_child(head)
	head.add_child(_icon(content.badge_texture(badge_id), 48))
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	names.add_child(_wrapped(String(definition.get("name", "Badge")), 16, Color.WHITE))
	var season := String(definition.get("season", ""))
	if season != "":
		names.add_child(HudWidgets.label("%s season" % season, 11, MUTED))
	_detail.add_child(_wrapped(String(definition.get("description", "")), 12, Color("b9c2d4")))

	# How it looks beside your name.
	var plate := PanelContainer.new()
	plate.add_theme_stylebox_override("panel", _box(Color("0a0c10"), Color("2a3040"), 1, 4, 6))
	_detail.add_child(plate)
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 4)
	plate.add_child(line)
	line.add_child(_icon(content.badge_texture(badge_id), 20))
	line.add_child(HudWidgets.label(state.local.name if state.local.name != "" else "You", 14, Color.WHITE))

	var owned := bool(row.get("owned", false))
	var cost := int(row.get("cost", 0))
	var tier := int(definition.get("supporterTier", 0))
	if not owned:
		if tier > 0:
			_detail.add_child(_wrapped("Unlocked by supporting GraveBound as %s: Buy Fame, then Support." %
				SUPPORTER_TIERS.get(tier, "a supporter"), 12, GOLD))
		elif cost > 0:
			_detail.add_child(_wrapped("Sold here for %s fame." % Mastery.thousands(cost), 12, GOLD))
		var objectives: Array = row.get("objectives", [])
		if not objectives.is_empty():
			var all_required := bool(row.get("allRequired", true))
			_detail.add_child(HudWidgets.label("Requires %s:" % ("all of" if all_required else "any of"), 12, MUTED))
			for objective in objectives:
				QuestObjectiveRow.add(_detail, objective, DETAIL_WIDTH - 24)
		if row.has("earnable") and not bool(row.get("earnable", true)):
			_detail.add_child(_wrapped("This badge can no longer be earned.", 12, LOCKED))
		elif row.has("until"):
			_detail.add_child(_wrapped("Earnable until %s." % String(row.get("until", "")), 12, MUTED))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	_detail.add_child(buttons)
	if badge_id == state.progress.worn_badge:
		InventoryLayout.button(buttons, "Take off", func() -> void: _command("badge 0"))
	elif owned:
		InventoryLayout.gold_button(buttons, "Wear", func() -> void: _command("badge %d" % badge_id))
	elif cost > 0:
		var buy := InventoryLayout.gold_button(buttons, tr("Buy for %s fame") % Mastery.thousands(cost), func() -> void:
			_confirm.request("Buy %s for %s fame?" % [definition.get("name", "this badge"), Mastery.thousands(cost)],
				"Buy", func() -> void: _command("buybadge %d" % badge_id)))
		buy.disabled = state.progress.wardrobe_fame < cost
		_short_of_fame(cost)


## Says why Buy is greyed out: how much more fame it takes.
func _short_of_fame(cost: int) -> void:
	var missing := cost - state.progress.wardrobe_fame
	if missing > 0:
		_detail.add_child(_wrapped("You need %s more fame (you have %s)." % [Mastery.thousands(missing),
			Mastery.thousands(state.progress.wardrobe_fame)], 12, MUTED))


## The guild's own badge: painted by its owner and leaders, worn by members (new ones at once).
func _guild_badge_detail(row: Dictionary) -> void:
	var guild_name := String(state.progress.wardrobe_guild.get("name", "Guild"))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_detail.add_child(head)
	head.add_child(_icon(_guild_badge_texture(), 48))
	head.add_child(_wrapped("%s badge" % guild_name, 16, Color.WHITE))
	var owned := bool(row.get("owned", false))
	if owned:
		_detail.add_child(_wrapped("Your guild's own badge, painted by its owner and leaders. Everyone who joins wears it straight away.", 12, Color("b9c2d4")))
	else:
		_detail.add_child(_wrapped("Your guild hasn't painted a badge yet. The owner or a leader can paint one: Guild roster, then Guild Badge.", 12, MUTED))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	_detail.add_child(buttons)
	if state.progress.worn_badge == GuildBadges.GUILD_BADGE_ID:
		InventoryLayout.button(buttons, "Take off", func() -> void: _command("badge 0"))
	elif owned:
		InventoryLayout.gold_button(buttons, "Wear", func() -> void: _command("badge %d" % GuildBadges.GUILD_BADGE_ID))


# --- skins -------------------------------------------------------------------


## Your class's own art first, then its skins, then every other class's skins; each group 8 px
## skins first and 16 px below.
func _skin_rows() -> Array:
	var ours: Array = []
	var others: Array = []
	for row in state.progress.skins:
		if content.library.skins.get(int(row.get("id", 0)), {}).is_empty():
			content.note_skin(int(row.get("id", 0)))
			continue
		(ours if int(row.get("classId", -1)) == state.progress.wardrobe_class else others).append(row)
	return [{"id": 0, "classId": state.progress.wardrobe_class, "owned": true, "cost": 0}] \
		+ content.library.sorted_skins(ours) + content.library.sorted_skins(others)


func _fill_skins() -> void:
	var rows := _skin_rows()
	if _picked_skin < 0 or not rows.any(func(row: Dictionary) -> bool: return int(row.get("id", 0)) == _picked_skin):
		_picked_skin = state.progress.worn_skin
	for row in rows:
		var skin_id := int(row.get("id", 0))
		var class_id := int(row.get("classId", 0))
		var status := _skin_status(row)
		_list.add_child(_row(content.classes_art.frame(class_id, "idle", "front", 0, 0, skin_id),
			_skin_name(skin_id, class_id), status[0], status[1], skin_id == _picked_skin, func() -> void:
				_picked_skin = skin_id
				_drawn = -1))
	for row in rows:
		if int(row.get("id", 0)) == _picked_skin:
			_skin_detail(row)


func _skin_name(skin_id: int, class_id: int) -> String:
	if skin_id == 0:
		return tr("%s (class art)") % content.classes_art.display_name(class_id)
	return String(content.library.skins.get(skin_id, {}).get("objectName", tr("Skin %d") % skin_id))


func _skin_status(row: Dictionary) -> Array:
	if int(row.get("id", 0)) == state.progress.worn_skin:
		return ["WEARING", GOLD]
	if bool(row.get("owned", false)):
		return ["OWNED", OWNED]
	if int(row.get("cost", 0)) > 0:
		return [tr("%s fame") % Mastery.thousands(int(row.get("cost", 0))), PlayerHud.GOLD]
	return ["LOCKED", LOCKED]


func _skin_detail(row: Dictionary) -> void:
	_clear_detail()
	var skin_id := int(row.get("id", 0))
	var class_id := int(row.get("classId", 0))
	var stage := PanelContainer.new()
	stage.add_theme_stylebox_override("panel", _box(Color("0a0c10"), Color("2a3040"), 1, 6, 8))
	_detail.add_child(stage)
	_skin_preview = _icon(null, 112)
	stage.add_child(_skin_preview)
	_skin_preview_id = skin_id
	_skin_preview_class = class_id
	_animate_skin_preview()
	_detail.add_child(_wrapped(_skin_name(skin_id, class_id), 16, Color.WHITE))
	var ours := class_id == state.progress.wardrobe_class
	_detail.add_child(HudWidgets.label("For the %s" % content.classes_art.display_name(class_id), 12,
		MUTED if ours else LOCKED))
	var owned := bool(row.get("owned", false))
	var cost := int(row.get("cost", 0))
	if not ours:
		_detail.add_child(_wrapped("Play a %s to wear it." % content.classes_art.display_name(class_id), 12, MUTED))
	elif not owned and cost <= 0:
		_detail.add_child(_wrapped("Only from a skin item.", 12, MUTED))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	_detail.add_child(buttons)
	if skin_id == state.progress.worn_skin and ours:
		_detail.add_child(HudWidgets.label("You're wearing this.", 12, GOLD))
	elif owned and ours:
		InventoryLayout.gold_button(buttons, "Wear", func() -> void: _command("skin %d" % skin_id))
	if not owned and cost > 0:
		var buy := InventoryLayout.gold_button(buttons, tr("Buy for %s fame") % Mastery.thousands(cost), func() -> void:
			var then_wear := " It goes on at once." if ours else ""
			_confirm.request("Buy %s for %s fame?%s" % [_skin_name(skin_id, class_id), Mastery.thousands(cost), then_wear],
				"Buy", func() -> void: _command("buyskin %d" % skin_id)))
		buy.disabled = state.progress.wardrobe_fame < cost
		_short_of_fame(cost)


## The picked skin walks, turning to each facing in turn.
func _animate_skin_preview() -> void:
	if _skin_preview == null or not is_instance_valid(_skin_preview) or _tab != TAB_SKINS:
		return
	var facing: String = FACINGS[int(_clock / FACING_TIME) % FACINGS.size()]
	var frame := int(_clock / WALK_FRAME)
	_skin_preview.texture = content.classes_art.frame(_skin_preview_class, "walk", facing, frame, 0, _skin_preview_id)
	_skin_preview.flip_h = facing == "side" and int(_clock / (FACING_TIME * FACINGS.size())) % 2 == 1


# --- Auras (cosmetic effects) -------------------------------------------------


func _aura_rows() -> Array:
	var rows: Array = []
	for row in state.progress.auras:
		if not content.cosmetic_effect(int(row.get("id", 0))).is_empty():
			rows.append(row)
	return rows


func _fill_auras() -> void:
	var rows := _aura_rows()
	if rows.is_empty():
		_clear_detail()
		_detail.add_child(_wrapped("No Auras yet.", 13, MUTED))
		return
	if not rows.any(func(row: Dictionary) -> bool: return int(row.get("id", 0)) == _picked_aura):
		_picked_aura = int(state.progress.worn_auras[0]) if not state.progress.worn_auras.is_empty() 			else int(rows[0].get("id", 0))
	for row in rows:
		var aura_id := int(row.get("id", 0))
		var effect := content.cosmetic_effect(aura_id)
		var icon := CosmeticEffects.icon_for(effect)
		var status := _aura_status(row)
		var entry := _row(icon[0], String(effect.get("name", tr("Aura %d") % aura_id)), status[0], status[1],
			aura_id == _picked_aura, func() -> void:
				_picked_aura = aura_id
				_drawn = -1)
		_list.add_child(entry)
		# The icon takes the Aura's colour.
		var line: HBoxContainer = entry.get_child(0)
		line.get_child(0).modulate = icon[1]
	for row in rows:
		if int(row.get("id", 0)) == _picked_aura:
			_aura_detail(row)


func _aura_status(row: Dictionary) -> Array:
	if state.progress.worn_auras.has(int(row.get("id", 0))):
		return ["EQUIPPED", GOLD]
	if bool(row.get("owned", false)):
		return ["OWNED", OWNED]
	if int(row.get("cost", 0)) > 0:
		return [tr("%s fame") % Mastery.thousands(int(row.get("cost", 0))), PlayerHud.GOLD]
	return ["LOCKED", LOCKED]


func _aura_detail(row: Dictionary) -> void:
	_clear_detail()
	var aura_id := int(row.get("id", 0))
	var effect := content.cosmetic_effect(aura_id)
	var name := String(effect.get("name", tr("Aura %d") % aura_id))
	var preview := AuraPreview.new()
	preview.custom_minimum_size = Vector2(DETAIL_WIDTH - 24, 150)
	preview.setup(content, [aura_id])
	var class_id := state.progress.wardrobe_class
	var skin_id := state.progress.worn_skin
	preview.body_frames = func(clock: float) -> Texture2D:
		return content.classes_art.frame(class_id, "walk", "side", int(clock / WALK_FRAME), 0, skin_id)
	_detail.add_child(preview)
	_detail.add_child(_wrapped(name, 16, Color.WHITE))
	var description := String(effect.get("description", ""))
	if description != "":
		_detail.add_child(_wrapped(description, 12, MUTED))
	var worn: Array = state.progress.worn_auras
	var limit: int = state.progress.max_worn_auras
	_detail.add_child(HudWidgets.label("Auras equipped: %d of %d" % [worn.size(), limit], 12, MUTED))
	var owned := bool(row.get("owned", false))
	var cost := int(row.get("cost", 0))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	_detail.add_child(buttons)
	if worn.has(aura_id):
		InventoryLayout.gold_button(buttons, "Take Off", func() -> void: _command("aura %d" % aura_id))
	elif owned:
		var equip := InventoryLayout.gold_button(buttons, "Equip Aura", func() -> void: _command("aura %d" % aura_id))
		equip.disabled = worn.size() >= limit
		if equip.disabled:
			_detail.add_child(_wrapped("You have %d Auras equipped. Take one off first." % limit, 12, LOCKED))
	elif cost > 0:
		var buy := InventoryLayout.gold_button(buttons, tr("Buy for %s fame") % Mastery.thousands(cost), func() -> void:
			_confirm.request("Buy the %s Aura for %s fame?" % [name, Mastery.thousands(cost)], "Buy",
				func() -> void: _command("buyaura %d" % aura_id)))
		buy.disabled = state.progress.wardrobe_fame < cost
		_short_of_fame(cost)
	else:
		_detail.add_child(_wrapped("Not for sale.", 12, MUTED))


# --- shared ------------------------------------------------------------------


func _command(args: String) -> void:
	if client != null and client.is_in_game():
		client.send_server_command("/wardrobe %s" % args)


func _clear_detail() -> void:
	_skin_preview = null
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()


## One list entry: icon, name and a status chip; a click picks it.
func _row(texture: Texture2D, title: String, chip: String, chip_colour: Color, picked: bool,
		on_pick: Callable) -> PanelContainer:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", _box(ROW_PICKED if picked else ROW_FILL,
		GOLD if picked else Color("2a3040"), 1, 5, 6))
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			on_pick.call())
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	line.add_child(_icon(texture, ROW_ICON))
	var name := HudWidgets.label(title, 13, Color("dfe4ee"))
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name.clip_text = true
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(name)
	var tag := HudWidgets.label(chip, 11, chip_colour)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(tag)
	return row


func _icon(texture: Texture2D, size: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(size, size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = texture
	return icon


func _wrapped(text: String, size: int, colour: Color) -> Label:
	var label := HudWidgets.label(text, size, colour)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = DETAIL_WIDTH - 24
	return label


static func _box(fill: Color, border: Color, border_width: int, radius: int, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	return box
