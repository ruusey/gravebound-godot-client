class_name FxRampageAura
extends RefCounted

## RAMPAGE_AURA (41): the fury that ignites on Rage and Frenzy. A short
## burst, not a standing aura: an ignition flash and a shockwave ring throw
## out over the first 30%, then flames erupt round the body -- tongues
## leaning upward and flickering, embers climbing, over a pulsing red disc
## and a ring of fury spikes -- peaking early and burning out by the end.
## Ignores the tier colour; red and gold whatever the caster.
##
## In the 2.5D view (FxStanding) the red disc and the shockwave lie on the
## floor; the flames stand up round the feet, and the ignition flash and the
## embers stand on the body.

const FLAME := Color("ff4020")
const HOT := Color("ffd040")
const DEEP := Color("600010")
const EMBER := Color("ff8030")
const TONGUES := 10
const EMBERS := 6


## The ignition's strength, a sharp peak at 15% gone by 35%.
static func ignite(progress: float) -> float:
	if progress > 0.35:
		return 0.0
	var t := progress / 0.35
	return t / 0.4 if t <= 0.4 else maxf(0.0, 1.0 - (t - 0.4) / 0.6)


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 20.0)
	var alpha := 1.0 - progress
	ground(canvas, fx, progress, colour, elapsed_ms)
	_flash(canvas, at, radius, progress)
	for i in TONGUES:
		var angle := i * TAU / TONGUES + elapsed_ms * 0.004
		var flick := 0.75 + 0.35 * sin(elapsed_ms * 0.02 + i * 1.7)
		var base := Fx.polar(at, angle, radius * 0.8)
		# Lean the tongues upward so the fire reads as rising, not radial.
		var tip := Fx.polar(at, angle, radius * 1.1 * flick) - Vector2(0.0, radius * 0.4 * flick)
		_tongue(canvas, base, tip, Vector2(-sin(angle), cos(angle)) * radius * 0.14, alpha)
	_embers(canvas, at, radius, progress, alpha)


## The 2.5D view's halves of draw (FxStanding): the pulsing disc and the
## shockwave ring lie on the floor...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 20.0)
	var alpha := 1.0 - progress
	Fx.dot(canvas, at, radius, Color(DEEP, alpha * 0.4))
	Fx.dot(canvas, at, radius * 0.8, Color(FLAME, alpha * 0.4 * (0.8 + 0.2 * sin(elapsed_ms * 0.03))))
	var spike := ignite(progress)
	if spike > 0.0:
		Fx.ring(canvas, at, radius * (0.4 + 1.1 * progress / 0.35), 4.0, Color(HOT, spike))


## ...and the flames stand up from the floor round the feet, the far side of
## the ring drawn first and shorter, while the flash and the embers ride the
## body's middle. The ring still turns, its tongues sliding across the
## billboard and round behind.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 20.0)
	var alpha := 1.0 - progress
	var middle := at - Vector2(0.0, FxStanding.BODY_MID)
	for row: int in [0, 1]:
		for i in TONGUES:
			var angle := i * TAU / TONGUES + elapsed_ms * 0.004
			if (sin(angle) > 0.0) != (row == 1):
				continue
			var flick := (0.75 + 0.35 * sin(elapsed_ms * 0.02 + i * 1.7)) * (0.8 if row == 0 else 1.0)
			var base := at + Vector2(cos(angle) * radius * 0.8, 0.0)
			var tip := base + Vector2(cos(angle) * radius * 0.25 * flick, -radius * 0.9 * flick)
			_tongue(canvas, base, tip, Vector2(radius * 0.14, 0.0), alpha * (0.8 if row == 0 else 1.0))
	_flash(canvas, middle, radius, progress)
	_embers(canvas, middle, radius, progress, alpha)


## How far the standing half reaches: (half its width, its height), the
## widest tongue and the highest ember.
static func standing_size(fx: Dictionary) -> Vector2:
	var radius: float = maxf(fx["radius"], 20.0)
	return Vector2(radius * 1.2 + 4.0, FxStanding.BODY_MID + radius * 2.0 + 4.0)


## The ignition flash: a white core in a gold bloom, at its peak by 15%.
static func _flash(canvas: CanvasItem, at: Vector2, radius: float, progress: float) -> void:
	var spike := ignite(progress)
	if spike > 0.0:
		Fx.dot(canvas, at, radius * 0.5 * spike + 6.0, Color(Color.WHITE, spike))
		Fx.dot(canvas, at, radius * 0.7 * spike + 8.0, Color(HOT, spike * 0.7))


## One flame tongue from `base` to `tip`, `side` either way at its foot: red
## outside, gold inside.
static func _tongue(canvas: CanvasItem, base: Vector2, tip: Vector2, side: Vector2, alpha: float) -> void:
	Fx.polygon(canvas, [base + side, tip, base - side], Color(FLAME, alpha * 0.95))
	Fx.polygon(canvas, [base + side * 0.55, tip, base - side * 0.55], Color(HOT, alpha))


## Embers climbing off the body and winking out, from a fixed scatter.
static func _embers(canvas: CanvasItem, at: Vector2, radius: float, progress: float, alpha: float) -> void:
	for i in EMBERS:
		var seed := i * 0.613
		var spread := (fmod(seed * 7.0, 1.0) - 0.5) * radius * 1.4
		var rise := radius * (0.4 + 1.6 * fmod(progress + seed, 1.0))
		var pos := at + Vector2(spread, -rise)
		Fx.dot(canvas, pos, 2.2 * (1.0 - fmod(progress + seed, 1.0)), Color(EMBER, alpha * 0.85))
