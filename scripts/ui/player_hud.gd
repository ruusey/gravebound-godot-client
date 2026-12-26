class_name PlayerHud
extends CanvasLayer

## Who you are and how you are doing: the web client's HUD column under
## the minimap, in Godot's own controls.
##
## The identity line -- name and class; the level is on the XP bar -- then
## HP, MP and XP bars with their numbers on them, then the six stats in a
## grid of three by two, each with the equipment's part beside it in green
## or red. The numbers are the wire's computed stats; the bonus is
## EquipmentBonus taken back off them. A stat reads gold when the server
## flags its base as at the class cap (maxedStats): the computed numbers also
## carry passives, gems and buffs, so the base can't be worked out here. The XP bar counts within the level and,
## past the last level, turns gold and counts fame.

const MARGIN := 8
const WIDTH := MinimapPanel.SIDE
const HEIGHT := 158
## Where the column ends, for whatever is pinned beneath it.
const BOTTOM := MinimapPanel.MARGIN + MinimapPanel.SIDE + MARGIN + HEIGHT
const STATS := ["str", "def", "spd", "dex", "vit", "wis"]
## Bit of each stat in the wire's maxedStats: Player.isStatMaxed's index.
const MAXED_BITS := {"hp": 0, "mp": 1, "def": 2, "str": 3, "spd": 4, "dex": 5, "vit": 6, "wis": 7}
const GOLD := Color("c8a86e")
const HP_FILL := Color("c03030")
const MP_FILL := Color("3060c0")
const XP_FILL := Color("40a040")
const BONUS_UP := Color("40c040")
const BONUS_DOWN := Color("e85050")

var state: RealmState
var content: GameData
## Off for a scripted render that is about something else.
var shown := true
## Where the top edge sits: under the map, or under its chip when folded.
var below: Callable = func() -> float: return float(MinimapPanel.MARGIN + MinimapPanel.SIDE)
var fold: PanelFold

var _root: PanelContainer
var _identity: Label
var _chip_room: Control
var _shield: ColorRect   # the HP bar's barrier segment
var _banked: ColorRect   # the Vampiric Gem's banked damage, at the end of the health
var _fuse: ColorRect     # the time left before the bank lands
## The HP text before the bank's part, and the whole seconds it last showed.
var _hp_text := ""
var _bank_seconds := -1
var _bars := {}   # "hp" / "mp" / "xp" -> [ProgressBar, Label]
var _cells := {}  # stat -> [value Label, bonus Label]
var _grid: GridContainer
var _drawn := ""


func setup(realm_state: RealmState, game_data: GameData) -> void:
	state = realm_state
	content = game_data


func _ready() -> void:
	layer = 11
	visible = false
	_root = PanelContainer.new()
	_root.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_root.offset_left = -WIDTH - MinimapPanel.MARGIN
	_root.offset_right = -MinimapPanel.MARGIN
	_root.offset_top = MinimapPanel.MARGIN + MinimapPanel.SIDE + MARGIN
	_root.offset_bottom = BOTTOM
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	_root.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	_identity = HudWidgets.label("", 12, GOLD)
	_identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_identity.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(_identity)
	_bars["hp"] = HudWidgets.bar(column, HP_FILL)
	_shield = ColorRect.new()
	_shield.color = EntityTag.SHIELD
	_shield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield.visible = false
	_bars["hp"][0].add_child(_shield)
	_banked = _segment(EntityTag.BANKED)
	_fuse = _segment(EntityTag.BANK_FUSE)
	# Under the "HP/max" text.
	_bars["hp"][0].move_child(_shield, 0)
	_bars["mp"] = HudWidgets.bar(column, MP_FILL)
	_bars["xp"] = HudWidgets.bar(column, XP_FILL)
	_grid = GridContainer.new()
	_grid.columns = 3
	column.add_child(_grid)
	for stat in STATS:
		_cells[stat] = HudWidgets.stat_cell(_grid, stat.to_upper())
	fold = PanelFold.new(self, "Stats", "stats", state.settings if state != null else null,
		func(folded: bool) -> void: _grid.visible = not folded)
	# The fold chip sits over the heading's right end; keep the name clear of it.
	_chip_room = Control.new()
	_chip_room.custom_minimum_size.x = fold.chip.get_combined_minimum_size().x
	heading.add_child(_chip_room)
	if PhoneLayout.on:
		_compact()
	TouchFrame.adopt(self)


## The phone's vitals: top-left, the bars alone -- the stats are on the sheet.
func _compact() -> void:
	_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_root.offset_left = PhoneLayout.MARGIN
	_root.offset_right = PhoneLayout.MARGIN + PhoneLayout.VITALS_WIDTH
	_root.offset_top = PhoneLayout.MARGIN
	_grid.visible = false
	fold.chip.visible = false
	_chip_room.visible = false


func _process(_delta: float) -> void:
	visible = shown and state != null and content != null and state.local.is_present()
	if not visible:
		return
	if PhoneLayout.on:
		_root.offset_bottom = _root.offset_top + _root.get_combined_minimum_size().y
		PhoneLayout.vitals_bottom = _root.offset_bottom
	else:
		_root.offset_top = below.call() + MARGIN
		_root.offset_bottom = _root.offset_top + (_root.get_combined_minimum_size().y if fold.folded else float(HEIGHT))
		fold.place_right(_root.offset_top + 2.0, TouchScale.view_size(_root).x - MinimapPanel.MARGIN - 2.0)
	var key := "%s|%d|%d|%d|%d|%d|%d|%d|%d" % [state.local.stats, state.local.health, state.local.barrier,
		state.local.banked, state.local.mana,
		state.local.inventory.experience, state.local.inventory.version, state.local.class_id,
		state.local.maxed_stats]
	if key != _drawn:
		_drawn = key
		refresh()
	_tick_bank()


func captures_mouse() -> bool:
	return visible and fold.under_mouse()


func refresh() -> void:
	var local := state.local
	var computed: Dictionary = local.stats
	var bonus := EquipmentBonus.of(local.inventory)
	_identity.text = "%s  %s" % [local.name, content.classes_art.display_name(local.class_id)]
	_fill("hp", local.health, int(computed.get("hp", 0)), flagged(local.maxed_stats, "hp"))
	_fill_shield(local.health, int(computed.get("hp", 0)), local.barrier)
	_fill_bank(local.health, int(computed.get("hp", 0)), local.barrier, local.banked)
	_fill("mp", local.mana, int(computed.get("mp", 0)), flagged(local.maxed_stats, "mp"))
	var xp := xp_line(content.levels, local.inventory.experience)
	_bars["xp"][0].value = xp[1]
	_bars["xp"][1].text = xp[0]
	HudWidgets.refill(_bars["xp"][0], GOLD if xp[2] else XP_FILL)
	for stat in STATS:
		_cells[stat][0].text = str(int(computed.get(stat, 0)))
		_cells[stat][0].add_theme_color_override("font_color", GOLD if flagged(local.maxed_stats, stat) else Color.WHITE)
		_cells[stat][1].text = bonus_text(int(bonus[stat]))
		_cells[stat][1].add_theme_color_override("font_color", BONUS_UP if bonus[stat] > 0 else BONUS_DOWN)


func _fill(which: String, current: int, maximum: int, gold: bool) -> void:
	_bars[which][0].value = clampf(float(current) / maximum, 0.0, 1.0) if maximum > 0 else 1.0
	_bars[which][1].text = "%d/%d" % [current, maximum]
	_bars[which][1].add_theme_color_override("font_color", GOLD if gold else Color.WHITE)


## The XP bar's [text, fill 0..1, is_fame]: the web client's
## getExpDisplayInfo, which is the native's FillBars.
## The barrier after the health on the HP bar, the bar stretched to hold both, and
## "+N" after the numbers.
func _fill_shield(health: int, maximum: int, barrier: int) -> void:
	var split := EntityTag.shield_split(health, maximum, barrier)
	var progress: ProgressBar = _bars["hp"][0]
	_shield.visible = split.y > 0.0
	if not _shield.visible:
		return
	progress.value = split.x
	_shield.anchor_left = split.x
	_shield.anchor_right = split.x + split.y
	_shield.anchor_top = 0.0
	_shield.anchor_bottom = 1.0
	_shield.offset_left = 0.0
	_shield.offset_right = 0.0
	_shield.offset_top = 0.0
	_shield.offset_bottom = 0.0
	_bars["hp"][1].text = "%d/%d +%d" % [health, maximum, barrier]


## A segment on the HP bar, under its text, hidden until filled.
func _segment(colour: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = colour
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.visible = false
	_bars["hp"][0].add_child(rect)
	_bars["hp"][0].move_child(rect, 0)
	return rect


## The banked damage as grey at the end of the health it will take.
func _fill_bank(health: int, maximum: int, barrier: int, banked: int) -> void:
	var split := EntityTag.shield_split(health, maximum, barrier)
	var share := EntityTag.banked_share(health, banked, split.x)
	_hp_text = _bars["hp"][1].text
	_bank_seconds = -1
	_banked.visible = share > 0.0
	if _banked.visible:
		# The red health stops where the bank starts, so the grey is never laid over it.
		_bars["hp"][0].value = split.x - share
		_place(_banked, split.x - share, split.x, 0.0)
	_tick_bank()


## Every frame while banked: the fuse drains along the bar's foot, the grey throbs faster,
## and the text counts the seconds down.
func _tick_bank() -> void:
	var left := EntityTag.bank_left(state.local.banked_until) if _banked.visible else 0.0
	_fuse.visible = left > 0.0
	_banked.color = EntityTag.BANKED.darkened(1.0 - EntityTag.bank_pulse(left)) if _fuse.visible \
		else EntityTag.BANKED
	if not _banked.visible:
		return
	if _fuse.visible:
		_place(_fuse, 0.0, left, -2.0)
	var seconds := ceili(left * GemCatalog.BANK_HOLD_MS / 1000.0)
	if seconds != _bank_seconds:
		_bank_seconds = seconds
		_bars["hp"][1].text = "%s -%d %s" % [_hp_text, state.local.banked, tr("%ds") % seconds]


## Anchors `rect` across the HP bar from `from` to `to`; a negative `height` keeps only
## that many pixels at the bottom.
static func _place(rect: ColorRect, from: float, to: float, height: float) -> void:
	rect.anchor_left = from
	rect.anchor_right = to
	rect.anchor_top = 1.0 if height < 0.0 else 0.0
	rect.anchor_bottom = 1.0
	rect.offset_left = 0.0
	rect.offset_right = 0.0
	rect.offset_top = height if height < 0.0 else 0.0
	rect.offset_bottom = 0.0


static func xp_line(levels: ExperienceLevels, experience: int) -> Array:
	var fame := levels.fame_for(experience)
	if fame > 0:
		return [TranslationServer.translate("Lv %d  Fame: %d") % [levels.level_for(experience), fame], 1.0, true]
	var level := levels.level_for(experience)
	var progress := levels.progress_for(experience)
	if progress[1] <= 0:
		return [TranslationServer.translate("Lv %d") % level, 0.0, false]
	return [TranslationServer.translate("Lv %d  %d / %d") % [level, progress[0], progress[1]], minf(1.0, float(progress[0]) / progress[1]), false]


static func flagged(mask: int, stat: String) -> bool:
	return (mask >> int(MAXED_BITS[stat])) & 1 == 1


## Judged on the base, never on the equipment-boosted value.
static func maxed(base: Dictionary, caps: Dictionary, stat: String) -> bool:
	return caps.has(stat) and int(base.get(stat, 0)) >= int(caps[stat])


static func bonus_text(bonus: int) -> String:
	if bonus == 0:
		return ""
	return "+%d" % bonus if bonus > 0 else str(bonus)
