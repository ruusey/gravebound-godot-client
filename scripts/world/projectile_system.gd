class_name ProjectileSystem
extends RefCounted

## Every bullet in the world, simulated rather than streamed.
##
## The server sends a bullet's spawn parameters once and nothing after that,
## so this advances them locally with the same integrator the server runs.
## Locally predicted shots live in the same table under negative ids.

## Hit-circle radius = size * this, for both bullet and enemy. Mirrors the
## server's GlobalConstants.HIT_RADIUS_FACTOR / circleHit so the client's
## predicted despawn lands where the server's damage does.
const HIT_RADIUS_FACTOR := 0.475
## A non-pierce bullet freezes at impact and lingers this long before the local
## fallback removes it, in case the server's Unload is slow.
const CONSUME_LINGER_MS := 50
## A LINE_SEGMENT wall is a persistent, server-authoritative hazard removed by the
## server's Unload, not by travel. The normal 10s enemy-bullet backstop is clocked
## from receipt (not the server's spawn tick) and short enough to erase a wall the
## server still keeps in our ledger and damages us with -- an invisible wall it never
## re-sends. Walls get a far longer backstop so only the Unload normally removes them,
## while a genuinely lost Unload is still swept up eventually. The server hard-caps a
## wall's life at 10s, so this never fires during a live one.
const WALL_FALLBACK_LIFETIME_MS := 30_000
const NO_TILES := {}
## A collision-layer tile, for bullets: open (no collision), solid (a tree or prop:
## stops all but PASS_THROUGH_TERRAIN shots) or a wall (stops every shot).
const TERRAIN_OPEN := 0
const TERRAIN_SOLID := 1
const TERRAIN_WALL := 2
## The server re-applies a LINE_SEGMENT wall's hit to a player still touching it
## this often (ServerCombatHelper.HAZARD_HIT_INTERVAL_TICKS).
const HAZARD_HIT_INTERVAL_TICKS := 16
## Traits that need more than the inlined motion in advance().
const TRACKED_MOTION := ProjectileKind.TRAIT_SPEED_CURVE | ProjectileKind.TRAIT_HOMING \
	| ProjectileKind.TRAIT_ANCHORED

var bullets := {}
## Round-trip time, used to fast-forward freshly received bullets.
var latency_ms := 0.0
## A smoothed round-trip, so a single RTT spike can't teleport a just-loaded
## bullet a quarter-second forward in one frame (a visible spawn jump).
var _catchup_latency := 0.0

var _player: LocalPlayer
var _content: GameData
var _clock: Callable
var _shot_counter := 0
## Live local predictions (id -> bullet), the only bullets a server copy can claim
## or an Unload can reach through server_id; kept so neither scans every bullet.
var _predictions := {}
## Enemy shots that slow on hit (id -> slow ms), so the movement predictor's
## per-tick test walks these and not every bullet; and the ones already seen to
## hit us (id -> input seq), so each lands once and a wall once per interval.
var _slowing := {}
## Trap shots that show a trigger ring, by bullet id, noted as they arrive: drawing walks
## these few instead of testing every bullet each frame. See live_traps.
var _traps := {}
var _slow_hits := {}
## When advance() last moved the shots, and the slowing shots loaded since (which
## the load already ran up to its own now): prediction probes before the frame's
## advance, so every other shot still stands where the last frame left it.
var _advanced_ms := -1
var _loaded_since_advance := {}
## tile id -> TERRAIN_OPEN/SOLID/WALL, once the content has loaded.
var _tile_terrain := {}
## Scratch lists reused every frame: what advance() drops, and the own shots that
## hit prediction tests.
var _dropped: Array = []
var _own_live: Array[Projectile] = []
## Enemy centre/reach snapshot reused across _predict_hits calls, so the prediction
## pass doesn't reallocate both Packed arrays every frame it runs.
var _enemy_centres := PackedVector2Array()
var _enemy_reaches := PackedFloat32Array()
## Client-side hit prediction is O(own-bullets x enemies); it only consumes a
## non-pierce shot a few ms before the server's Unload, so on the web renderer we
## run it every 3rd frame instead of every frame. Native runs it every frame.
var _web := OS.has_feature("web")
var _predict_frame := 0
## Homing and anchored bullets steer toward / stick to an entity, so the
## simulation needs the roster. Optional: a system built without one simply
## leaves those bullets flying straight.
var _entities: EntityRegistry
## Terrain, for the wall/prop collision test. Optional: without it bullets don't
## predict terrain hits and fall back to waiting on the server's Unload.
var _tiles: TileMapState


func _init(player: LocalPlayer, content: GameData,
		clock: Callable = func() -> int: return Time.get_ticks_msec(),
		entities: EntityRegistry = null, tiles: TileMapState = null) -> void:
	_player = player
	_content = content
	_clock = clock
	_entities = entities
	_tiles = tiles


func clear() -> void:
	bullets.clear()
	_predictions.clear()
	_slowing.clear()
	_traps.clear()
	_slow_hits.clear()
	_loaded_since_advance.clear()


## A locally predicted bullet, registered so its server copy can claim it.
func add_prediction(local_id: int, bullet: Projectile) -> void:
	bullets[local_id] = bullet
	_predictions[local_id] = bullet
	_note_trap(local_id, bullet)


## Adopts the bullets in a LoadPacket, skipping any we already drew locally.
func apply_load(data: Dictionary) -> void:
	var now: int = _clock.call()
	# EMA the round-trip before it drives catch-up, so a lag spike doesn't jerk a
	# freshly loaded bullet forward.
	_catchup_latency = _catchup_latency * 0.8 + latency_ms * 0.2
	for wire in data.get("bullets", []):
		var id := int(wire.get("id", 0))
		if bullets.has(id):
			continue
		if not _predictions.is_empty() and ShotPredictor.claim(_predictions, wire, id, _player.id):
			# Already on screen as a prediction; adopting the server copy too
			# would draw the same bullet twice.
			continue
		var bullet := Projectile.from_wire(wire, now)
		if _content != null:
			_content.note_projectile_group(bullet.group_id)
		if _entities != null and bullet.flag_bits & (1 << ProjectileKind.ANCHORED):
			ProjectileTracking.capture_anchor(bullet, _entities, _player)
		ProjectileMotion.catch_up(bullet, _catchup_latency * 0.5, now)
		bullets[id] = bullet
		_note_shooter(wire)
		_note_slowing(bullet)
		_note_trap(id, bullet)


func _note_trap(id: int, bullet: Projectile) -> void:
	if _content != null and not _content.projectiles_art.fx(bullet.group_id)["trigger"].is_empty():
		bullet.trap = true
		_traps[id] = bullet


## The trap shots still in play (see _traps); any since gone are dropped here.
func live_traps() -> Dictionary:
	if _traps.is_empty():
		return _traps
	for id in _traps.keys():
		if bullets.get(id) != _traps[id]:
			_traps.erase(id)
	return _traps


func _note_slowing(bullet: Projectile) -> void:
	if _content == null or bullet.src_entity_id == _player.id:
		return
	if _entities != null and _entities.players.has(bullet.src_entity_id):
		return
	var slow_ms := _content.slow_ms(bullet.group_id)
	if slow_ms > 0:
		_slowing[bullet.id] = slow_ms
		_loaded_since_advance[bullet.id] = true


## How long the enemy shot touching a player whose top-left is `position` slows
## them, in ms, or 0 -- the server's own tests, at the instant input `seq` was
## predicted. The server judges an enemy shot where this client saw it (rewound by
## half the round trip, the same half our catch-up runs bullets ahead), so a shot
## touching the predicted player here is the one the server lands on that input:
## a swept circle over the shot's last tick, or a wall's capsule. Each shot is
## tested where it is now, run on from where the last frame's advance left it.
func slowing_hit_ms(position: Vector2, size: int, seq: int) -> int:
	if _slowing.is_empty():
		return 0
	var centre := position + Vector2(size, size) * 0.5
	var body := size * HIT_RADIUS_FACTOR
	var longest := 0
	var spared := Attunement.spared_bits(_player.effects)
	var stale_ticks := 0.0
	if _advanced_ms >= 0:
		stale_ticks = clampf(float(int(_clock.call()) - _advanced_ms), 0.0, 100.0) \
			* GameConstants.TICK_RATE / 1000.0
	for id in _slowing.keys():
		var bullet: Projectile = bullets.get(id)
		if bullet == null:
			_slowing.erase(id)
			_slow_hits.erase(id)
			continue
		if spared & bullet.flag_bits:
			continue
		var reach := bullet.size * HIT_RADIUS_FACTOR + body
		var half := bullet.size * 0.5
		var step := Vector2(sin(bullet.angle), cos(bullet.angle)) * bullet.magnitude
		var bullet_centre := bullet.pos + Vector2(half, half)
		if not _loaded_since_advance.has(id):
			bullet_centre += step * stale_ticks
		var start: Vector2
		var end: Vector2
		if bullet.flag_bits & (1 << ProjectileKind.LINE_SEGMENT):
			if seq - int(_slow_hits.get(id, -HAZARD_HIT_INTERVAL_TICKS)) < HAZARD_HIT_INTERVAL_TICKS:
				continue
			var across := Vector2(cos(bullet.angle), -sin(bullet.angle)) * bullet.length * 0.5
			start = bullet_centre + across
			end = bullet_centre - across
		else:
			if _slow_hits.has(id):
				continue
			start = bullet_centre - step
			end = bullet_centre
		if Geometry2D.get_closest_point_to_segment(centre, start, end).distance_squared_to(centre) \
				>= reach * reach:
			continue
		_slow_hits[id] = seq
		longest = maxi(longest, int(_slowing[id]))
	return longest


## A bullet carries the id of whoever fired it, which is the only way a
## remote player's swing is knowable -- no packet announces one. The local
## player starts its own pose on input, so its own shots coming back from the
## server must not restart it mid-swing.
func _note_shooter(wire: Dictionary) -> void:
	if _entities == null:
		return
	var source := int(wire.get("srcEntityId", 0))
	if source == 0 or source == _player.id:
		return
	var angle := float(wire.get("angle", 0.0))
	# The shooter is a remote player OR an enemy -- note_attack no-ops on the dict
	# that doesn't hold the id, so try both and the right one plays its swing.
	RemoteAnimation.note_attack(_entities.players, source, angle)
	RemoteAnimation.note_attack(_entities.enemies, source, angle)
	# A remote player's swing is audible too (not the bullet-hell of enemies); the
	# shot origin places it. Sfx throttles a multishot volley down to one sound.
	if _entities.players.has(source):
		var pos: Dictionary = wire.get("pos", {})
		Sfx.remote_attack(source, Vector2(pos.get("x", 0.0), pos.get("y", 0.0)))


func apply_unload(data: Dictionary) -> void:
	var ids: Array = data.get("bullets", [])
	if ids.is_empty():
		return
	var gone := {}
	for value in ids:
		var id := int(value)
		bullets.erase(id)
		gone[id] = true
	# A prediction that claimed one of these server bullets goes with it.
	for local_id in _predictions.keys():
		if gone.has((_predictions[local_id] as Projectile).server_id) or not bullets.has(local_id):
			bullets.erase(local_id)
			_predictions.erase(local_id)


## Advances every bullet by one frame and drops the expired ones.
##
## The hottest loop in the client: what each bullet is gets read off its cached
## traits, and dropped ids are erased after the walk instead of iterating a
## copied key list.
func advance(delta: float) -> void:
	var now: int = _clock.call()
	_advanced_ms = now
	_loaded_since_advance.clear()
	if bullets.is_empty():
		return
	var bullet_scale := delta * GameConstants.TICK_RATE
	var tracking := _entities != null
	var solid := _solid_layer()
	_dropped.clear()
	_own_live.clear()
	var walls := not solid.is_empty()
	var tile_size := float(GameConstants.TILE_SIZE)
	for bullet: Projectile in bullets.values():
		# Cross-script static calls cost ten member reads in GDScript, so the cached
		# traits are read here directly and resolved only on first sight, and the
		# motion below is ProjectileMotion's, inlined.
		var traits := bullet.traits
		if traits < 0 or not traits & ProjectileKind.TRAIT_OWNER_RESOLVED:
			traits = _resolve_traits(bullet)
		# A non-pierce bullet that predicted a hit is frozen at the impact point
		# (not flying through the enemy) and lingers briefly before the local
		# fallback removes it; the server's Unload normally removes it first.
		if traits & ProjectileKind.TRAIT_CONSUMED:
			if now - bullet.consumed_at > CONSUME_LINGER_MS:
				_dropped.append(bullet.id)
			continue
		if traits & TRACKED_MOTION:
			# Order matches the server tick: steer, integrate, then re-anchor.
			if tracking and traits & ProjectileKind.TRAIT_HOMING:
				ProjectileTracking.steer(bullet, _entities, _player, bullet_scale)
			ProjectileMotion.step(bullet, bullet_scale, now)
			if tracking and traits & ProjectileKind.TRAIT_ANCHORED:
				ProjectileTracking.anchor(bullet, _entities, _player)
		elif traits & ProjectileKind.TRAIT_PARAMETRIC:
			var amplitude := bullet.amplitude
			var previous := amplitude * sin(deg_to_rad(bullet.time_step))
			bullet.time_step = fmod(bullet.time_step + bullet.frequency * bullet_scale, 360.0)
			var offset_delta := amplitude * sin(deg_to_rad(bullet.time_step)) - previous
			if bullet.invert:
				offset_delta = -offset_delta
			var angle := bullet.angle
			var forward := bullet.magnitude * bullet_scale
			var sine := sin(angle)
			var cosine := cos(angle)
			bullet.pos += Vector2(sine * forward + cosine * offset_delta,
				cosine * forward - sine * offset_delta)
			bullet.traveled += forward
		elif traits & ProjectileKind.TRAIT_ORBITAL:
			var turn := deg_to_rad(bullet.frequency * bullet_scale)
			var phase := bullet.orbit_phase + turn
			bullet.orbit_phase = phase
			bullet.pos = bullet.orbit_centre + Vector2(cos(phase), sin(phase)) * bullet.orbit_radius
			bullet.traveled += bullet.orbit_radius * absf(turn)
		else:
			var step_size := bullet.magnitude * bullet_scale
			if traits & ProjectileKind.TRAIT_SPINS:
				# A spinner turns every frame, so its heading is never cacheable.
				bullet.angle += deg_to_rad(bullet.frequency * bullet_scale)
				var angle := bullet.angle
				bullet.pos += Vector2(sin(angle) * step_size, cos(angle) * step_size)
			else:
				# A straight shot's heading is constant, so the trig runs once and
				# the cached unit vector carries every later frame.
				if bullet.heading_angle != bullet.angle:
					bullet.heading = Vector2(sin(bullet.angle), cos(bullet.angle))
					bullet.heading_angle = bullet.angle
				bullet.pos += bullet.heading * step_size
			bullet.traveled += absf(step_size)
		# _should_drop_locally, inlined for everything but a LINE_SEGMENT wall.
		var drop := false
		if traits & ProjectileKind.TRAIT_LINE_SEGMENT:
			drop = _should_drop_locally(bullet, traits, now, solid)
		else:
			if walls:
				var half := bullet.size * 0.5
				var pos := bullet.pos
				var tile_id: int = solid.get(Vector2i(floori((pos.x + half) / tile_size),
					floori((pos.y + half) / tile_size)), -1)
				drop = tile_id > 0 and _in_wall(bullet, traits, solid)
			if not drop:
				drop = (now - bullet.created_ms) > ProjectileMotion.MAX_LIFETIME_MS \
					or (traits & ProjectileKind.TRAIT_OWN and bullet.traveled > bullet.range)
		if drop:
			_dropped.append(bullet.id)
		elif traits & ProjectileKind.TRAIT_OWN and not bullet.trap \
				and not traits & (ProjectileKind.TRAIT_PIERCES | ProjectileKind.TRAIT_HOMING):
			# A trap lies still until it arms and the server springs it, so it is
			# never hit-predicted: an enemy near where it landed consumed it here
			# within 50ms -- inside its landing delay, so it was never drawn.
			_own_live.append(bullet)
	for id in _dropped:
		bullets.erase(id)
		_predictions.erase(id)
	if _own_live.is_empty():
		return
	if _web:
		_predict_frame = (_predict_frame + 1) % 3
		if _predict_frame == 0:
			_predict_hits(now)
	else:
		_predict_hits(now)


## Whether to drop a bullet from the local table on our own, WITHOUT a server Unload.
## Our OWN shots (local predictions, or player-flagged copies) are predicted for snappy
## feedback: they expire at max range and stop at walls locally. ENEMY shots are
## server-authoritative: the client removes them only on a wall hit (which the server
## mirrors exactly) or the Unload, so it can never hide a bullet the server keeps flying
## into us (that was the "die to an invisible projectile" bug: client-side range/lifetime
## GUESSES dropped an enemy bullet the server kept alive -- terrain is not a guess). A hard
## 10s lifetime cap stays as a backstop for the rare case an Unload is never delivered.
func _should_drop_locally(bullet: Projectile, traits: int, now: int, solid: Dictionary) -> bool:
	# A LINE_SEGMENT beam/wall is server-authoritative no matter who fired it -- removed by
	# the server's Unload, with the long cap only as a backstop. It must NOT take the
	# own-shot path below: a stationary beam never expires by range, so a player's own beam
	# would otherwise sit on screen for the full MAX_LIFETIME instead of clearing on Unload.
	if traits & ProjectileKind.TRAIT_LINE_SEGMENT:
		return (now - bullet.created_ms) > WALL_FALLBACK_LIFETIME_MS
	if traits & ProjectileKind.TRAIT_OWN:
		return bullet.traveled > bullet.range \
			or (now - bullet.created_ms) > ProjectileMotion.MAX_LIFETIME_MS \
			or _in_wall(bullet, traits, solid)
	# Enemy shots are server-authoritative, but a wall stops them on the server too
	# (proccessTerrainHit), so mirroring that ONE rule client-side is safe: the bullet the
	# server keeps flying is one that did not hit a wall, which _in_wall leaves alone.
	if _in_wall(bullet, traits, solid):
		return true
	return (now - bullet.created_ms) > ProjectileMotion.MAX_LIFETIME_MS


## A bullet WE are responsible for: our own local prediction, or one the server attributes
## to us. NEVER keyed on the id's sign -- server bullet ids are random longs that are often
## negative, so an enemy bullet routinely has a negative id and must not be taken for ours.
## A Codex ally bolt carries the owner's id for kill credit, which would read as ours,
## but it's server-authoritative, not a local prediction, so it is never culled, claimed
## or hit-predicted here.
## The bullet's traits plus whether it is ours, which depends on who we are and so
## is resolved here rather than in ProjectileKind.
func _resolve_traits(bullet: Projectile) -> int:
	var traits := ProjectileKind.traits(bullet) | ProjectileKind.TRAIT_OWNER_RESOLVED
	if _is_own_shot(bullet, traits):
		traits |= ProjectileKind.TRAIT_OWN
	if bullet.consumed:
		traits |= ProjectileKind.TRAIT_CONSUMED
	if traits & ProjectileKind.TRAIT_PREDICTED:
		_predictions[bullet.id] = bullet
	bullet.traits = traits
	return traits


func _is_own_shot(bullet: Projectile, traits: int) -> bool:
	if traits & ProjectileKind.TRAIT_ALLY:
		return false
	return traits & (ProjectileKind.TRAIT_PREDICTED | ProjectileKind.TRAIT_PLAYER_SHOT) != 0 \
		or bullet.src_entity_id == _player.id


## The collision layer this frame, or an empty table when there is no terrain to test.
func _solid_layer() -> Dictionary:
	if _tiles == null or _content == null:
		return NO_TILES
	return _tiles.layers.get(GameConstants.COLLISION_LAYER, NO_TILES)


## Mirrors the server's proccessTerrainHit: a bullet dies the instant its centre enters
## a collision-layer tile that has collision. A wall stops every bullet; a solid prop
## (a tree, a rock) stops all but PASS_THROUGH_TERRAIN shots. Removed locally so a shot
## stops at the wall instead of sailing through it until the server's Unload arrives.
func _in_wall(bullet: Projectile, traits: int, solid: Dictionary) -> bool:
	if solid.is_empty():
		return false
	var half := bullet.size * 0.5
	var pos := bullet.pos
	var tile_id: int = solid.get(Vector2i(floori((pos.x + half) / GameConstants.TILE_SIZE),
		floori((pos.y + half) / GameConstants.TILE_SIZE)), -1)
	if tile_id <= 0:
		return false
	var terrain: Variant = _tile_terrain.get(tile_id)
	if terrain == null:
		terrain = TERRAIN_OPEN
		if _content.tile_has_collision(tile_id):
			terrain = TERRAIN_WALL if _content.tile_is_wall(tile_id) else TERRAIN_SOLID
		if _content.ready:
			_tile_terrain[tile_id] = terrain
	if terrain == TERRAIN_WALL:
		return true
	return terrain == TERRAIN_SOLID and not traits & ProjectileKind.TRAIT_PASSES_TERRAIN


## Client-side predicted bullet-vs-enemy hits for our own non-pierce shots, mirroring
## the server's circleHit and the web client. It ONLY freezes a bullet at impact so it
## stops on the first enemy instead of visually piercing -- damage, HP and despawn stay
## server-authoritative. Runs over the own shots advance() collected, against each
## enemy's centre and reach snapshotted once.
func _predict_hits(now: int) -> void:
	if _entities == null or _entities.enemies.is_empty():
		return
	_enemy_centres.clear()
	_enemy_reaches.clear()
	for enemy_id in _entities.enemies:
		var enemy: Dictionary = _entities.enemies[enemy_id]
		var enemy_size := float(enemy.get("size", GameConstants.TILE_SIZE))
		_enemy_centres.append(_entities.sampled_position(enemy) + Vector2(enemy_size, enemy_size) * 0.5)
		_enemy_reaches.append(enemy_size * HIT_RADIUS_FACTOR)
	var enemy_count := _enemy_centres.size()
	for bullet in _own_live:
		var size := float(bullet.size)
		var radius := size * HIT_RADIUS_FACTOR
		var centre := bullet.pos + Vector2(size, size) * 0.5
		for i in enemy_count:
			var reach := radius + _enemy_reaches[i]
			if centre.distance_squared_to(_enemy_centres[i]) < reach * reach:
				bullet.consumed = true
				bullet.consumed_at = now
				bullet.traits |= ProjectileKind.TRAIT_CONSUMED
				break


## The projectile group a basic attack fires. The equipped item carries it on
## the wire; content is the fallback for an item sent without damage data.
func weapon_projectile_group() -> int:
	var weapon := _player.equipped_weapon()
	if weapon.is_empty():
		return 0
	var group_id := int(weapon.get("damage", {}).get("projectileGroupId", 0))
	if group_id == 0 and _content != null:
		group_id = _content.item_projectile_group(int(weapon.get("itemId", -1)))
	return group_id


## One counter for every predicted shot, weapon or ability, so their local
## ids never collide.
func claim_shot_number() -> int:
	_shot_counter += 1
	return _shot_counter


## The ability our basic attacks throw in place of the weapon's shot right now (Blade Fury), or 0.
func thrown_ability() -> int:
	return 0 if _content == null else _content.abilities.basic_attack_ability(_player.class_id, _player.effects)


## Fires a basic attack at a world point, spawning predicted bullets straight
## away -- except for a melee weapon, whose swing is an invisible server-side
## AoE with nothing travelling to predict: the wielder's swing animation is
## the whole of it, as in the web client. A weapon whose group is negative
## fires nothing itself -- its item script is the attack -- so it too predicts
## nothing but still sends the shot. Under Blade Fury every weapon throws the
## ability's own projectile instead. Returns the PlayerShootPacket payload,
## or {} when there is nothing to fire.
func fire_basic_attack(target: Vector2) -> Dictionary:
	if not _player.is_present() or _content == null:
		return {}
	var thrown := thrown_ability()
	var group_id := weapon_projectile_group() if thrown == 0 else _content.abilities.projectile_group(thrown)
	if group_id == 0:
		return {}
	var definitions := _content.projectiles_in_group(group_id)
	if definitions.is_empty() and group_id > 0:
		return {}

	var centre := _player.centre()
	var base_angle := ProjectileAngle.aim(centre, target)
	var shot := claim_shot_number()
	_player.face_toward(target - centre)
	_player.attack.begin(target - centre)

	var weapon := _player.equipped_weapon()
	var archetype := _content.archetype_for_item(int(weapon.get("itemId", -1)))
	# Match the server's bullet count and speed: a gem can add bullets or hasten them.
	var gem := GemCatalog.shot_effect(int(weapon.get("gemstoneType", 0)))
	if thrown != 0:
		archetype = {}
		gem = {}
	# A LINE_SEGMENT beam is a stationary, server-authoritative hazard, like an enemy
	# beam -- never locally predicted. A predicted copy drew a SECOND beam along the
	# client's aim angle, a quarter turn off the server's segment axis, and because a
	# stationary bullet never expires by range it lingered for the full MAX_LIFETIME.
	# Draw only the server's copy, removed by its Unload, exactly as enemy beams are.
	var is_beam := definitions.any(func(d: Dictionary) -> bool:
		return ProjectileKind.definition_has_flag(d, ProjectileKind.LINE_SEGMENT))
	# A SPEED_RAMP/SPEED_DECAY/BOOMERANG shot is not predicted either: its speed is a wall-clock
	# curve off the spawn time, which a local prediction (stamped at the click, ahead of
	# the server's spawn) runs out of phase, so the predicted bolt accelerates away from
	# the authoritative one and the hit lands nowhere near the bolt you see. The server's
	# copy drives it instead, fast-forwarded to match on arrival (ProjectileMotion.catch_up).
	var is_speed_curve := definitions.any(func(d: Dictionary) -> bool:
		return ProjectileKind.definition_has_flag(d, ProjectileKind.SPEED_RAMP) \
			or ProjectileKind.definition_has_flag(d, ProjectileKind.SPEED_DECAY) \
			or ProjectileKind.definition_has_flag(d, ProjectileKind.BOOMERANG))
	# Origin is the body centre (matches the server's getCenteredPosition), so a
	# resized player (/size) still fires from the middle of the sprite rather than
	# its top-left corner.
	if not definitions.is_empty() and not bool(archetype.get("melee", false)) 			and not is_beam and not is_speed_curve:
		var predicted := ShotPredictor.build(shot, group_id, definitions,
			base_angle, centre, archetype, _clock.call(),
			int(gem.get("extra_projectiles", 0)), float(gem.get("projectile_speed", 1.0)))
		bullets.merge(predicted)
		_predictions.merge(predicted)

	return {
		"projectileId": shot,
		"projectileGroupId": group_id,
		"destX": target.x,
		"destY": target.y,
		"srcX": centre.x,
		"srcY": centre.y,
	}
