class_name FxStanding
extends RefCounted

## Effects that stand up in the 2.5D view.
##
## The 2.5D view lays every effect on the floor, which suits rings, scorches
## and auras, but anything the flat view draws rising above the ground (a
## beam called down from the sky, a pillar of fire, a banner, a moon over the
## caster) then lies flat and all but vanishes from a low camera. An effect
## that stands splits its drawer in two: `ground` stays on the floor, and
## `raised` stands on a billboard at the effect's spot, facing the camera like
## the props, its canvas up being up and the effect's `pos` being the ground.
## `standing_size` says how far the raised half reaches: (half its width, its
## height). The flat view still draws each one whole with its own draw().
##
## A thrown thing also names an `anchor`: (fx, progress) -> the point on the
## floor under it now. Its billboard rides along the throw on that point, the
## raised half drawing the thing lifted over it by the arc, and the ground
## half keeps its shadow and its landing on the floor -- the whole lob laid
## flat had read as a curve drawn along the ground.
##
## Which effects stand is read off their drawer scripts: one that defines
## static `ground`, `raised` and `standing_size` (and optionally `anchor`)
## stands, so a new standing effect is its own file and nothing here.

## A burst on a body (ON_BODY) is centred on it instead: its `standing_size` height runs
## as far below the spot as above, and its billboard is held clear of the floor. These come
## with every few hits, so they may take only half the billboards: the rest are kept for
## beams and pillars.

const NONE := []
const ON_BODY := [EffectType.ICE_SHATTER, EffectType.LUCKY_CRIT, EffectType.CRUSHING_BLOW, EffectType.THORN_LASH]
## How much higher `raised` draws a mark the flat view puts round a body's
## middle or over its head. None: the 2.5D view stands each body on the
## camera's ray through its spot (WorldView3D._hitbox_stand), so on screen
## the body's middle sits on `pos` just as in the flat view, and the
## billboard's ground line lands there too. A mark drawn at the flat view's
## offset from `pos` therefore sits on the body where the flat view has it;
## lifting it further floated crowns and blades a head too high. Kept as the
## one knob, should bodies ever stand on their feet instead.
const BODY_MID := 0.0
const PARTS := ["ground", "raised", "standing_size"]

## Effect type -> its parts, or NONE; read once a type.
static var _parts := {}


## The parts for this one effect: a throw stands while it flies, but the same
## type's landing (a separate packet, FxThrownArc.is_throw) lies on the floor.
static func parts_for(fx: Dictionary) -> Array:
	var kind: int = fx["type"]
	if kind in [EffectType.TRAP_THROW, EffectType.POISON_SPLASH] and not FxThrownArc.is_throw(fx):
		return NONE
	return parts(kind)


## [ground, raised, size] or [ground, raised, size, anchor] for an effect
## type that stands, or NONE.
static func parts(kind: int) -> Array:
	if not _parts.has(kind):
		_parts[kind] = _read(kind)
	return _parts[kind]


static func _read(kind: int) -> Array:
	var drawer := Fx.for_type(kind)
	var script := drawer.get_object() as Script if drawer.is_valid() else null
	if script == null:
		return NONE
	var names := script.get_script_method_list().map(func(method: Dictionary) -> String: return method["name"])
	for part in PARTS:
		if not part in names:
			return NONE
	var found := PARTS.map(func(part: String) -> Callable: return Callable(script, part))
	if "anchor" in names:
		found.append(Callable(script, "anchor"))
	return found
