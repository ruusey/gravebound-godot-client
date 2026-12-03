class_name ArcShield
extends RefCounted

## An ARC_SHIELD toggle's arc: the server's ServerArcShieldHelper geometry, so
## the arc drawn is the arc that blocks. It sits toward the aim point, between
## MIN_DISTANCE and the ability's range, and keeps the same length at any
## distance: range x arcDegrees.

const MIN_DISTANCE := 20.0
const COLOUR := Color("ffe680")
const GLOW := Color(1.0, 0.95, 0.7, 0.35)
const SEGMENTS := 12


## Where the arc's middle sits for a caster at `caster` aiming at `aim`.
static func centre(caster: Vector2, aim: Vector2, reach: float) -> Vector2:
	var offset := aim - caster
	var length := offset.length()
	var direction := Vector2.UP if length < 0.001 else offset / length
	return caster + direction * clampf(length, MIN_DISTANCE, maxf(MIN_DISTANCE, reach))


## Half the arc's angle, in radians, at `radius` from the caster.
static func half_span(reach: float, arc_degrees: float, radius: float) -> float:
	var length := reach * deg_to_rad(arc_degrees)
	return minf(PI, length / (2.0 * maxf(MIN_DISTANCE, radius)))


## Draws the arc around `caster` through `middle`; `shape` is AbilityCatalog.arc_shield.
static func draw(canvas: CanvasItem, caster: Vector2, middle: Vector2, shape: Dictionary) -> void:
	var radius := caster.distance_to(middle)
	if radius < 1.0:
		return
	var facing := (middle - caster).angle()
	var half := half_span(float(shape["range"]), float(shape["arc"]), radius)
	var thickness := float(shape["thickness"])
	canvas.draw_arc(caster, radius, facing - half, facing + half, SEGMENTS, GLOW, thickness + 4.0, true)
	canvas.draw_arc(caster, radius, facing - half, facing + half, SEGMENTS, COLOUR, thickness, true)
