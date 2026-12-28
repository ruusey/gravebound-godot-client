class_name AbilityState
extends RefCounted

## Skill points, cooldowns, and what is being cast or has just landed.
##
## Points and levels arrive on UpdatePacket; a cast in progress on
## AbilityCastStartPacket; an effect that has resolved on CreateEffectPacket.
## The cooldowns are the client's own, kept so that a spammed key does not
## burn mana on sends the server would silently refuse -- it answers a
## refused cast with nothing at all, which is why the web client gates on
## its overlay before sending.

const SLOTS := 4
## The slot an AbilityCooldownPacket gives the class passive's cooldown.
const PASSIVE_SLOT := 4
## The two persistent-refresh effects (blade orbit, blade blender): the
## server re-sends one every ~250ms while it runs, and only the newest of
## each may draw, or they stack at different phases and jitter.
const PERSISTENT_TYPES := [EffectType.BLADE_ORBIT, EffectType.BLADE_BLENDER]
## How long the cast-range ring lingers; the web client's showCastRing.
const RING_MS := 700
## Hard ceiling on concurrent landed effects. A crowd of companions can otherwise
## pile these up faster than they expire; past the cap the oldest is dropped so the
## per-frame draw + expire stays bounded.
const MAX_EFFECTS := 96

var available_points := 0
var invested: Array = [0, 0, 0, 0]
## Bumped when the points or levels change, so the bar redraws only then.
var version := 0
var cooldown_until: Array = [0, 0, 0, 0]
var cooldown_total: Array = [0, 0, 0, 0]
## Shots already fired from each slot's volley, and when an unfinished one refills
## (the server's AbilityVolleyState).
var volley_fired: Array = [0, 0, 0, 0]
var volley_refill_at: Array = [0, 0, 0, 0]
## The class passive's cooldown, started by the server when the passive fires.
var passive_until := 0
var passive_total := 0
## Which slots hold a toggle ability that is switched on, from AbilityTogglePacket.
var toggled: Array = [false, false, false, false]
var global_until := 0
## playerId -> {"ability": id, "pos": the arc's middle, "shape": AbilityCatalog.arc_shield,
## filled in by AbilityCaster}, from ArcShieldPacket.
var shields := {}
## The local player's raised shield, drawn from the cursor rather than the
## server's echo: {"ability": id, "aim": world point, "shape": its arc, "angle" and
## "distance": where it has drifted to round the player}, or empty.
var local_shield := {}
## playerId -> the cast in progress.
var casts := {}
var effects: Array = []
var rings: Array = []

var _clock: Callable


func _init(clock: Callable = func() -> int: return Time.get_ticks_msec()) -> void:
	_clock = clock


func now() -> int:
	return _clock.call()


func clear() -> void:
	available_points = 0
	invested = [0, 0, 0, 0]
	cooldown_until = [0, 0, 0, 0]
	cooldown_total = [0, 0, 0, 0]
	volley_fired = [0, 0, 0, 0]
	volley_refill_at = [0, 0, 0, 0]
	passive_until = 0
	passive_total = 0
	toggled = [false, false, false, false]
	global_until = 0
	shields.clear()
	local_shield = {}
	casts.clear()
	effects.clear()
	rings.clear()
	version += 1


## The skill-point half of an UpdatePacket, ours only.
func apply_update(data: Dictionary, local_id: int) -> void:
	if int(data.get("playerId", 0)) != local_id:
		return
	available_points = int(data.get("availableSkillPoints", 0))
	for slot in SLOTS:
		invested[slot] = int(data.get("investedSlot%d" % slot, 0))
	version += 1


## Someone began a timed cast. The local caster already posed when it sent
## the packet; a remote one gets its swing from here, aimed at the target,
## the way the web client drives remotes off this packet. A duration of 0 is
## the server calling that player's cast off (SILENCED).
func apply_cast_start(data: Dictionary, entities: EntityRegistry, local_id: int) -> void:
	var duration := int(data.get("durationMs", 0))
	var id := int(data.get("playerId", 0))
	if duration <= 0:
		casts.erase(id)
		return
	var target := Vector2(data.get("worldTargetX", 0.0), data.get("worldTargetY", 0.0))
	casts[id] = {"ability_id": int(data.get("abilityId", 0)), "slot": int(data.get("slot", 0)),
		"started": now(), "duration_ms": duration, "target": target}
	var caster: Dictionary = entities.players.get(id, {})
	if id != local_id and not caster.is_empty():
		var centre := entities.render_position(caster) + Vector2.ONE * float(caster.get("size", 0)) * 0.5
		caster["attack"].begin(target - centre)


## The AoE melee visuals land at the strike point and carry no direction on
## the wire, so the caster's centre is stamped here, once, as `origin` --
## that is the axis a thrust or a sweep leans on. Snapshotted at landing
## rather than read each frame so the strike holds its heading as the
## caster moves on.
func apply_effect(data: Dictionary, entities: EntityRegistry = null, local: LocalPlayer = null) -> void:
	var kind := int(data.get("effectType", 0))
	if kind in PERSISTENT_TYPES:
		effects = effects.filter(func(fx: Dictionary) -> bool: return fx["type"] != kind)
	var owner := int(data.get("ownerId", 0))
	var fx := {"type": kind, "pos": Vector2(data.get("posX", 0.0), data.get("posY", 0.0)),
		"radius": float(data.get("radius", 0.0)), "duration_ms": int(data.get("duration", 0)),
		"target": Vector2(data.get("targetPosX", 0.0), data.get("targetPosY", 0.0)),
		"tier": int(data.get("tier", 0)), "color": int(data.get("color", 0)), "owner": owner,
		"started": now()}
	if kind == EffectType.MELEE_SWING:
		fx["duration_ms"] = FxMeleeSwing.hold_ms(fx["tier"], fx["duration_ms"])
	var origin := _caster_centre(owner, entities, local)
	if origin != Vector2.INF:
		fx["origin"] = origin
	effects.append(fx)


## Our own melee swing, drawn on the click: the server no longer echoes it back.
func add_swing(at: Vector2, from: Vector2, size: float, archetype: int) -> void:
	effects.append({"type": EffectType.MELEE_SWING, "pos": at, "radius": size,
		"duration_ms": FxMeleeSwing.hold_ms(archetype, 0), "target": from,
		"tier": archetype, "owner": 0, "started": now()})
	if effects.size() > MAX_EFFECTS:
		effects.remove_at(0)   # drop the oldest to stay bounded under crowd load


## Where the caster stands right now, or INF when we cannot place them.
func _caster_centre(owner: int, entities: EntityRegistry, local: LocalPlayer) -> Vector2:
	if local != null and owner == local.id:
		return local.render_centre()
	if entities != null and entities.players.has(owner):
		var caster: Dictionary = entities.players[owner]
		return entities.render_position(caster) + Vector2.ONE * float(caster.get("size", 0)) * 0.5
	return Vector2.INF


## Drops what has run its course. Compacts in place (iterate from the back and
## remove_at) so a frame where nothing expired — the common case — allocates no new
## array, unlike the old per-frame filter().
func expire() -> void:
	var at := now()
	var i := effects.size() - 1
	while i >= 0:
		var fx: Dictionary = effects[i]
		if at - fx["started"] >= fx["duration_ms"]:
			effects.remove_at(i)
		i -= 1
	var r := rings.size() - 1
	while r >= 0:
		if at - rings[r]["started"] >= RING_MS:
			rings.remove_at(r)
		r -= 1
	for id in casts.keys():
		if at - casts[id]["started"] >= casts[id]["duration_ms"]:
			casts.erase(id)


## How far along a player's cast is, or -1 for a player not casting.
func cast_progress(player_id: int) -> float:
	if not casts.has(player_id):
		return -1.0
	var cast: Dictionary = casts[player_id]
	return clampf(float(now() - cast["started"]) / float(cast["duration_ms"]), 0.0, 1.0)


func start_cooldown(slot: int, duration_ms: int) -> void:
	cooldown_until[slot] = now() + duration_ms
	cooldown_total[slot] = duration_ms


## A shot from a volley of `shots`: a short gap until the last one, then the
## cooldown. Shots left unused for a full cooldown refill.
func fire_volley(slot: int, shots: int, gap_ms: int, duration_ms: int) -> void:
	var left := shots_left(slot, shots) - 1
	volley_fired[slot] = shots - left if left > 0 else 0
	volley_refill_at[slot] = now() + duration_ms
	start_cooldown(slot, gap_ms if left > 0 else duration_ms)


## How many of a volley's `shots` are still to fire.
func shots_left(slot: int, shots: int) -> int:
	return shots if now() >= volley_refill_at[slot] else maxi(1, shots - volley_fired[slot])


## The server changed a cooldown after the cast (a Duel won early, a cast
## refunded, a kill reset): what is left of it, keeping its full length for
## the shade. The lockout between casts ends no later than the slot does, so
## a reset ability can go again at once. The passive's slot starts its whole cooldown.
func apply_cooldown(data: Dictionary) -> void:
	var slot := int(data.get("slot", -1))
	if slot == PASSIVE_SLOT:
		passive_total = int(data.get("remainingMs", 0))
		passive_until = now() + passive_total
		return
	if slot < 0 or slot >= cooldown_until.size():
		return
	cooldown_until[slot] = now() + int(data.get("remainingMs", 0))
	global_until = mini(global_until, cooldown_until[slot])


## A toggle ability switched on or off, by our cast or by running out of MP.
func apply_toggle(data: Dictionary) -> void:
	var slot := int(data.get("slot", -1))
	if slot < 0 or slot >= toggled.size():
		return
	toggled[slot] = bool(data.get("active", false))


func apply_arc_shield(data: Dictionary) -> void:
	var player_id := int(data.get("playerId", 0))
	if not bool(data.get("active", false)):
		shields.erase(player_id)
		return
	shields[player_id] = {"ability": int(data.get("abilityId", 0)),
		"pos": Vector2(float(data.get("posX", 0.0)), float(data.get("posY", 0.0)))}


func on_cooldown(slot: int) -> bool:
	return now() < cooldown_until[slot]


## What is left of a cooldown, 1 at the start and 0 once it has run.
func passive_cooldown_fraction() -> float:
	if passive_total <= 0:
		return 0.0
	return clampf(float(passive_until - now()) / float(passive_total), 0.0, 1.0)


func cooldown_fraction(slot: int) -> float:
	if cooldown_total[slot] <= 0:
		return 0.0
	return clampf(float(cooldown_until[slot] - now()) / float(cooldown_total[slot]), 0.0, 1.0)


func show_ring(centre: Vector2, radius: float) -> void:
	rings.append({"pos": centre, "radius": radius, "started": now()})
