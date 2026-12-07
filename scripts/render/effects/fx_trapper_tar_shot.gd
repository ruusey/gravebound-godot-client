class_name FxTrapperTarShot
extends RefCounted

## TRAPPER_TAR_SHOT (88): the muzzle blast of the Trapper's tar shot, fired
## from `pos` straight at `target`. The shot itself is the projectile, which
## flies dead straight trailing its black tar smoke (projectile group 1019's
## "tar" trail); this is only what the firing leaves at the Trapper: a gout
## of pitch-black smoke billowing out along the aim and rising as it thins,
## an amber flash at the muzzle, a scorch of tar on the ground there, and a
## spray of tar flecks spat straight down the line after the shot. Nothing
## arcs: the shot used to be drawn as a glob lobbed in a high arc, which read
## as a grenade and doubled the real, straight projectile.
##
## In the 2.5D view (FxStanding) the smoke and the flash stand at the muzzle,
## at hand height, and the scorch and the flecks lie on the floor.

const TAR := Color("0c0a08")
const PITCH := Color("241c14")
const SMOKE := Color("38302a")
const AMBER := Color("e0a040")
const MUZZLE := 18.0
## A shot leaves the body about this high off the floor (FxThrownArc.HAND).
const HAND := 14.0
const PUFFS := 7
const FLECKS := 6


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	_smoke(canvas, fx, progress, anchor(fx, progress), _aim(fx))


## The 2.5D view's halves (FxStanding): the scorch and the flecks spat down
## the line lie on the floor...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var from: Vector2 = fx["pos"]
	var aim := _aim(fx)
	var muzzle := from + aim * MUZZLE
	var fade := 1.0 - FxKit.phase(progress, 0.55, 1.0)
	var splash := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.2))
	CircleStamp.disc(canvas, muzzle + aim * 6.0, 10.0 * splash, Color(TAR, 0.45 * fade))
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	var across := aim.orthogonal()
	var fly := FxKit.ease_out(FxKit.phase(progress, 0.0, 0.6))
	for i in FLECKS:
		var reach := rng.randf_range(40.0, 110.0)
		var side := rng.randf_range(-5.0, 5.0)
		var at := muzzle + aim * reach * fly + across * side * fly
		Fx.line(canvas, at - aim * 5.0, at, 2.5, Color(TAR, 0.85 * fade))


## ...and the smoke billows out and up at the muzzle, round its flash.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	# At hand height, billowing straight up: a billboard turns with the camera,
	# so a sideways drift toward the shot would point the wrong way once the
	# view is orbited. The flecks on the floor show the aim.
	_smoke(canvas, fx, progress, anchor(fx, progress) - Vector2(0.0, HAND), Vector2.ZERO)


static func _smoke(canvas: CanvasItem, fx: Dictionary, progress: float, muzzle: Vector2, drift: Vector2) -> void:
	var flash := 1.0 - FxKit.phase(progress, 0.0, 0.18)
	if flash > 0.0:
		Fx.dot(canvas, muzzle, 9.0 * flash, Color(AMBER, 0.7 * flash))
		Fx.dot(canvas, muzzle, 4.0 * flash, Color(Color.WHITE, 0.8 * flash))
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx) + 1)
	for i in PUFFS:
		var born := float(i) / PUFFS * 0.35
		var age := FxKit.phase(progress, born, born + 0.65)
		if age <= 0.0 or age >= 1.0:
			continue
		var out := FxKit.ease_out(age)
		var spread := rng.randf_range(-0.5, 0.5)
		var at := muzzle + drift * (8.0 + 26.0 * out + spread * 10.0) \
			+ Vector2(spread * 8.0, -22.0 * age * age - 4.0 * out)
		var size := 5.0 + 9.0 * out
		var alpha := (1.0 - age) * 0.85
		Fx.dot(canvas, at, size, Color(PITCH, alpha))
		Fx.dot(canvas, at + Vector2(-size * 0.25, -size * 0.25), size * 0.6, Color(SMOKE, alpha * 0.7))


## The smoke stands at the muzzle, just ahead of the Trapper along the aim.
static func anchor(fx: Dictionary, _progress: float) -> Vector2:
	var from: Vector2 = fx["pos"]
	return from + _aim(fx) * MUZZLE


static func standing_size(_fx: Dictionary) -> Vector2:
	return Vector2(56.0, HAND + 48.0)


static func _aim(fx: Dictionary) -> Vector2:
	var from: Vector2 = fx["pos"]
	var to := FxKit.line_end(fx)
	return (to - from).normalized() if to != from else Vector2.RIGHT
