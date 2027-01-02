class_name FxSpotlight
extends RefCounted

## SPOTLIGHT (128): a shaft of light falling on the floor from far above. A pool `radius`
## across with a crisp rim, and dust turning in the shaft. It opens, and over its last third
## the rim tightens and flickers: whatever it marks is about to come.

const MOTES := 14
const WARM := Color("ffe9a8")


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, colour: Color, elapsed_ms: int) -> void:
	ground(canvas, fx, progress, colour, elapsed_ms)
	raised(canvas, fx, progress, colour, elapsed_ms)


static func standing_size(fx: Dictionary) -> Vector2:
	return Vector2(float(fx["radius"]) * 1.1, float(fx["radius"]) * 3.2)


static func _tone(fx: Dictionary) -> Color:
	return FxGeneric.colour_of(fx) if FxGeneric.custom(fx) else WARM


static func _life(progress: float) -> float:
	return FxKit.phase(progress, 0.0, 0.1) * (1.0 - FxKit.phase(progress, 0.94, 1.0))


static func ground(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var tone := _tone(fx)
	var life := _life(progress)
	var radius: float = fx["radius"] * FxKit.ease_out(FxKit.phase(progress, 0.0, 0.14))
	var late := FxKit.phase(progress, 0.66, 1.0)
	var blink := 0.75 + 0.25 * sin(elapsed_ms * 0.03) if late > 0.0 else 1.0
	CircleStamp.disc(canvas, at, radius, Fx.fade(tone, 0.17 * life))
	CircleStamp.disc(canvas, at, radius * 0.72, Fx.fade(FxGeneric.lighter(tone, 0.4), 0.13 * life))
	Fx.ring(canvas, at, radius, 5.0, Fx.fade(FxGeneric.lighter(tone, 0.3), 0.95 * life * blink), 56)
	if late > 0.0:
		Fx.ring(canvas, at, radius * (1.0 - late), 4.0, Fx.fade(tone, 0.9 * life * blink), 40)


static func raised(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, elapsed_ms: int) -> void:
	var at: Vector2 = fx["pos"]
	var tone := _tone(fx)
	var life := _life(progress)
	var radius: float = fx["radius"]
	var top := at - Vector2(0.0, radius * 3.0)
	for spread: float in [1.0, 0.62]:
		Fx.polygon(canvas, [top + Vector2(-3.0, 0.0), top + Vector2(3.0, 0.0), at + Vector2(radius * spread, 0.0),
			at + Vector2(-radius * spread, 0.0)], Fx.fade(tone, 0.085 * life))
	var rng := FxKit.rng_seeded(FxKit.seed_of(fx))
	for i in MOTES:
		var height := fposmod(rng.randf() + elapsed_ms * 0.00016 * rng.randf_range(0.6, 1.4), 1.0)
		var across := radius * (1.0 - height) * rng.randf_range(-0.9, 0.9)
		var spot := at + Vector2(across + sin(elapsed_ms * 0.002 + i) * 3.0, -height * radius * 2.6)
		Fx.dot(canvas, spot, 2.6, Color(1.0, 1.0, 0.92, 0.75 * life * sin(height * PI)))
