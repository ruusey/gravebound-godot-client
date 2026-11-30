class_name FxCritGash
extends RefCounted

## CRIT_GASH (110): a critical hit. One claw gouge from BEAST_CLAWS torn across
## the target, slanting over the attacker's line of fire, with a white flash
## where it strikes. The radius grows with the crit level and the tier byte
## carries that level in tenths (20 = 2x): the bigger the crit, the hotter the
## gouge burns, from claw tan at 2x to gold-white at 5x.

const STRIKE_MS := 0.25
const HOT := Color("fff0a0")


## How far toward HOT a crit of `tier` tenths burns: 0 at 2x, 1 at 5x.
static func heat(tier: int) -> float:
	return clampf((float(tier) / 10.0 - 2.0) / 3.0, 0.0, 1.0)


static func draw(canvas: CanvasItem, fx: Dictionary, progress: float, _colour: Color, _elapsed_ms: int) -> void:
	var alpha := FxBeastClaws.strength(progress)
	if alpha <= 0.001:
		return
	var at: Vector2 = fx["pos"]
	var radius: float = maxf(fx["radius"], 12.0)
	var torn := FxBeastClaws.swipe(progress, 0)
	if torn < 0.1:
		return
	var along := Vector2.from_angle(FxBeastClaws.rake_angle(Fx.facing(fx).angle(), 0))
	var length := radius * 1.9
	var width := maxf(3.0, radius * 0.12)
	var claw := FxBeastClaws.CLAW.lerp(HOT, heat(int(fx.get("tier", 20))))
	Fx.polygon(canvas, FxBeastClaws.gouge(at, along, length, width + 2.0, torn), Color(FxBeastClaws.WOUND, alpha * 0.9))
	var mark := FxBeastClaws.gouge(at, along, length, width, torn)
	Fx.polygon(canvas, mark, Color(claw, alpha))
	Fx.polyline(canvas, PackedVector2Array(mark.slice(1, FxBeastClaws.STEPS)), 2.0, Color(Color.WHITE, alpha * 0.9))
	if torn < 1.0:
		Fx.dot(canvas, mark[FxBeastClaws.STEPS], 5.0, Color(Color.WHITE, alpha))
	if progress < STRIKE_MS:
		var flash := 1.0 - progress / STRIKE_MS
		Fx.dot(canvas, at, radius * 0.35 * flash, Color(Color.WHITE, flash * 0.6))
