class_name ParticleField
extends RefCounted

## The particles behind projectiles: the smoke, tar or sparks a shot leaves
## behind it, and the burst where one lands.
##
## Both references keep these the same way -- one flat pool, a structure of
## arrays packed to the front, a shared soft dot tinted per particle -- and
## agree on every rule but one: a burst is fired for a bullet that was here
## last frame and is gone this one (impact) or is here for the first time
## (muzzle); a particle grows or shrinks from a start size to an end size,
## fades as the square of its remaining life, and slows. The one they
## differ on is the slowing: the web keeps 90% of the velocity a FRAME, the
## native e^-3 a SECOND; the native's reads the same at every frame rate.
##
## ParticleEmitter turns an fx entry into particles; ParticleRenderer draws
## the arrays. Nothing here allocates per particle.

const CAP := 4096
## A stalled frame must not teleport particles: the web client clamps its
## step at 48ms.
const MAX_STEP := 0.048
const DRAG_PER_SECOND := 3.0
const NO_FX := {}
const NO_SPEC: Array = []

var count := 0
var x := PackedFloat32Array()
var y := PackedFloat32Array()
var vx := PackedFloat32Array()
var vy := PackedFloat32Array()
var life := PackedFloat32Array()
var max_life := PackedFloat32Array()
var size_start := PackedFloat32Array()
var size_end := PackedFloat32Array()
var tint := PackedColorArray()
## A field that throws particles up off the ground: each has a height (`lift`) and an
## upward speed, `gravity` pulls it back down and the ground stops it. The flat view
## draws a particle `lift` px up the screen; the 2.5D view stands it that high.
var lifted := false
var gravity := 0.0
var lift := PackedFloat32Array()
var vlift := PackedFloat32Array()
## Seedable, so a scripted render lands on the same picture every time.
var rng := RandomNumberGenerator.new()

var _art: ProjectileArt
## Bullets with a burst seen last frame: id -> the bullet itself.
var _seen := {}
## group id -> its fx entry, so the per-bullet read is one dictionary hit.
var _fx_by_group := {}
var _gone: Array = []
## group id -> ParticleEmitter.trail_spec of its trail.
var _trail_specs := {}


func _init(art: ProjectileArt = null) -> void:
	_art = art
	for array in [x, y, vx, vy, life, max_life, size_start, size_end, lift, vlift]:
		array.resize(CAP)
	tint.resize(CAP)


func clear() -> void:
	count = 0
	_seen.clear()


## One frame: trails from the live bullets, bursts for the ones that
## vanished since last frame, then every particle stepped.
## `hidden` names the bullets nobody can see -- a BulletVisibility, or any
## Callable(bullet) -> bool: they emit nothing, and are remembered without an
## impact, so neither leaving sight nor landing out of sight bursts where it
## went -- the web emits from its draw pass, after the cull, to the same effect.
func advance(delta: float, bullets: Dictionary, hidden: Variant = null) -> void:
	delta = minf(delta, MAX_STEP)
	if _art != null:
		_emit(delta, bullets, hidden)
	_step(delta)


## Only bullets whose group has an fx entry are looked at past the first read.
## The ones with a burst are remembered by reference (the bullet's own last
## position is where an impact lands), so a frame allocates nothing per bullet.
func _emit(delta: float, bullets: Dictionary, hidden: Variant) -> void:
	var visibility: BulletVisibility = hidden if hidden is BulletVisibility else null
	var test: Callable = hidden if hidden is Callable else Callable()
	var any_hidden := (visibility != null and visibility.any) or test.is_valid()
	for bullet: Projectile in bullets.values():
		if bullet.fx_kind == 0:
			continue
		var group_id := bullet.group_id
		var fx: Dictionary = _fx_by_group.get(group_id, NO_FX)
		if fx.is_empty():
			fx = _art.fx(group_id)
			_fx_by_group[group_id] = fx
		var trail: Dictionary = fx["trail"]
		var muzzle: Dictionary = fx["muzzle"]
		var bursts: bool = not muzzle.is_empty() or not fx["impact"].is_empty()
		if trail.is_empty() and not bursts:
			bullet.fx_kind = 0
			continue
		bullet.fx_kind = 1
		var out_of_sight: bool = any_hidden and (visibility.hides(bullet) if visibility != null else test.call(bullet))
		bullet.fx_hidden = out_of_sight
		if out_of_sight:
			_seen[bullet.id] = bullet
			continue
		var half := bullet.size * 0.5
		var centre := bullet.pos + Vector2(half, half)
		if not trail.is_empty():
			var spec: Array = _trail_specs.get(group_id, NO_SPEC)
			if spec.is_empty():
				spec = ParticleEmitter.trail_spec(trail)
				_trail_specs[group_id] = spec
			# Most frames add a fraction of a particle; only a whole one calls out.
			var accumulated: float = bullet.fx_acc + spec[ParticleEmitter.SPEC_RATE] * delta
			if accumulated < 1.0:
				bullet.fx_acc = accumulated
			else:
				ParticleEmitter.trail_from(self, centre, bullet, spec, accumulated)
		if not muzzle.is_empty() and not _seen.has(bullet.id):
			ParticleEmitter.burst(self, centre, muzzle)
		# A muzzle-only bullet is remembered too, or it would flash every
		# frame -- which is what both references' diff, keyed on the impact
		# alone, would do with one; no shipped group has a muzzle to show it.
		if bursts:
			_seen[bullet.id] = bullet
	if _seen.is_empty():
		return
	_gone.clear()
	for id in _seen:
		if not bullets.has(id):
			_gone.append(id)
	for id in _gone:
		var bullet: Projectile = _seen[id]
		_seen.erase(id)
		if bullet.fx_hidden:
			continue
		var impact: Dictionary = _fx_by_group.get(bullet.group_id, NO_FX).get("impact", {})
		if not impact.is_empty():
			var half := bullet.size * 0.5
			ParticleEmitter.burst(self, bullet.pos + Vector2(half, half), impact)


## False when the pool is full: the budget drops what it cannot hold. `rise` is the
## upward speed off the ground, for a lifted field.
func spawn(at: Vector2, velocity: Vector2, seconds: float, from_size: float,
		to_size: float, colour: Color, rise := 0.0) -> bool:
	if count >= CAP:
		return false
	x[count] = at.x
	y[count] = at.y
	vx[count] = velocity.x
	vy[count] = velocity.y
	life[count] = seconds
	max_life[count] = seconds
	size_start[count] = from_size
	size_end[count] = to_size
	tint[count] = colour
	lift[count] = 0.0
	vlift[count] = rise
	count += 1
	return true


## Moves, slows and ages every particle, dropping the dead by not copying
## them forward.
func _step(delta: float) -> void:
	var keep := exp(-DRAG_PER_SECOND * delta)
	var alive := 0
	for i in count:
		var remaining_life := life[i] - delta
		if remaining_life <= 0.0:
			continue
		x[alive] = x[i] + vx[i] * delta
		y[alive] = y[i] + vy[i] * delta
		vx[alive] = vx[i] * keep
		vy[alive] = vy[i] * keep
		life[alive] = remaining_life
		if lifted:
			var height := lift[i] + vlift[i] * delta
			lift[alive] = maxf(0.0, height)
			# Landed: it rests on the ground and fades there.
			vlift[alive] = 0.0 if height <= 0.0 else vlift[i] - gravity * delta
		# Until the first death nothing moves down, and the constants stay put.
		if alive != i:
			max_life[alive] = max_life[i]
			size_start[alive] = size_start[i]
			size_end[alive] = size_end[i]
			tint[alive] = tint[i]
		alive += 1
	count = alive


## Where a particle is in its life, 1 fresh to 0 gone.
func remaining(i: int) -> float:
	return life[i] / max_life[i]


func size_at(i: int) -> float:
	return size_start[i] + (size_end[i] - size_start[i]) * (1.0 - remaining(i))


## The ease-out fade both references use.
func alpha_at(i: int) -> float:
	var f := remaining(i)
	return f * f
