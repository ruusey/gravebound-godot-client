class_name BossBar
extends CanvasLayer

## A boss's health along the top of the screen, under the realm's name: a
## wide framed bar marked in tenths, its exact health written across it, and
## a pale trail that lingers where the last hits took the bar, then drains.
##
## It follows the nearest boss in sight (the server flags dungeon and event
## bosses, and the Corrupt Lord and the Drake) and stays on that one while it
## lives, so two bosses in view don't swap the bar back and forth.

const GAP := 6.0
const WIDTH := 440.0
const HEIGHT := 16.0
const PHONE_WIDTH := 220.0
const PHONE_HEIGHT := 8.0
const BORDER := 2.0
const NAME_SIZE := 15
const NUMBER_SIZE := 11
## Marks every tenth of the bar.
const SEGMENTS := 10
## The trail holds this long after a hit, then drains at TRAIL_DRAIN of the bar a second.
const TRAIL_HOLD := 0.45
const TRAIL_DRAIN := 0.6

const FRAME := Color(0.06, 0.04, 0.04, 0.92)
const EMPTY := Color(0.18, 0.03, 0.03, 0.88)
const FILL := Color(0.72, 0.1, 0.08)
const SHINE := Color(0.93, 0.27, 0.2)
const TRAIL := Color(1.0, 0.86, 0.45)
const TICK := Color(0.0, 0.0, 0.0, 0.45)
const NAME_COLOUR := Color(1.0, 0.86, 0.55)

var state: RealmState
var content: GameData
## Off for a scripted render that is about something else.
var shown := true
## Where the realm banner ends, for the bar to sit under.
var below: Callable = func() -> float: return RealmBanner.MARGIN_TOP

var _column: VBoxContainer
var _name: Label
var _bar: Control
var _number: Label
var _boss_id := 0
## The health fraction drawn, and the trail's, behind it.
var _filled := 1.0
var _trail := 1.0
var _hold := 0.0


func setup(realm_state: RealmState, game_data: GameData) -> void:
	state = realm_state
	content = game_data


func _ready() -> void:
	layer = 11
	visible = false
	_column = VBoxContainer.new()
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override("separation", 1)
	add_child(_column)
	_name = Label.new()
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outline(_name, RealmBanner.text_size(NAME_SIZE, PhoneLayout.on))
	_name.add_theme_color_override("font_color", NAME_COLOUR)
	_column.add_child(_name)
	_bar = Control.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.custom_minimum_size = Vector2(PHONE_WIDTH if PhoneLayout.on else WIDTH,
		PHONE_HEIGHT if PhoneLayout.on else HEIGHT)
	_bar.draw.connect(_draw_bar)
	_column.add_child(_bar)
	_number = Label.new()
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_number.set_anchors_preset(Control.PRESET_FULL_RECT)
	_outline(_number, RealmBanner.text_size(NUMBER_SIZE, PhoneLayout.on))
	_bar.add_child(_number)
	TouchFrame.adopt(self)


func _outline(label: Label, size: int) -> void:
	label.add_theme_font_size_override("font_size", size)
	if PhoneLayout.on:
		label.add_theme_font_override("font", PhoneLayout.small_font(size))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 2 if PhoneLayout.on else 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var boss := tracked()
	visible = shown and not boss.is_empty() and not state.transition_pending
	if not visible:
		return
	var health := maxi(int(boss.get("health", 0)), 0)
	var maximum := maxi(int(boss.get("max_health", 1)), 1)
	var filled := clampf(float(health) / maximum, 0.0, 1.0)
	_advance(filled, delta)
	_name.text = content.enemy_name(int(boss.get("enemy_id", 0))) if content != null else ""
	_number.text = ("%d%%" % ceili(filled * 100.0)) if PhoneLayout.on \
		else "%s / %s" % [Mastery.thousands(health), Mastery.thousands(maximum)]
	var width := _column.get_combined_minimum_size().x
	var screen := TouchScale.view_size(_column)
	_column.position = Vector2(roundf((screen.x - width) * 0.5), below.call() + GAP)
	_column.size = Vector2(width, _column.size.y)
	_bar.queue_redraw()


## The boss the bar is on: the one it was on while it lives and is in sight,
## else the nearest. Empty when there is none.
func tracked() -> Dictionary:
	if state == null or not state.local.is_present():
		_boss_id = 0
		return {}
	var current := state.entities.find(GameConstants.ENTITY_ENEMY, _boss_id) if _boss_id != 0 else {}
	if not current.is_empty() and current.get("boss", false) and int(current.get("health", 0)) > 0:
		return current
	var nearest := {}
	var best := INF
	var me := state.local.centre()
	for enemy: Dictionary in state.entities.enemies.values():
		if not enemy.get("boss", false) or int(enemy.get("health", 0)) <= 0:
			continue
		var distance := me.distance_squared_to(state.entities.render_position(enemy))
		if distance < best:
			best = distance
			nearest = enemy
	var picked := int(nearest.get("id", 0))
	if picked != _boss_id:
		_boss_id = picked
		_hold = 0.0
		_trail = -1.0   # a new boss starts with no trail
	return nearest


## Moves the bar to `filled`: a hit leaves the trail where the bar was, which
## holds a moment and then drains down to it; healing carries both up at once.
func _advance(filled: float, delta: float) -> void:
	if _trail < 0.0 or filled >= _trail:
		_trail = filled
		_hold = 0.0
	elif filled < _filled:
		_hold = TRAIL_HOLD
	elif _hold > 0.0:
		_hold = maxf(_hold - delta, 0.0)
	else:
		_trail = maxf(_trail - TRAIL_DRAIN * delta, filled)
	_filled = filled


func _draw_bar() -> void:
	var size := _bar.size
	var border := 1.0 if PhoneLayout.on else BORDER
	_bar.draw_rect(Rect2(Vector2.ZERO, size), FRAME)
	var inner := Rect2(Vector2(border, border), size - Vector2(border, border) * 2.0)
	_bar.draw_rect(inner, EMPTY)
	if _trail > _filled:
		_bar.draw_rect(Rect2(inner.position + Vector2(inner.size.x * _filled, 0.0),
			Vector2(inner.size.x * (_trail - _filled), inner.size.y)), TRAIL)
	var fill := Rect2(inner.position, Vector2(inner.size.x * _filled, inner.size.y))
	_bar.draw_rect(fill, FILL)
	_bar.draw_rect(Rect2(fill.position, Vector2(fill.size.x, ceilf(fill.size.y * 0.4))), SHINE)
	for i in range(1, SEGMENTS):
		var x := roundf(inner.position.x + inner.size.x * i / SEGMENTS)
		_bar.draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), TICK, 1.0)
