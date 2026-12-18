class_name SinkDust
extends RefCounted

## Sand kicked up round a body going down into a sinking tile (data.sinks): grains
## of the tile's own colours thrown up and out from the surface line at its feet
## for as long as it is still sinking. Once it is all the way down, or climbing back
## out, the sand settles. Every drawn player throws it, ours and others'.

const GRAINS_PER_SECOND := 60.0
## Past this many live grains new ones are dropped, so a crowd in a pit stays cheap.
const SOFT_CAP := 384
## How far the depth must have gone down since last frame to count as sinking.
const SINKING_EPSILON := 0.0005
## Grain travel, world px/s; the field's drag stops them within ~20px.
const SPEED_MIN := 25.0
const SPEED_MAX := 65.0
const LIFE_MIN := 0.35
const LIFE_MAX := 0.7
const PIXEL_MIN := 2.0
const PIXEL_MAX := 3.5
## Up to this many colours read off the tile; an 8x8 tile has 64.
const SAMPLE_MAX := 64
## Grains leave the surface within this share of the body's width, centred on it.
const SPREAD := 1.1
## Thrown away from the body's middle, this far above the ground in radians: low and
## out to the sides, so the spray rings the body instead of covering it.
const RISE_MIN := 0.25
const RISE_MAX := 1.0
## Sand, for when a tile's art can't be read.
static var SAND := PackedColorArray([
	Color("dcb66c"), Color("c49a52"), Color("ae8444"), Color("f0d79a")])

var grains := ParticleField.new()
var rng := RandomNumberGenerator.new()

var _content: GameData
## Player id -> depth last frame, 0 to 1.
var _depth := {}
## Player id -> fraction of a grain owed into the next frame.
var _owed := {}
## Tile id -> its sampled colours.
var _palettes := {}
var _no_bullets := {}


func _init(content: GameData = null) -> void:
	_content = content


func clear() -> void:
	grains.clear()
	_depth.clear()
	_owed.clear()


## Throws this frame's sand for every player sinking now, then steps the grains.
func advance(delta: float, state: RealmState) -> void:
	if _content != null and delta > 0.0:
		var seen := {}
		var show_others := state.settings == null or state.settings.is_on("show_other_players")
		for id in state.entities.players:
			var is_local: bool = id == state.local.id
			if not is_local and not show_others:
				continue
			var player: Dictionary = state.entities.players[id]
			var meter: ExposureMeter = state.movement.exposure() if is_local else player.get("exposure")
			if meter == null:
				continue
			var at: Vector2 = state.local.render_position() if is_local \
				else state.entities.render_position(player)
			var size := float(state.local.size) if is_local else float(player.get("size", GameConstants.PLAYER_SIZE))
			var depth := state.tiles.submersion(at, GameConstants.PLAYER_SIZE, meter)
			seen[id] = true
			_throw(id, depth, at, size, meter.tile_id, delta)
		for id in _depth.keys():
			if not seen.has(id):
				_depth.erase(id)
				_owed.erase(id)
	grains.advance(delta, _no_bullets)


func _throw(id: int, depth: float, at: Vector2, size: float, tile_id: int, delta: float) -> void:
	var before: float = _depth.get(id, depth)
	_depth[id] = depth
	if depth >= 1.0 or depth - before < SINKING_EPSILON or not _content.tile_sinks(tile_id):
		_owed[id] = 0.0
		return
	var owed: float = _owed.get(id, 0.0) + GRAINS_PER_SECOND * delta
	var count := int(owed)
	_owed[id] = owed - count
	var palette := _palette(tile_id)
	var surface := at.y + size
	for i in count:
		if grains.count >= SOFT_CAP:
			return
		var side := rng.randf_range(-0.5, 0.5)
		var x := at.x + size * (0.5 + side * SPREAD)
		var rise := rng.randf_range(RISE_MIN, RISE_MAX)
		var outward := 1.0 if side >= 0.0 else -1.0
		var velocity := Vector2(cos(rise) * outward, -sin(rise)) * rng.randf_range(SPEED_MIN, SPEED_MAX)
		# Lit grains in the air read against the shaded sand they leave.
		var colour: Color = palette[rng.randi() % palette.size()].lightened(rng.randf_range(0.1, 0.4))
		var pixel := rng.randf_range(PIXEL_MIN, PIXEL_MAX)
		grains.spawn(Vector2(x, surface - rng.randf_range(0.0, 2.0)), velocity,
			rng.randf_range(LIFE_MIN, LIFE_MAX), pixel, pixel * 0.5, colour)


func _palette(tile_id: int) -> PackedColorArray:
	if not _palettes.has(tile_id):
		_palettes[tile_id] = HitBurst.sample(_content.tile_texture(tile_id), SAND, SAMPLE_MAX)
	return _palettes[tile_id]
