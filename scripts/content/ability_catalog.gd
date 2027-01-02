class_name AbilityCatalog
extends RefCounted

## What a class can cast, and what each cast costs.
##
## The hotbar is the class's `abilityTree.defaultHotbar`: four ids, the
## fourth unused. It is what the server seeds a player with and what it falls
## back to when a binding is zero, and nothing about a binding travels on the
## wire, so it is the whole of what the client knows about one.

const SLOTS := 3
const DEFAULT_CAP := 5
## Ultimate = the third active ability (slotHint 2); it caps at 3 points, not 5.
const ULTIMATE_SLOT_HINT := 2
const ULTIMATE_CAP := 3
## The server floors a point-reduced cooldown here, and a cast time at 150.
const MIN_COOLDOWN_MS := 500
const MIN_CAST_MS := 150
const ICON_SIZE := 16

var _library: ContentLibrary
var _sprites: SpriteCache


func _init(library: ContentLibrary, sprites: SpriteCache) -> void:
	_library = library
	_sprites = sprites


## The four bindings, zero where there is none.
func hotbar(class_id: int) -> Array:
	var out := [0, 0, 0, 0]
	var bound: Array = _tree(class_id).get("defaultHotbar", [])
	for i in mini(bound.size(), out.size()):
		out[i] = int(bound[i])
	return out


func hotbar_id(class_id: int, slot: int) -> int:
	return hotbar(class_id)[slot] if slot >= 0 and slot < 4 else 0


func ability(ability_id: int) -> Dictionary:
	return _library.abilities.get(ability_id, {})


## The class's always-on passive, drawn in the bar's first cell.
func passive(class_id: int) -> Dictionary:
	return _library.passives.get(int(_tree(class_id).get("passive", 0)), {})


func icon(ability_id: int) -> AtlasTexture:
	return _sprites.atlas_for(ability(ability_id), ICON_SIZE)


## How many points an ability takes; the content's own figure, else five.
func cap(ability_id: int) -> int:
	var definition := ability(ability_id)
	var declared := int(definition.get("maxSkillPoints", 0))
	var result := declared if declared > 0 else DEFAULT_CAP
	# Ultimates hard-cap at 3 regardless of declared max, so a mis-set ability
	# can't let the bar invest past what the server will accept.
	if int(definition.get("slotHint", -1)) == ULTIMATE_SLOT_HINT:
		result = mini(result, ULTIMATE_CAP)
	return result


## The cooldown after `invested` points and the worn gear's percent off, as the
## server computes it.
func cooldown_ms(ability_id: int, invested: int, reduction_pct := 0) -> int:
	var definition := ability(ability_id)
	var base := int(definition.get("baseCooldownMs", 0))
	if base <= 0:
		return 0
	var cooldown := base - invested * int(definition.get("cdReductionPerPointMs", 0))
	cooldown = cooldown * (100 + int(definition.get("volleyCooldownPctPerShot", 0)) * (shots(ability_id, invested) - 1)) / 100
	return maxi(MIN_COOLDOWN_MS, cooldown * (100 - reduction_pct) / 100)


## How many shots go off before the cooldown starts: one per point for a volley
## (the server's Ability.shots), 1 for everything else.
func shots(ability_id: int, invested: int) -> int:
	return maxi(1, invested) if volley_gap_ms(ability_id) > 0 else 1


## The shortest time between two shots of a volley, or 0 for an ability without one.
func volley_gap_ms(ability_id: int) -> int:
	return int(ability(ability_id).get("volleyGapMs", 0))


## Each point changes a cast by castMsPerPointMs when the ability sets it,
## otherwise shortens it at half the rate points shorten the cooldown
## (the server's Ability.castMs).
func cast_ms(ability_id: int, invested: int) -> int:
	var definition := ability(ability_id)
	var base := int(definition.get("baseCastMs", 0))
	if base <= 0:
		return 0
	var per_point: int = -int(definition.get("cdReductionPerPointMs", 0)) / 2
	if definition.get("castMsPerPointMs") != null:
		per_point = int(definition["castMsPerPointMs"])
	return maxi(MIN_CAST_MS, base + invested * per_point)


## How long from one use to the next: the server starts the cooldown once the cast
## time is over.
func reuse_ms(ability_id: int, invested: int, reduction_pct := 0) -> int:
	var cooldown := cooldown_ms(ability_id, invested, reduction_pct)
	return cooldown + cast_ms(ability_id, invested) if cooldown > 0 else 0


## The projectile group an ability fires, or 0 for one that fires nothing.
func projectile_group(ability_id: int) -> int:
	for effect in ability(ability_id).get("effects", []):
		if str(effect.get("type", "")).to_upper() == "PROJECTILE_GROUP":
			return int(effect.get("projectileGroupId", 0))
	return 0


## The ability each basic attack throws in place of the weapon's shot while a status
## in `effects` lasts (BASIC_ATTACK_ABILITY: Blade Fury throws Thrown Daggers), or 0.
## Mirrors the server's BasicAttackAbility.
func basic_attack_ability(class_id: int, effects: Array) -> int:
	if effects.is_empty():
		return 0
	for id in hotbar(class_id):
		var thrown := 0
		var held := false
		for effect in ability(int(id)).get("effects", []):
			match str(effect.get("type", "")).to_upper():
				"BASIC_ATTACK_ABILITY":
					thrown = int(effect.get("abilityId", 0))
				"STATUS_APPLY":
					if str(effect.get("target", "")).to_upper() == "SELF" and int(str(effect.get("statusId", "-1"))) in effects:
						held = true
		if thrown != 0 and held:
			return thrown
	return 0


## What the switched-on toggles multiply movement speed by (Stealth slows you), 1 with none.
func toggle_speed_mul(class_id: int, toggled: Array) -> float:
	if not toggled.has(true):
		return 1.0
	var mul := 1.0
	for slot in toggled.size():
		if toggled[slot]:
			mul *= float(ability(hotbar_id(class_id, slot)).get("toggleMoveSpeedMul", 1.0))
	return mul


## An ARC_SHIELD toggle's arc, {"arc": degrees, "thickness": px, "range": px,
## "follow": followMs}, or empty for an ability without one. The server's default
## range is 160.
func arc_shield(ability_id: int) -> Dictionary:
	var definition := ability(ability_id)
	for effect in definition.get("effects", []):
		if str(effect.get("type", "")).to_upper() == "ARC_SHIELD":
			var reach := float(definition.get("maxCastRange", 0))
			return {"arc": float(effect.get("arcDegrees", 0)), "thickness": float(effect.get("thickness", 0)),
				"range": reach if reach > 0.0 else 160.0, "follow": float(effect.get("followMs", 0))}
	return {}


## Where a cast lands: pulled in to the ability's reach, or onto the caster
## for a self-cast. The server does the same before it reads the point, so
## predicting from the clamped one is what keeps a projectile on its line.
func clamp_target(ability_id: int, centre: Vector2, target: Vector2) -> Vector2:
	var reach := int(ability(ability_id).get("maxCastRange", -1))
	if reach < 0:
		return target
	if reach == 0:
		return centre
	return centre + (target - centre).limit_length(float(reach))


func _tree(class_id: int) -> Dictionary:
	return _library.classes.get(class_id, {}).get("abilityTree", {})
