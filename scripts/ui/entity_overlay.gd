class_name EntityOverlay
extends CanvasLayer

## The UI pinned to the world: every character's tag (name, bars, chips,
## bubble), the portal captions, the combat numbers, the grid of what each
## loot bag holds (LootPreviews), and the dark around a blinded player
## (BlindVignette).
##
## Godot Controls, not draw calls, because they are UI -- the house rule --
## and because a Label keeps its shaped text and only moves, where a string
## redrawn inside the zoomed world was re-laid out at a new fraction of a
## pixel every frame and wobbled. Kept on a CanvasLayer of its own outside
## the camera, exactly the web client's `uiLayer`, so the text is its own
## size at the web client's sizes. Every anchor is a world position pushed
## through the camera's transform and rounded -- `worldToScreen` and
## `Math.round` -- and the Controls are pooled by entity, acquired each
## frame and freed when nothing acquired them, as the web client pools its
## PIXI.Text.

const LOCAL_NAME := Color(0.6, 1.0, 0.6)
const NO_EFFECTS: Array = []
const NO_BUBBLE := {}

var state: RealmState
var content: GameData
## What the last frame showed, after culling.
var chips := 0
var bubbles := 0
var previews: int:
	get: return _loot.shown
var captions: int:
	get: return _labels.captions
var texts: int:
	get: return _labels.texts

var _root: Control
## Players and enemies pool separately, each keyed by the raw entity id, so an
## acquire is a plain int hash with no per-entity ["kind", id] Array built and
## deep-hashed every frame for every visible character.
var _player_tags: ControlPool
var _enemy_tags: ControlPool
var _bars: EnemyBars
var _marks: EnemyMarks
var _labels: FloatingLabels
var _loot: LootPreviews
var _vignette: BlindVignette
var _melee: MeleeReticle
## Each player's status chips on screen this frame, by id: what its numbers float beside.
var _player_chips := {}
## Supplies the aim point (mouse's world position): the 3D ground raycast, or the
## 2D camera's global mouse. Returns a Vector2, or anything else for "no aim".
## Wired by Main; only the melee reticle reads it.
var world_aim: Callable = func() -> Variant: return null
## Screen pixels between a player's status chips and a number floating beside them.
const CHIP_CLEAR := 4.0
## In the 2.5D view, how high over its spot a number shows when its target is gone:
## about a body's middle.
const NUMBER_LIFT := 24.0
## How far over the top of a body, in screen pixels, its numbers start: clear of an
## enemy's health bar (EntityTag.ENEMY_BAR_LIFT) with a 24 px number's lower half.
const NUMBER_CLEAR := 28.0

## The 3D view drives these: with project_3d on, the overlay places names and bars
## and loot previews through world_point (see _box, _place_under), the rest
## through world_projector (an affine
## world->screen fit to the 3D camera at the player), and culls to world_view,
## instead of the 2D camera's own transform.
## So names, bars, damage numbers, bubbles and loot pin to the 3D bodies without
## any of it being re-drawn for 3D.
var project_3d := false
var world_projector := Transform2D()
var world_view := Rect2()
## The 2.5D camera is in perspective, where world_projector drifts off away from
## the player: there every tag and number is placed exactly instead. world_point
## takes a world point and a height over it to its screen point (null when behind
## the camera); world_scale gives screen pixels per world unit there.
var exact := false
## The melee reticle rides world_projector, true near the player's feet; false hides
## it (a camera too low to see them).
var melee_reticle := true
var world_point: Callable = func(_world: Vector2, _height: float) -> Variant: return null
var world_scale: Callable = func(_world: Vector2, _height: float) -> float: return 1.0


func setup(realm_state: RealmState, game_data: GameData = null) -> void:
	state = realm_state
	content = game_data
	# Bubbles draw the items they name.
	if game_data != null:
		HeadStack.links = ChatItemLinks.new(game_data)


func _ready() -> void:
	layer = 1
	_root = screen_layer()
	add_child(_root)
	# Under every tag, as each tag's own bar was under its name and chips.
	_bars = EnemyBars.new()
	_root.add_child(_bars)
	_marks = EnemyMarks.new()
	_root.add_child(_marks)
	# The tags keep to their own layer, so one made later still draws under the numbers.
	var tags := screen_layer()
	_root.add_child(tags)
	_player_tags = ControlPool.new(tags, func() -> Control: return EntityTag.new())
	_enemy_tags = ControlPool.new(tags, func() -> Control: return EntityTag.new())
	_labels = FloatingLabels.new(_root)
	_melee = MeleeReticle.new()
	_root.add_child(_melee)
	# Over the names and numbers, under the dark: where the web keeps it.
	var loot_root := screen_layer()
	add_child(loot_root)
	_loot = LootPreviews.new(loot_root)
	# Last, so it darkens the names and bars too, as the web's tops its uiLayer.
	_vignette = BlindVignette.new()
	add_child(_vignette)


## A screen-sized Control that lets the mouse through, for the overlay's layers.
static func screen_layer() -> Control:
	var control := Control.new()
	control.set_anchors_preset(Control.PRESET_FULL_RECT)
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return control


func _process(_delta: float) -> void:
	refresh()


## Split out so a test can drive a frame without waiting for one.
func refresh() -> void:
	chips = 0
	bubbles = 0
	_player_chips.clear()
	var to_screen := world_projector if project_3d else get_viewport().get_canvas_transform()
	var view := world_view if project_3d else ViewRect.of(_root)
	var grounded := state if melee_reticle else null
	_bars.begin()
	_marks.begin()
	if state != null:
		_show_players(view)
		_show_enemies(to_screen, view)
	_player_tags.sweep()
	_enemy_tags.sweep()
	_bars.finish()
	_marks.finish()
	_melee.place(grounded, content, to_screen, world_aim.call())
	_labels.show_all(state, content, to_screen, view,
		_place_text if project_3d else Callable(), _place_ground if project_3d else Callable(),
		_place_under if project_3d else Callable(), _beside_chips)
	_loot.show_all(state, content, to_screen, _root.size, _place_under if project_3d else Callable())
	_vignette.follow(state, to_screen, _root.size)


## A world point on the pixel it lands on. `snap` off keeps the sub-pixel screen
## point, so a tag can glide with a body drawn sub-pixel (remote players).
static func screen(to_screen: Transform2D, world: Vector2, snap := true) -> Vector2:
	var at := to_screen * world
	return at.round() if snap else at


## Where a number (a DamageText entry) shows in the 2.5D view: over the top of its
## target's body as drawn on screen -- the square its name tag is laid around -- then
## stacked and floated straight up the screen, as the flat view floats it up the map.
## A world offset would only point up the screen with no orbit, and a number on the
## ground spot would sit inside the standing body. With its target gone, it shows
## over its spot instead. Null behind the camera.
func _place_text(text: Dictionary) -> Variant:
	var anchor: Vector2 = text.get("anchor", text["pos"])
	var box: Variant = _target_box(int(text.get("target_type", 0)), int(text.get("target_id", 0)))
	var at: Variant = Vector2(box.get_center().x, box.position.y - NUMBER_CLEAR) if box is Rect2 		else world_point.call(anchor, NUMBER_LIFT)
	if not at is Vector2:
		return null
	var lift := float(text.get("lane", 0.0)) + float(text["rise"])
	return at - Vector2(0.0, lift * world_scale.call(anchor, 0.0))


## A number about a player whose chips it would float through goes up their right
## side instead, from its first frame, so it never jumps as it rises.
func _beside_chips(text: Dictionary, centre: Vector2, half_width: float) -> Vector2:
	if int(text.get("target_type", 0)) != GameConstants.ENTITY_PLAYER:
		return centre
	var column: Variant = _player_chips.get(int(text.get("target_id", 0)))
	if column == null:
		return centre
	var right: float = column.end.x + CHIP_CLEAR + half_width
	if centre.x >= right or centre.x <= column.position.x - CHIP_CLEAR - half_width:
		return centre
	return Vector2(right, centre.y)


## The square on screen a player or enemy is drawn in (see _box), or null when it is
## not loaded or is behind the camera.
func _target_box(entity_type: int, id: int) -> Variant:
	if state == null:
		return null
	var local := state.local
	if entity_type == GameConstants.ENTITY_PLAYER and local != null and local.is_present() and id == local.id:
		return _player_box(local.render_position(), local.size, true)
	var entity := state.entities.find(entity_type, id)
	if entity.is_empty():
		return null
	var position := state.entities.render_position(entity)
	if entity_type == GameConstants.ENTITY_PLAYER:
		return _player_box(position, float(entity.get("size", GameConstants.PLAYER_SIZE)), false)
	return _box(world_projector, position, float(entity.get("size", 16)))


## A player's square: drawn at the render size scaled to its body (/size), like
## EntityQueue draws it, centred on its `body_size` hit square.
func _player_box(position: Vector2, body_size: float, snap: bool) -> Variant:
	var render_world := float(GameConstants.PLAYER_RENDER_SIZE) * (body_size / float(GameConstants.PLAYER_SIZE))
	var to_screen := world_projector if project_3d else get_viewport().get_canvas_transform()
	return _box(to_screen, position, render_world, snap, body_size)


func _place_ground(world: Vector2) -> Variant:
	return world_point.call(world, 0.0)


## The whole screen pixel `drop` world units straight down the screen from
## `world`'s spot, so what hangs under a body standing there stays under it at
## any orbit; null behind the camera.
func _place_under(world: Vector2, drop: float) -> Variant:
	var on_screen: Variant = world_point.call(world, 0.0)
	if not on_screen is Vector2:
		return null
	return (on_screen + Vector2(0.0, drop * world_scale.call(world, 0.0))).round()


## The square on screen a body of world_size at world_topleft takes, which its tag
## is laid around; null when an exact placement finds it behind the camera.
## In 3D the body is drawn centred on its hit point (`hit_size` square from
## world_topleft), at its full camera-facing size, so the square is too.
## `snap` off (remote players) keeps the tag on the body's sub-pixel position so the
## two glide together instead of the tag stair-stepping over a smoothly-moving body.
func _box(to_screen: Transform2D, world_topleft: Vector2, world_size: float, snap := true,
		hit_size := world_size) -> Variant:
	if not project_3d:
		var flat := world_size * to_screen.get_scale().x
		return Rect2(screen(to_screen, world_topleft, snap), Vector2(flat, flat))
	var centre := world_topleft + Vector2(hit_size, hit_size) * 0.5
	var on_screen: Variant = world_point.call(centre, 0.0)
	if not on_screen is Vector2:
		return null
	var size: float = world_size * world_scale.call(centre, 0.0)
	var at: Vector2 = on_screen - Vector2(size, size) * 0.5
	return Rect2(at.round() if snap else at, Vector2(size, size))


func tag_count() -> int:
	return _player_tags.size() + _enemy_tags.size()


## Hurt enemies' health bars drawn last frame.
func bar_count() -> int:
	return _bars.count()


## Immunity icons under enemies drawn last frame.
func mark_count() -> int:
	return _marks.count()


func _show_players(view: Rect2) -> void:
	var local := state.local
	var on: GameSettings = state.settings
	# Settings read once a frame, not once a player.
	var others_on := on.is_on("show_other_players")
	var chips_on := on.is_on("show_status_chips")
	var names_on := on.is_on("show_names")
	var bubbles_on := on.is_on("show_chat_bubbles")
	for id in state.entities.players:
		var player: Dictionary = state.entities.players[id]
		var is_local: bool = id == local.id
		if not is_local and not others_on:
			continue
		var position: Vector2 = local.render_position() if is_local \
			else state.entities.render_position(player)
		if not is_local and not view.has_point(position):
			continue
		var label: String = player.get("name", "")
		if is_local and label == "":
			label = local.name
		# Scale the tag to the player's body (/size), matching EntityQueue's render
		# size, so the name/bars stay pinned below a resized player.
		var body_size: float = local.size if is_local else float(player.get("size", GameConstants.PLAYER_SIZE))
		# Local player's tag stays snapped (crisp, camera-aligned); a remote player's
		# glides sub-pixel with its body so the two don't drift apart at low speed.
		var box: Variant = _player_box(position, body_size, is_local)
		if box == null:
			continue
		var size: float = box.size.x
		var tag: EntityTag = _player_tags.acquire(id)
		tag.show_player(box.position,
			size, label if names_on else "",
			NameColours.over_head(String(player.get("chat_role", "")), is_local, LOCAL_NAME),
			local.health if is_local else int(player.get("health", 0)),
			int(local.stats.get("hp", 0)) if is_local else int(player.get("max_health", 0)),
			local.mana if is_local else int(player.get("mana", 0)),
			int(local.stats.get("mp", 0)) if is_local else int(player.get("max_mana", 0)),
			(local.effects if is_local else player.get("effects", [])) if chips_on else [],
			(local.effect_stacks if is_local else player.get("effect_stacks", [])) if chips_on else [],
			state.bubbles.over(label) if bubbles_on else NO_BUBBLE, int(player.get("stars", 0)),
			String(player.get("guild", "")),
			content.worn_badge_texture(player) if content != null else null,
			local.barrier if is_local else int(player.get("barrier", 0)),
			local.banked if is_local else int(player.get("banked", 0)),
			local.banked_soon if is_local else int(player.get("banked_soon", 0)))
		chips += tag.chip_count()
		var column := tag.chip_column()
		if column.has_area():
			_player_chips[int(id)] = column
		if tag.has_bubble():
			bubbles += 1


## Whether an enemy's statuses put any chip over it: empty slots and invulnerability don't.
static func _has_chips(effects: Array) -> bool:
	for raw in effects:
		var id := int(raw)
		if id >= 0 and id != EnemyMarks.INVINCIBLE:
			return true
	return false


func _show_enemies(to_screen: Transform2D, view: Rect2) -> void:
	var chips_on := state.settings.is_on("show_status_chips")
	var blind := Blind.active(state)
	for id in state.entities.enemies:
		var enemy: Dictionary = state.entities.enemies[id]
		var position := state.entities.render_position(enemy)
		if not view.has_point(position) or (blind and Blind.hides(state, position, float(enemy.get("size", 16)))):
			continue
		var maximum: int = maxi(enemy.get("max_health", 1), 1)
		var health: int = enemy.get("health", maximum)
		var effects: Array = enemy.get("effects", NO_EFFECTS) if chips_on else NO_EFFECTS
		var immune: Array = enemy.get("immune_effects", NO_EFFECTS) if chips_on else NO_EFFECTS
		var marks := EnemyMarks.of(effects, immune)
		if health >= maximum and effects.is_empty() and marks.is_empty():
			continue
		var box: Variant = _box(to_screen, position, float(enemy.get("size", 16)))
		if box == null:
			continue
		var width: float = box.size.x
		var at: Vector2 = box.position
		# The bar is the wound, not the creature: only a hurt enemy has one.
		if health < maximum:
			_bars.add(at, width, EntityTag.fraction(health, maximum))
		if not marks.is_empty():
			_marks.add(at, width, marks)
		# A tag only for the chips; it draws no bar of its own (full health passed).
		if _has_chips(effects):
			var tag: EntityTag = _enemy_tags.acquire(id)
			tag.show_enemy(at, width, maximum, maximum, effects, enemy.get("effect_stacks", NO_EFFECTS))
			chips += tag.chip_count()
