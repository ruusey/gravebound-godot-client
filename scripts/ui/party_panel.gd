class_name PartyPanel
extends CanvasLayer

## The party you are in: the web client's party section, in Godot's own
## controls, at the top of the side column (`left`: beside the bag on a
## desktop), or under the diagnostics while /debug has them up.
##
## A heading with the count out of four and a Leave button, then a row
## per teammate (PartyRow) -- never yourself, as neither reference lists
## you. Rows are rebuilt only when the roster's shape changes (who, what
## class, what is on the hotbar, which realm), the web client's shape key;
## between rosters only the bars and the cooldown shades are patched, and
## the shades every frame, so a cooldown drains smoothly between the
## server's half-second updates. Gone the moment the server says partyId 0.

const MARGIN := 10
## From the top of the screen when the diagnostics are off.
const TOP := 8
const WIDTH := 236
const HEADING_COLOUR := Color("fff0a0")

## A click on a teammate's row: the player menu (trade, guild invite...) opens for them.
signal member_clicked(name: String, at: Vector2)

var state: RealmState
var content: GameData
var actions: PartyActions
## For the synthetic AI-companion party, the row's remove button recalls the
## companion instead of a party kick (which the server refuses — it is not a real
## party). Null for a plain party, where only the kick path is used.
var companion_actions: CompanionActions
## The diagnostics, which the panel moves down to clear while they show.
var hud: DebugHud
## Off for a scripted render that is about something else.
var shown := true

var _root: PanelContainer
var _count: Label
var _rows_box: VBoxContainer
var _rows: Array = []
var _shape := ""
var fold: PanelFold
var _inspect: PlayerInspectCard
var _leave: Button


func setup(realm_state: RealmState, game_data: GameData, party_actions: PartyActions,
		debug_hud: DebugHud = null, companion_acts: CompanionActions = null) -> void:
	state = realm_state
	content = game_data
	actions = party_actions
	hud = debug_hud
	companion_actions = companion_acts


func _ready() -> void:
	layer = 11
	visible = false
	_root = PanelContainer.new()
	_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_root.offset_left = MARGIN
	_root.offset_right = MARGIN + WIDTH
	_root.offset_top = TOP
	add_child(_root)
	var column := InventoryLayout.column(_root)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	_count = HudWidgets.label("Party", 12, HEADING_COLOUR)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.clip_text = true
	heading.add_child(_count)
	_leave = InventoryLayout.button(heading, "Leave", func() -> void: if actions != null: actions.leave())
	_leave.add_theme_font_size_override("font_size", 12)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 4)
	column.add_child(_rows_box)
	fold = PanelFold.new(self, "Party", "party", state.settings if state != null else null,
		func(folded: bool) -> void: _root.visible = not folded)
	# The fold chip sits over the heading's right end; keep Leave clear of it.
	var chip_room := Control.new()
	chip_room.custom_minimum_size.x = fold.chip.get_combined_minimum_size().x + 4.0
	heading.add_child(chip_room)
	_inspect = PlayerInspectCard.new()
	_inspect.setup(content)
	add_child(_inspect)
	TouchFrame.adopt(self)


func _process(_delta: float) -> void:
	visible = shown and state != null and content != null and state.local.is_present() and state.party.in_party() \
		and not PhoneLayout.column_taken()
	if not visible:
		if _inspect != null:
			_inspect.hide_card()
		_shape = ""
		return
	_root.offset_top = top()
	_root.offset_left = left.call()
	_root.offset_right = _root.offset_left + WIDTH
	fold.place(Vector2(PhoneLayout.chip_x(_root.offset_right, fold.chip.size.x, fold.folded), top() + 2.0))
	# The synthetic AI-companion party (partyId == your own id) can't be "left" —
	# hide the button there so it doesn't read as broken.
	_leave.visible = state.party.party_id != state.local.id
	var party := state.party
	var others := party.others(state.local.id)
	var shape := shape_key(party, others)
	if shape != _shape:
		_shape = shape
		_rebuild(others)
	for i in others.size():
		_rows[i].patch(others[i], party, content, state.tiles.realm_id)


## How much of the column this takes: the chip alone, folded.
func height() -> float:
	return PanelFold.CHIP_HEIGHT if fold.folded else _root.size.y


## Where the row of Bag, Menu and Chat ends; the column starts under it.
var buttons_bottom: Callable = func() -> float: return 0.0
## The side column's left edge, which the nearby list shares.
var left: Callable = func() -> float: return float(MARGIN)


## The side column's right edge.
func right() -> float:
	return _root.offset_right


## The screen the open list covers, in the panels' points; empty when hidden or folded.
func covered() -> Rect2:
	return _root.get_global_rect() if visible and _root.visible else Rect2()


## Where the left column starts: under the buttons, or under the diagnostics.
func top() -> float:
	if PhoneLayout.on:
		return PhoneLayout.column_top()
	var under := hud.bottom() if hud != null else 0.0
	var buttons: float = buttons_bottom.call()
	return maxf(under + MARGIN if under > 0.0 else float(TOP), buttons + MARGIN if buttons > 0.0 else 0.0)


## The web client's key: everything that changes which rows exist and
## what is drawn on them, and none of the values that move every update.
static func shape_key(party: PartyState, others: Array) -> String:
	var bits: Array = [str(party.party_id), "ldr:%d" % party.leader_id]
	for m in others:
		bits.append("%d:%d:%s:%s:%d" % [int(m.get("playerId", 0)), int(m.get("classId", 0)),
			str(m.get("hotbarBindings", [])), str(m.get("hotbarInvested", [])), int(m.get("realmId", 0))])
	return "|".join(bits)


func _rebuild(others: Array) -> void:
	for row in _rows:
		row.queue_free()
	_rows = []
	var party := state.party
	_count.text = tr("Party %d/%d") % [party.members.size(), PartyState.MAX_SIZE]
	var leader := party.is_leader(state.local.id)
	# The AI-companion party is synthetic (partyId == our own id): its rows remove
	# via a companion recall, not a party kick the server would refuse.
	var companion_party := party.party_id == state.local.id
	for member in others:
		var class_id := int(member.get("classId", 0))
		var player_id := int(member.get("playerId", 0))
		var on_remove := func(name: String) -> void:
			if companion_party:
				_recall_companion(class_id)
			elif actions != null:
				actions.kick(name)
		var row := PartyRow.new(on_remove)
		row.show_member(member, content, player_id == party.leader_id, leader)
		# Bind the id, not the member dict: apply_update swaps the whole array every
		# packet, so a captured dict would freeze the inspected gear/HP at rebuild.
		row.mouse_entered.connect(_show_inspect.bind(player_id, row))
		row.mouse_exited.connect(_inspect.hide_card)
		if not companion_party:
			row.gui_input.connect(_on_row_input.bind(row))
		_rows_box.add_child(row)
		_rows.append(row)


func _on_row_input(event: InputEvent, row: PartyRow) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		member_clicked.emit(row.member_name, Vector2(_root.offset_right + 8, row.global_position.y))


## Recall the deployed companion whose class matches this row. Each deployed
## companion is a distinct class, so the row's classId identifies it uniquely.
func _recall_companion(class_id: int) -> void:
	if companion_actions == null or state == null:
		return
	for c in state.companions.roster:
		if int(c.get("characterClass", -1)) == class_id and bool(c.get("active", false)):
			companion_actions.recall(str(c.get("companionUuid", "")))
			return


## The richer party inspect pane: stats AND equipped items, both carried by the
## PartyUpdatePacket's NetPartyMember (not available for plain nearby players).
func _show_inspect(player_id: int, row: Control) -> void:
	var member := {}
	for m in state.party.members:
		if int(m.get("playerId", 0)) == player_id:
			member = m
			break
	if member.is_empty():
		return
	_inspect.show_player({
		"name": member.get("name", ""),
		"role": "",
		"class_id": int(member.get("classId", 0)),
		"dye_id": 0,
		"level": int(member.get("level", 0)),
		"hp": int(member.get("health", 0)),
		"max_hp": int(member.get("maxHealth", 0)),
		"mp": int(member.get("mana", 0)),
		"max_mp": int(member.get("maxMana", 0)),
		"stats": member.get("stats", {}),
		"equipment": member.get("equipment", []),
	})
	_inspect.show_at(Vector2(_root.offset_right + 8, row.global_position.y))


func captures_mouse() -> bool:
	return fold.under_mouse() or visible and _root.visible and _root.get_global_rect().has_point(_root.get_global_mouse_position())
