class_name MovementPredictor
extends RefCounted

## Client-side prediction and server reconciliation for the local player.
##
## The server runs a fixed 64Hz tick, so prediction steps at that same fixed
## rate rather than per rendered frame -- that is what keeps the client's
## integration identical to the server's. Each step is sequence-numbered; the
## server acks with the position it produced, and we rewind to it and replay
## every input it has not seen, so a correction never costs the player input
## they already made.

## Divergence beyond this (px) is a visible correction worth counting and
## smoothing. Smaller errors are still adopted -- see apply_position_ack.
const VISIBLE_CORRECTION_PX := 2.0
## Past this the player was moved by something other than walking (teleport,
## realm change): snap outright, with no smoothing to unwind.
const TELEPORT_PX := 64.0
const MAX_INPUT_HISTORY := 256
## Never replay more than this after a stall (window drag, breakpoint).
const MAX_CATCHUP_TICKS := 8.0
## How many inputs past a predicted slow's first one the acks may run before the
## server's silence on it means it never landed: the server judges a hit a tick
## or two either side of the input we saw it on.
const SLOW_MARGIN_TICKS := 4
const INVINCIBLE := 6
## Blocks every debuff on the server, so a slowing hit under it is not predicted.
const WARDED := 29
## Doubles every debuff's duration on the server.
const VULNERABLE := 31
const DOWNED := 43
## Negates three hits in four on the server, so a hit under it is not predicted.
const DODGE := 40
## A moving floor's tiles a second as pixels a tick.
const PUSH_PX_PER_TICK := float(GameConstants.TILE_SIZE) / GameConstants.TICK_RATE
const SPAN_FROM := 0
const SPAN_TO := 1

var input_seq := 0
var corrections := 0
var last_correction_px := 0.0
var unacked_inputs := 0
## The stick the last tick ran with.
var last_input := Vector2.ZERO
## Applied pixels-per-tick as of the last predict(), for the walk cadence:
## the speed the player is really moving at, slow tiles included.
var pace_px := 0.0
## (top-left position, size, seq) -> how long the enemy shot touching the player
## there slows them, in ms, or 0. RealmState points it at the projectile system;
## unset, a slow is only learned from the server's state packet.
var slow_probe: Callable
## What the player's switched-on toggle abilities multiply their speed by (Stealth).
var toggle_speed: Callable

var _player: LocalPlayer
var _tiles: TileMapState
var _history: Array = []   # [{seq, input: Vector2, position: Vector2}]
var _send_policy := MoveSendPolicy.new()
var _accumulator := 0.0
var _acked_seq := 0
## Slows predicted from shots, as [from, to] input spans. The server slows a
## player on the tick its shot lands, a round trip before any packet says so, and
## every input predicted at full speed in between would come back as a correction
## -- the hitch on being slowed. So a slowing shot the client sees touching the
## player opens a span from the next input, for the shot's duration, before the
## server says a word. Once the acks are past it the server's own forecast below
## has the answer, and the span goes. The server decides where the player is
## either way: these only decide what the client expects.
var _slow_spans: Array = []
## The last input the server will run slowed, by its newest ack: the acked input
## plus the ticks its slowedMs (how long SLOWED outlasts that input) still covers.
## -1 when the server has no slow on us.
var _server_slow_to := -1
## Exposure to a speed tile with an exposure curve, as of the newest predicted
## input. Rebuilt from the server's copy on every ack by replaying the unacked inputs.
var _exposure := ExposureMeter.new()


## The exposure meter as of the newest predicted input, for drawing the body sunk by it.
func exposure() -> ExposureMeter:
	return _exposure


func _init(player: LocalPlayer, tiles: TileMapState) -> void:
	_player = player
	_tiles = tiles


## Steps prediction at the fixed tick rate and returns the inputs worth
## sending, as [{seq, vx, vy}, ...].
func predict(delta: float, input: Vector2) -> Array:
	var to_send: Array = []
	if not _player.is_present():
		return to_send

	_reconcile_slow_spans()
	_accumulator = minf(_accumulator + delta, GameConstants.TICK_DELTA * MAX_CATCHUP_TICKS)
	while _accumulator >= GameConstants.TICK_DELTA:
		_accumulator -= GameConstants.TICK_DELTA
		input_seq += 1
		var before := _player.position
		var snapshot := _effect_snapshot()
		var carried := _tiles.push_at(before, GameConstants.PLAYER_SIZE) != Vector2.ZERO
		var sent := _send_policy.should_send(input, carried)
		_player.position = _replay_step(before, input, snapshot, input_seq, _exposure, sent)
		_player.previous_position = before
		_history.append({"seq": input_seq, "input": input, "position": _player.position,
			"snapshot": snapshot, "sent": sent})
		if _history.size() > MAX_INPUT_HISTORY:
			_history.pop_front()
		_probe_slow(input_seq)
		if sent:
			to_send.append({"seq": input_seq, "vx": input.x, "vy": input.y})

	# What is left over is how far this frame sits into the next tick.
	_player.tick_alpha = _accumulator / GameConstants.TICK_DELTA
	unacked_inputs = _history.size()
	last_input = input
	_player.moving = input.length() > 0.001
	pace_px = _pace(_player.position, _effect_snapshot(), input_seq + 1, _exposure) if _player.moving else 0.0
	if _player.moving:
		_player.face_toward(input)
	return to_send


## Whether the next input runs slowed, by the spans: the movement's view of
## SLOWED, which leads the state packet's by a round trip.
func is_slowed() -> bool:
	return _slowed_at(input_seq + 1)


## The movement math shared by the live step and reconciliation replay: clamp to
## a unit vector, then each axis tested from where the tick STARTED, sliding along
## a corner when only the diagonal is blocked.
func _move(position: Vector2, input: Vector2, pace: float, push := Vector2.ZERO) -> Vector2:
	var vector := input
	if vector.length() > 1.0:
		vector = vector.normalized()
	var delta := vector * pace + push
	var size := GameConstants.PLAYER_SIZE
	var x_blocked := _tiles.blocks(position + Vector2(delta.x, 0.0), size)
	var y_blocked := _tiles.blocks(position + Vector2(0.0, delta.y), size)
	if not x_blocked and not y_blocked and delta.x != 0.0 and delta.y != 0.0 \
			and _tiles.blocks(position + delta, size):
		if absf(delta.x) >= absf(delta.y):
			y_blocked = true
		else:
			x_blocked = true
	return Vector2(position.x if x_blocked else position.x + delta.x,
		position.y if y_blocked else position.y + delta.y)


## One 64Hz movement tick, mirroring RealmManagerServer.applyMovementTick: the
## exposure meter steps (standing still too), then the pace from SPD and the speed
## effects, the slow-tile divisor, then _move. A paralysed player does not move at
## all, and their exposure holds, as on the server.
##
## Input `seq`, live or replayed: SPD, SPEEDY, PARALYZED and the toggles as they were
## when the input was made (its snapshot), SLOWED from the spans. Replaying at the
## captured speeds rather than the current ones keeps a buff's arrival from rewriting
## every unacked input at once; SLOWED alone is re-read, because the spans are what
## learn, after the fact, which inputs the server really slowed.
##
## A moving floor carries the player whether they walk or not, but only on an input
## the server was `sent`: it steps an idle player's unsent ticks by itself, and those
## are already in the position it acks.
func _replay_step(position: Vector2, input: Vector2, snap: Dictionary, seq: int,
		exposure: ExposureMeter, sent := true) -> Vector2:
	if snap.get("paralyzed", false):
		return position
	_tiles.step_exposure(exposure, position, GameConstants.PLAYER_SIZE)
	var push := Vector2.ZERO
	if sent:
		push = _tiles.push_at(position, GameConstants.PLAYER_SIZE) * PUSH_PX_PER_TICK
	if input.length_squared() <= 0.000001 and push == Vector2.ZERO:
		return position
	return _move(position, input, _pace(position, snap, seq, exposure), push)


## Pixels per tick from here, after the per-tile speed multiplier -- the server's
## TileManager.slowSpeedMul, sampled where it samples (1/3 for a full slow, >1 on a
## speed-up tile).
func _pace(position: Vector2, snap: Dictionary, seq: int, exposure: ExposureMeter) -> float:
	var tiles_per_second := 4.0 + 5.6 * (float(snap.get("spd", 15)) / 75.0)
	if snap.get("speedy", false):
		tiles_per_second *= 1.5
	if _slowed_at(seq):
		tiles_per_second *= 0.5
	tiles_per_second *= float(snap.get("toggle_speed", 1.0))
	var pace := tiles_per_second * float(GameConstants.TILE_SIZE) / GameConstants.TICK_RATE
	return pace * _tiles.slow_mul(position, GameConstants.PLAYER_SIZE, exposure)


func _slowed_at(seq: int) -> bool:
	if seq <= _server_slow_to:
		return true
	for span in _slow_spans:
		if seq >= span[SPAN_FROM] and seq <= span[SPAN_TO]:
			return true
	return false


## A slowing shot touching where input `seq` left the player slows every input
## after it, for as many ticks as the shot's slow lasts -- the inputs the server
## will run while its SLOWED holds.
func _probe_slow(seq: int) -> void:
	if not slow_probe.is_valid():
		return
	var effects := _player.effects
	if effects.has(INVINCIBLE) or effects.has(DOWNED) or effects.has(DODGE) or effects.has(WARDED):
		return
	var slow_ms: int = slow_probe.call(_player.position, GameConstants.PLAYER_SIZE, seq)
	if slow_ms <= 0:
		return
	if effects.has(VULNERABLE):
		slow_ms *= 2
	_slow_spans.append([seq + 1, seq + roundi(slow_ms * GameConstants.TICK_RATE / 1000.0)])


## Drops the predicted spans the acks have settled: one the server has run past
## its end, and one it has run a margin past the start of -- by then the server's
## forecast says whether it landed (and how long it really lasts: a debuff resist
## or VULNERABLE the client cannot see), or that it never did (a dodge, a deflect).
func _reconcile_slow_spans() -> void:
	for index in range(_slow_spans.size() - 1, -1, -1):
		var span: Array = _slow_spans[index]
		if span[SPAN_TO] <= _acked_seq or _acked_seq >= span[SPAN_FROM] + SLOW_MARGIN_TICKS:
			_slow_spans.remove_at(index)


## The effect state to record with an input, for accurate replay later. Effects
## and SPD change rarely, so the same immutable snapshot is shared across the
## inputs that saw identical state -- a fresh dict is built only when it changes,
## not 64 times a second. Safe to share: replay reads the snapshot, never mutates it.
var _snapshot_cache: Dictionary = {}

func _effect_snapshot() -> Dictionary:
	var speedy := _player.effects.has(LocalPlayer.SPEEDY)
	var paralyzed := _player.effects.has(LocalPlayer.PARALYZED)
	var spd := float(_player.stats.get("spd", 15))
	var toggle: float = toggle_speed.call() if toggle_speed.is_valid() else 1.0
	if _snapshot_cache.is_empty() or _snapshot_cache["speedy"] != speedy \
			or _snapshot_cache["paralyzed"] != paralyzed or _snapshot_cache["spd"] != spd \
			or _snapshot_cache["toggle_speed"] != toggle:
		_snapshot_cache = {"speedy": speedy, "paralyzed": paralyzed, "spd": spd, "toggle_speed": toggle}
	return _snapshot_cache


func apply_position_ack(data: Dictionary) -> void:
	var acked_seq := int(data.get("seq", -1))
	var server_position := Vector2(data.get("posX", 0.0), data.get("posY", 0.0))

	# Drop what the server has seen and keep everything after it -- never
	# look for the exact sequence. The server acks lastProcessedInputSeq at
	# 32Hz, and on a tick no packet reached it, it steps us anyway and then
	# acks the SAME seq again: an ack for an input already dropped is the
	# ordinary case, not a lost history. Treating it as one -- snapping to
	# the server's position and clearing every unacked input -- put the
	# player an RTT's worth of inputs back, and the next real ack was not in
	# the history either. That was a 15px sawtooth on a real connection,
	# invisible on loopback. Both references drop `<= seq` and replay the
	# rest, and so does this.
	# seq is monotonic and history is append-ordered, so the acked inputs are a
	# contiguous prefix: drop it in place instead of allocating a filtered Array
	# and a lambda on every 32Hz ack. Equivalent to keeping every `seq > acked`.
	while not _history.is_empty() and int(_history[0]["seq"]) <= acked_seq:
		_history.pop_front()
	if acked_seq >= _acked_seq:
		# One input per tick from the acked one, so its slowedMs is a count of inputs.
		var slowed_ms := int(data.get("slowedMs", 0))
		_server_slow_to = acked_seq + int(slowed_ms * GameConstants.TICK_RATE / 1000.0) if slowed_ms > 0 else -1
	_acked_seq = maxi(_acked_seq, acked_seq)
	_reconcile_slow_spans()

	# Replay from the server's position and adopt the result *always*, even
	# when the error looks negligible. The server re-applies the last input on
	# any tick no packet reached it, so keeping our own prediction because the
	# gap looked small lets it compound.
	var replayed := server_position
	var exposure := ExposureMeter.new(int(data.get("exposureTileId", 0)), int(data.get("exposureTicks", 0)))
	for entry in _history:
		replayed = _replay_step(replayed, entry["input"], entry.get("snapshot", {}), int(entry["seq"]), exposure,
			entry.get("sent", true))
		entry["position"] = replayed
	_exposure = exposure

	var predicted := _player.position
	var slide_from := _player.previous_position
	var error := predicted.distance_to(replayed)
	_player.position = replayed
	unacked_inputs = _history.size()
	if error > TELEPORT_PX:
		# Settled on the new place by the assignment: nothing to slide from.
		pass
	else:
		# Carried along with the position, so the correction is the render
		# offset's to unwind and not something the frame slides across.
		_player.previous_position = slide_from + (replayed - predicted)
	if error <= VISIBLE_CORRECTION_PX:
		return

	corrections += 1
	last_correction_px = error
	# A teleport has nothing to unwind visually; smaller jumps ease back.
	_player.set_smoothing(Vector2.ZERO if error > TELEPORT_PX else predicted - replayed)


## Drops every unacked input. A realm change is not a mispredict: there is
## nothing to replay onto a map we have not been sent yet, and replaying
## across the boundary would only fight the spawn position that follows.
func clear_pending() -> void:
	_history.clear()
	_slow_spans.clear()
	_server_slow_to = -1
	_exposure = ExposureMeter.new()
	unacked_inputs = 0


func pending_input_count() -> int:
	return _history.size()
