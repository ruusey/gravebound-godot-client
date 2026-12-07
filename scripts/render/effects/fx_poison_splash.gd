class_name FxPoisonSplash
extends RefCounted

## POISON_SPLASH (5): a thrown vial, then where it bursts -- two packets,
## told apart by FxThrownArc.is_throw. In flight, a chunky parabolic trail,
## five drips falling off it and a fat glowing blob at the head, green for
## the assassin's vial; a boss grenade recolours it in the server's colour.
## The splash is a toxic cloud expanding from 40%
## to full: a tier-coloured halo, a green body with a thick tier rim,
## fourteen bubbles drifting round it and a pulsing fume at the centre.

## [trail, drip, glow, body, core] of the assassin's green vial, from the web's throw.
const VIAL := [Color("339920"), Color("2a8818"), Color("30771a"), Color("40cc30"), Color("90ff70")]
const BUBBLES := 14


## The throw's colours: built from the server's colour, else the vial's green.
static func throw_colours(fx: Dictionary) -> Array:
	if not FxGeneric.custom(fx):
		return VIAL
	var base := FxGeneric.colour_of(fx)
	return [Color(base.darkened(0.1), base.a), Color(base.darkened(0.25), base.a), FxGeneric.lighter(base, 0.1),
		base, FxGeneric.lighter(base, 0.6)]


static func cloud_radius(radius: float, progress: float) -> float:
	return radius * (0.4 + progress * 0.6)


## How far drip `i` has fallen below the trail, in web px.
static func drip_fall_px(i: int, progress: float) -> float:
	return progress * 20.0 * (i + 1) / 5.0


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	if FxThrownArc.is_throw(fx):
		_throw(canvas, fx["pos"], fx["target"], minf(progress, 1.0), throw_colours(fx))
	else:
		_splash(canvas, fx["pos"], cloud_radius(fx["radius"], progress), 1.0 - progress, colour, elapsed_ms)


static func _throw(canvas: CanvasItem, from: Vector2, to: Vector2, head: float, colours: Array) -> void:
	FxThrownArc.trail(canvas, from, to, head, Vector2(2.0, 6.0), Vector2(0.15, 0.4), colours[0])
	var drip_alpha := maxf(0.0, 0.5 - head * 0.6)
	if drip_alpha > 0.0:
		for i in 5:
			var p := FxThrownArc.point(from, to, head * (0.3 + 0.7 * i / 5.0))
			var top := p + Vector2(-2.0, drip_fall_px(i, head)) * Fx.S
			canvas.draw_rect(Rect2(top, Vector2(4.0, 3.0 + i) * Fx.S), Fx.fade(colours[1], drip_alpha))
	if head < 1.0:
		_vial(canvas, FxThrownArc.point(from, to, head), colours)


## The 2.5D view's halves (FxStanding): the vial's shadow runs along the floor...
static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	if not FxThrownArc.is_throw(fx):
		draw(canvas, fx, progress, colour, elapsed_ms)
	elif progress < 1.0:
		FxThrownArc.shadow(canvas, fx, progress, 8.0)


## ...and the vial flies over it, dripping straight down as it goes.
static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	if not FxThrownArc.is_throw(fx) or progress >= 1.0:
		return
	var colours := throw_colours(fx)
	var vial := FxThrownArc.aloft(fx, progress)
	var drip_alpha := maxf(0.0, 0.5 - progress * 0.6)
	if drip_alpha > 0.0:
		for i in 3:
			var top := vial + Vector2(-2.0 + i * 2.0, 8.0 + drip_fall_px(i, progress)) * Fx.S
			canvas.draw_rect(Rect2(top, Vector2(3.0, 3.0 + i) * Fx.S), Fx.fade(colours[1], drip_alpha))
	_vial(canvas, vial, colours)


static func _vial(canvas: CanvasItem, vial: Vector2, colours: Array) -> void:
	Fx.dot(canvas, vial, 10.0, Fx.fade(colours[2], 0.4))
	Fx.dot(canvas, vial, 7.0, Fx.fade(colours[3], 0.9))
	Fx.dot(canvas, vial - Vector2(2.0, 2.0) * Fx.S, 3.0, Fx.fade(colours[4], 0.7))


static func _splash(canvas: CanvasItem, at: Vector2, cloud: float, alpha: float, colour: Color, elapsed_ms: int) -> void:
	CircleStamp.disc(canvas, at, cloud * 1.1, Color(colour, alpha * 0.25))
	CircleStamp.disc(canvas, at, cloud, Color("4cc530", alpha * 0.4))
	Fx.ring(canvas, at, cloud, 4.0, Color(colour, alpha * 0.9))
	Fx.ring(canvas, at, cloud * 0.85, 2.0, Color("a0ff70", alpha * 0.7))
	for i in BUBBLES:
		var angle := float(i) / BUBBLES * TAU + elapsed_ms * 0.003
		var wobble := sin(elapsed_ms * 0.005 + i) * 0.15
		var bubble := Fx.polar(at, angle, cloud * (0.45 + wobble))
		Fx.dot(canvas, bubble, 7.0, Color("80e060", alpha * 0.4))
		Fx.dot(canvas, bubble, 4.0, Color("c0ff80", alpha * 0.85))
	var fume := 0.5 + 0.5 * sin(elapsed_ms * 0.012)
	CircleStamp.disc(canvas, at, cloud * 0.25, Color("60ff40", alpha * 0.7 * fume))


## FxStanding: the billboard rides under the thrown thing (FxThrownArc).
static func anchor(fx: Dictionary, progress: float) -> Vector2:
	return FxThrownArc.anchor(fx, progress)


static func standing_size(fx: Dictionary) -> Vector2:
	return FxThrownArc.standing_size(fx)
